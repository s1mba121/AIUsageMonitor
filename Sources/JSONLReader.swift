import Foundation

// State belongs to one append-only file. Once a line overflows, ignore its
// entire remainder, even if the newline arrives several refreshes later.
struct JSONLReader {
    private static let maxBytes = 1 << 20
    private(set) var offset: UInt64 = 0
    private var pending = Data()
    private var skipping = false
    private var lineNumber = 0

    mutating func read(from url: URL, consume: (Data, Int) -> Void) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: offset)
        while true {
            let more = try autoreleasepool {
                guard let chunk = try handle.read(upToCount: Self.maxBytes), !chunk.isEmpty else { return false }
                var start = chunk.startIndex
                while start < chunk.endIndex {
                    let end = chunk[start...].firstIndex(of: 10) ?? chunk.endIndex
                    if !skipping {
                        if pending.count + end - start > Self.maxBytes {
                            skipping = true
                            pending = Data()
                        } else {
                            pending.append(chunk[start..<end])
                        }
                    }
                    guard end < chunk.endIndex else { break }
                    lineNumber += 1
                    if !pending.isEmpty { consume(pending, lineNumber) }
                    pending = Data()
                    skipping = false
                    start = end + 1
                }
                offset += UInt64(chunk.count)
                return true
            }
            if !more { break }
        }
    }
}
