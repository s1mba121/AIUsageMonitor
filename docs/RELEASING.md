# Releasing AI Usage

A push of a stable version tag runs the [shared release workflow](../.github/workflows/release.yml). The tag is public immediately. The release stays a draft until a maintainer publishes it.

## One-time setup

1. In the repository’s **Settings → Environments**, create [the GitHub environment](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) named `release`. Restrict deployment to tags matching `v*`. Enable required reviewers and select a maintainer. With a single maintainer, allow that person to review their own deployments. Limit who can create or change release tags using a repository ruleset.
2. On the signing Mac, check `security find-identity -v -p codesigning`. In Keychain Access → My Certificates, export the **Developer ID Application** identity with its private key as a password-protected `.p12`. The downloaded `.cer` alone cannot sign software. See [GitHub’s certificate guide](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications).
3. Obtain an App Store Connect **team** API key for Apple notarization. Keep its private `.p8` file, key ID and issuer ID. The workflow uses the team key form of `notarytool` with an issuer ID. See [Apple’s notarization guide](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow).
4. Store the six values below as **environment secrets** under `release`. Keep the files outside the checkout. Never put keys, passwords or base64 strings in source control, issues or logs.

| Secret | Value |
| --- | --- |
| `DEVELOPER_ID_P12_BASE64` | Base64 of the exported signing identity |
| `DEVELOPER_ID_P12_PASSWORD` | Password chosen during export |
| `ASC_KEY_BASE64` | Base64 of the team API key file |
| `ASC_KEY_ID` | Key ID from App Store Connect |
| `ASC_ISSUER_ID` | Issuer ID from App Store Connect |
| `SPARKLE_PRIVATE_KEY` | Base64 of the 32-byte Ed25519 seed matching `SUPublicEDKey` in Info.plist |

With the GitHub CLI signed in, run these commands from the repository. Substitute your local file paths. The Apple password and two IDs are entered interactively.

```sh
base64 -i /path/to/DeveloperID.p12 | gh secret set DEVELOPER_ID_P12_BASE64 --env release
base64 -i /path/to/AuthKey.p8 | gh secret set ASC_KEY_BASE64 --env release
gh secret set DEVELOPER_ID_P12_PASSWORD --env release
gh secret set ASC_KEY_ID --env release
gh secret set ASC_ISSUER_ID --env release
gh secret set SPARKLE_PRIVATE_KEY --env release < "$HOME/.config/AIUsage/sparkle-ed25519"
gh secret list --env release
```

The signing step imports the certificate into a temporary keychain on a GitHub-hosted Mac. It deletes the keychain and temporary key files on exit. Only approve a deployment after reviewing the tagged commit, including its workflow and scripts.

## Desktop widget

