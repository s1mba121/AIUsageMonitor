"""Validate the embedded widget and the shared container in both signatures."""

import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path


def metadata(bundle):
    return plistlib.loads((bundle / "Contents" / "Info.plist").read_bytes())


def entitlements(bundle):
    result = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", bundle],
                            check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return plistlib.loads(result.stdout)


def check_entry_point(binary):
    for arch in subprocess.check_output(["lipo", "-archs", binary], text=True).split():
        commands = subprocess.check_output(["otool", "-arch", arch, "-l", binary], text=True)
        symbols = subprocess.check_output(["otool", "-arch", arch, "-Iv", binary], text=True)
        base = re.search(r"segname __TEXT\s+vmaddr (0x\w+)", commands)
        offset = re.search(r"cmd LC_MAIN\s+cmdsize \d+\s+entryoff (\d+)", commands)
        assert base and offset, f"Missing Mach-O entry point for {arch}"
        entry = int(base[1], 16) + int(offset[1])
        stubs = re.findall(r"^(0x\w+)\s+\d+\s+_NSExtensionMain$", symbols, re.MULTILINE)
        assert entry in {int(addr, 16) for addr in stubs}, f"{arch} must launch via NSExtensionMain"


app = Path(sys.argv[1])
widget = app / "Contents/PlugIns/AIUsageWidget.appex"
host, extension = metadata(app), metadata(widget)
check_entry_point(widget / "Contents/MacOS" / extension["CFBundleExecutable"])
assert extension["CFBundleIdentifier"] == host["CFBundleIdentifier"] + ".widget"
assert extension["NSExtension"]["NSExtensionPointIdentifier"] == "com.apple.widgetkit-extension"
for key in ["CFBundleShortVersionString", "CFBundleVersion", "LSMinimumSystemVersion"]:
    assert host[key] == extension[key], key
assert any("aiusage" in item["CFBundleURLSchemes"] for item in host["CFBundleURLTypes"])
# Command-line builds must include the edit-widget schema, just like Xcode builds.
schema = widget / "Contents/Resources/Metadata.appintents"
files = list(schema.glob("extract.actions*"))
assert files, "Missing App Intents metadata"
metadata_json = json.loads(files[0].read_bytes())
for name, expected in {
    "OverviewIntent": {"service", "focus", "remaining"},
    "ServiceIntent": {"focus", "remaining"},
    "CursorIntent": {"remaining"},
}.items():
    params = metadata_json["actions"][name]["parameters"]
    assert {param["name"] for param in params} == expected, name
choices = {enum["identifier"]: {case["identifier"] for case in enum["cases"]}
           for enum in metadata_json["enums"]}
assert choices["WidgetService"] == {"all", "cursor", "codex", "claude"}
assert choices["WidgetFocus"] == {"automatic", "primary", "secondary"}
for asset in ["cursor.svg", "codex.svg", "claude.svg", "en.lproj/Localizable.strings", "ru.lproj/Localizable.strings"]:
    assert (widget / "Contents/Resources" / asset).read_bytes() == (app / "Contents/Resources" / asset).read_bytes()
for name in ["NOTICE.txt", "AI-Usage-LICENSE.txt", "Sparkle-LICENSE.txt", "LobeIcons-LICENSE.txt"]:
    assert (app / "Contents/Resources" / name).stat().st_size > 0, name
group = "com.apple.security.application-groups"
app_rights, widget_rights = entitlements(app), entitlements(widget)
assert app_rights[group] == widget_rights[group] and len(widget_rights[group]) == 1
assert widget_rights["com.apple.security.app-sandbox"]
assert not widget_rights.get("com.apple.security.network.client")
if "--release" in sys.argv:
    team = widget_rights[group][0].split(".")[0]
    for bundle in [app, widget]:
        signature = subprocess.check_output(["codesign", "-dv", bundle], stderr=subprocess.STDOUT, text=True)
        assert f"TeamIdentifier={team}" in signature.splitlines()
print("Validated WidgetKit bundle, resources and App Group entitlements")