The main app and the sandboxed WidgetKit extension use a macOS [team-prefixed App Group](https://developer.apple.com/documentation/xcode/accessing-app-group-containers). The group in `Packaging/App.entitlements`, `Widget/Widget.entitlements` and `Sources/WidgetSnapshot.swift` must match the signing team. The extension version and build are copied from the application during compilation. Sign the extension before the main app.

Use a Developer ID build for the end-to-end check. Launch it from Applications and add the overview in all three sizes plus the Cursor, Codex and Claude widgets. In Settings → Widgets, edit the default template for one size and confirm other sizes stay unchanged. Duplicate the template and link a second copy using Edit Widget. Verify that renaming and editing it in the app updates only the linked copy. Verify that deleting it falls back to the default and that unlinked manual settings survive app changes. Edit two copies independently. Verify manual reading order, remaining quota overrides, colors, reset formats and tap destinations. Check that the small and medium editors omit the chart controls. Check the large activity chart, click readings to verify service routing and turn off sharing to check that all widgets clear on refresh. Check that the widget follows app language changes. An ad hoc build cannot confirm shared container access for the signing team.

## Update distribution

Keep an encrypted backup of the update signing key outside the repository. The local key file above already contains base64. Upload it unchanged. The workflow checks the key against the public key in the app before building and signs the final notarized ZIP with CryptoKit. Never replace the public key without planning [key rotation](https://sparkle-project.org/documentation/#rotating-signing-keys).

Each stable release must include `appcast.xml` and the matching versioned ZIP. Publish the release as **latest** so GitHub serves the feed from `releases/latest/download/appcast.xml`. Keep the old ZIP available for clients that already fetched its feed. Do not edit the ZIP after signing. The draft stays outside the update channel until publication.

## Microsoft Store channel

Windows Store packages are submitted to Partner Center separately from the GitHub draft release. The standalone Inno Setup installers, portable ZIPs and GitHub updater keep their existing release path; Store builds install and update through Microsoft Store and disable the in-app GitHub updater.

The package identity is fixed in `Windows/AIUsage.Windows/Package.appxmanifest` and checked by `Windows/AIUsage.Tests`:

| Field | Value |
| --- | --- |
| Package name | `s1mba121.AIUsageMonitor` |
| Publisher | `CN=71D4C92F-A4FC-4522-A3FF-23EBFBE88DE1` |
| Publisher display name | `s1mba121` |
| Package family name | `s1mba121.AIUsageMonitor_3g39c16cndfwa` |
| Store ID | `9N0WT3LJK1KX` |
| Target | `Windows.Desktop`, minimum `10.0.22000.0`, x64 and ARM64 |
| Package version | Four numeric parts padded from `Windows/Directory.Build.props` (currently `1.5.0.0`) |
| Capability | `runFullTrust` only |
| Startup | `uap5:startupTask` task `AIUsageStartup` launches `AIUsageStartup.exe`, initially disabled |
| Store data | `%LOCALAPPDATA%\Packages\s1mba121.AIUsageMonitor_3g39c16cndfwa\LocalCache\Local\AI Usage` |

### Build the package

The `store` job in [windows.yml](../.github/workflows/windows.yml) runs the cross-platform tests, runs `Windows/Package.Msix.ps1`, and uploads the `AI-Usage-Windows-Store` artifact containing `AI-Usage-<version>.msixbundle`, the x64 and ARM64 `.msix` files and `SHA256SUMS.txt`. Trigger **Build Windows packages** manually or let it run on the release tag. Locally, use Windows 11 with the .NET 10 SDK and Windows 11 SDK (`makeappx.exe` and `makepri.exe`):

```powershell
dotnet run --project Windows/AIUsage.Tests -c Release
./Windows/Package.Msix.ps1
```

The script validates the three-part version in `Directory.Build.props`, pads it to four parts, publishes self-contained x64 and ARM64 builds with the startup launcher, generates `resources.pri` for the scale-qualified logos and target-size icons, and bundles both architectures. The outputs are unsigned; Microsoft Store signs packages submitted through Partner Center.

### Submit to Partner Center

1. Update the version in `Windows/Directory.Build.props` and `Windows/AIUsage.Windows/Package.appxmanifest`, update [CHANGELOG.md](../CHANGELOG.md) and any changed privacy or listing text, and run the Windows tests and package workflow. The manifest version must match the four-part version from `Directory.Build.props`.
2. Download `AI-Usage-Windows-Store` from the workflow run and inspect `SHA256SUMS.txt`. In Partner Center for app `9N0WT3LJK1KX`, start a new submission and upload `AI-Usage-<version>.msixbundle` on the **Packages** page. Do not upload the standalone Setup executable, ZIP archives or the macOS package. Keep the manifest identity and publisher unchanged.
3. Check the Store listing before submission: privacy policy URL `https://github.com/s1mba121/AIUsageMonitor/blob/main/docs/privacy.md`, support URL `https://github.com/s1mba121/AIUsageMonitor/issues` or the repository, Windows 11 system requirements, and descriptions matching the app's real behavior. Do not claim demo mode or any feature that is not available in the Store build.
4. Submit the package for certification. After it passes, publish the submission. The Store signs the package and delivers future updates after a new version is uploaded and published.

### Validate the Store package

Test the submitted package (or its signed flight package) on clean x64 and ARM64 Windows 11 22000+ images as well as in the Windows App Certification Kit (WACK):

- Install, launch, uninstall and reinstall; verify one running instance, tray menu, taskbar meter, notifications and the Store build notes in **Settings** and **About**.
- Confirm the app never queries GitHub for updates or starts Setup in the Store build; Store updates arrive only through a new submission with a higher version.
- Toggle **Start minimized at sign-in** in Settings. Confirm the package `startupTask` state follows the checkbox, `AIUsageStartup.exe` starts `AIUsage.exe --background` at sign-in, and disabled-by-user or disabled-by-policy states explain what to do.
- Place legacy `%LOCALAPPDATA%\AI Usage\settings.json` and `cursor.dat`, launch the Store build, and verify they are copied once into package storage without overwriting existing packaged files. Confirm retry behavior after an I/O failure and that deleting packaged data leaves legacy files intact.
- Verify settings and an optional DPAPI-protected Cursor token persist in package-local storage, **Disconnect** removes the token, and uninstalling the Store package removes package-local data.
- Verify Codex Desktop runtime discovery without a package query and check the taskbar and Start icons at 100-400% scale using the generated `resources.pri`.
- Run WACK and address certification warnings before submitting to Partner Center.

## Prepare a version

Update `CFBundleShortVersionString` in `Info.plist` to the three-part release number and increment `CFBundleVersion`. Set the same three-part version in `Windows/Directory.Build.props` and the matching four-part version in `Windows/AIUsage.Windows/Package.appxmanifest`. Run `python3 Tests/release.py` and the [Windows checks](../Windows/README.md#build-and-test). Add a bilingual `## X.Y.Z` section to [CHANGELOG.md](../CHANGELOG.md). Its body becomes the release notes. The examples below use version `1.4.0` and build `15`.

Run on a Mac with Xcode selected as the developer directory.

```sh
Scripts/check-version.sh v1.4.0
./Tests/previews.sh
./Tests/appcast.sh
./Tests/packages.sh
```

The package test builds both CPU architectures, verifies the universal binary, extracts the ZIP and validates the DMG checksum. Files under `build/packages/local/` are ad hoc signed for local testing only. Never publish them.

GitHub runners use `./Tests/previews.sh --headless` to skip window creation and SwiftUI rendering. Run the full preview tests locally to check layout in both themes.

### Updating the app icon

Builds copy the checked-in icon so they can run without Metal. After changing `Sources/AppIcon.swift` or the renderer, regenerate the icon on a Mac with a display and commit `Resources/AppIcon.icns` with the source changes.

```sh
mkdir -p build
swiftc -target "$(uname -m)-apple-macos14.0" Sources/AppIcon.swift Tools/RenderIcon.swift -o build/render-icon
build/render-icon Resources/AppIcon.icns
```

### Updating the installer

The DMG uses a 660 × 372 point Finder window. `Scripts/installer.py` uses Python 3 and the standard library to position the real app and Applications link over a TIFF background. To change the background, edit `Tools/Installer.swift` and run the following on a Mac.

```sh
mkdir -p build
swift Tools/Installer.swift
tiffutil -cathidpicheck build/background-1.png build/background-2.png -out Packaging/Installer.tiff
swift Tools/Installer.swift --preview
open build/preview-2.png
```

Commit the TIFF with the source. The preview approximates Finder labels and icons. Open the packaged DMG in Finder to check the actual layout and drag target before publishing.

## Create the draft

Commit the prepared changes and confirm the working tree is clean. Check the remote for an existing tag before creating a new one. Replace the example version consistently for future releases.

```sh
git status --short
git ls-remote --tags origin refs/tags/v1.4.0
git push origin main
git tag -a v1.4.0 -m "AI Usage 1.4.0"
git push origin refs/tags/v1.4.0
```

1. Check the Intel tests in **Actions**. Intel runners also build both slices of the universal executable and verify them with `lipo`. The [native Apple Silicon tests](../.github/workflows/apple-silicon.yml) run independently on the same tag so the draft can proceed while an ARM runner is queued.
2. If approval is required, review the tagged commit and approve the `release` environment. The job builds the universal app, signs it with Hardened Runtime and a secure timestamp, and submits it to Apple in a temporary ZIP. It staples the ticket to the app before packaging the final ZIP. The DMG is separately signed, notarized and stapled.
3. The workflow assesses Gatekeeper, validates tickets, checks the mounted DMG, checks the extracted ZIP and generates SHA-256 checksums. Inspect the draft in **Releases**. Confirm the draft contains `appcast.xml`. The [Windows workflow](../.github/workflows/windows.yml) tests the core and the installed x64 app, and builds both Windows architectures. The draft job waits for both platforms. Download all nine uploaded files into one folder and run `shasum -a 256 -c SHA256SUMS.txt` there. Expect a DMG, a universal ZIP, an appcast, two Windows installers, two portable ZIPs, the tagged source archive and one combined manifest. Check that the source ZIP contains the build scripts, LICENSE and NOTICE.txt. Verify the appcast points at the signed universal ZIP.
4. Test Windows Setup on x64 and ARM64, including a manual upgrade from 1.3.x. Confirm that GitHub provides a SHA-256 digest for each Setup executable. Test both installation methods on a clean Mac. Check the icon, language switch, menu bar, launch at login and provider sign-ins. Keep private account information out of public logs.
5. Check the Apple Silicon test result for the same tag and review the release notes, mark the stable release as latest and click **Publish release**. Verify the download buttons in both READMEs.

If a job fails, inspect the failed step and Apple submission ID in Actions. Correct missing secrets or expired credentials and rerun the job. Inspect any existing draft before retrying an interrupted upload. The workflow does not overwrite releases. If code changes are required, use a new version and tag.

## Optional local signing

To test the complete release path on your Mac without uploading assets to GitHub, create a local Keychain profile once. This step contacts Apple. Supply your own team API key path and IDs.

```sh
xcrun notarytool store-credentials AIUsage --key /path/to/AuthKey.p8 --key-id KEY_ID --issuer ISSUER_ID
./build.sh --universal
NOTARY_PROFILE=AIUsage Scripts/package.sh --release v1.4.0
```

If several valid Developer ID Application identities are present, set `SIGNING_IDENTITY` to the chosen certificate’s 40-character fingerprint from `security find-identity -v -p codesigning`. The script needs access to Apple’s services and permission to mount the disk image. It writes the verified DMG, ZIP and `SHA256SUMS.txt` to `build/packages/release/`.
