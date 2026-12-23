<p align="center">
  <img src="docs/images/icon.png" width="96" height="96" alt="">
</p>

<h1 align="center">AI Usage</h1>

<p align="center">
  Cursor and Codex limits, reset times and token usage in the macOS menu bar and Windows 11 taskbar.
</p>

<p align="center">
  <strong>English</strong> · <a href="README.ru.md">Русский</a>
</p>

<p align="center">
  <a href="https://github.com/s1mba121/AIUsageMonitor/releases/latest"><img src="docs/images/download-en.svg" alt="Download for macOS" width="216" height="42"></a>
</p>

**Windows 11** · [Install for x64 and ARM64](#install-on-windows-11) · [Build from source](Windows/README.md#test-on-windows-11)

<p align="center">
  <img src="docs/images/en-menu.png" width="180" alt="Menu bar showing Cursor at 42.6% and Codex at 64% and 32%">
</p>

Click a provider’s icon to see how much of your quota you’ve used and when it resets. Switch tabs to compare providers, or open the model list to see where your tokens went.

<p align="center">
  <img align="top" src="docs/images/en-cursor.png" width="45%" alt="Cursor usage in light mode with weekly limits, token counts and model shares">
  <img align="top" src="docs/images/en-codex-dark.png" width="45%" alt="Codex usage in dark mode with five-hour and weekly limits and 14 days of activity">
</p>

*Screenshots use sample data. AI Usage is an independent project with no affiliation to Cursor or OpenAI.*

## Install on Windows 11

1. Find **AI Usage for Windows** in [Releases](https://github.com/s1mba121/AIUsageMonitor/releases). Until the first release is published, [build from source](Windows/README.md#test-on-windows-11).
2. Choose the installer ending in `win-x64-Setup.exe` for Intel or AMD, or `win-arm64-Setup.exe` for Windows on ARM. Setup includes .NET and adds a Start menu shortcut. Uninstall through Settings → Apps → Installed apps.
3. Sign in to Codex Desktop. In AI Usage, open **Accounts** to refresh Codex and enter a Cursor token. Choose either or both providers on the taskbar.

Installed copies check for updates at launch and every six hours. Choose **Update and restart** to install. Portable ZIPs update manually. See [Windows setup](Windows/README.md#test-on-windows-11).

## Install on macOS 14 or later

1. Open the [latest release](https://github.com/s1mba121/AIUsageMonitor/releases/latest) and download the **universal DMG** for Apple Silicon and Intel.
2. Open the disk image, drag **AI Usage** into **Applications**.
3. Open AI Usage from Applications. On the first launch of each build, if the matching installer is still mounted, choose whether to eject it, eject it and move the DMG to the Trash, or keep it mounted. Look for AI Usage in the menu bar.

The ZIP contains the same app. Extract it and move the app to Applications. To update, quit the previous version before replacing it. If no release has been published yet, build from source below.

[Release history](CHANGELOG.md) · [Packaging and signing guide](docs/RELEASING.md)

## Build from source

You need **macOS 14 or later** and a recent Swift toolchain with the macOS SDK. The first build downloads [Sparkle](https://sparkle-project.org/) from GitHub and verifies the archive checksum. If the command line tools are missing, run `xcode-select --install` first.

```sh
git clone https://github.com/s1mba121/AIUsageMonitor.git
cd AIUsageMonitor
./build.sh
open "build/AI Usage.app"
```

Look for the icons in the **menu bar**. The app runs without a Dock icon. The script builds for the Mac you run it on and signs the app locally.

To install, quit AI Usage and move the built app to `~/Applications` or `/Applications`. Keep one installed copy. Alternatively, `./build.sh --install` rebuilds, quits running AI Usage processes, **replaces** `/Applications/AI Usage.app` and opens it. This requires write access to that folder.

## Connect your accounts

| Provider | Setup | What you can see |
| --- | --- | --- |
| Cursor | Sign in to the Cursor desktop app. macOS may ask for access to **Cursor Safe Storage** in Keychain. | Weekly Grok pool when available, otherwise the Cursor plan limit. Token counts, requests, estimated cost and model shares for the current cycle or the last 30 days. |
| Codex | Sign in with the Codex CLI for live limits. Local session history works without the CLI. | Five-hour and weekly limits, available credits, local token counts by model and 14 days of activity. |

Either tab works independently. Both providers refresh in the background, even if you hide one menu bar icon.

## Read the numbers

- **Percentages show usage.** The two Codex values are the five-hour and weekly figures, in that order. Hover over a bar to see the remaining percentage. A dash means the app has no current value.
- **Changing the period** updates the token totals and model shares. It leaves the quota windows and 14-day chart unchanged. Each tab remembers its own period.
- **Token counts and quota percentages have different scopes.** The Grok pool may include activity outside Cursor. Codex token totals come from sessions on this Mac, while limits and the activity summary may cover the whole account. Reasoning tokens are already included in output.
- Hover over a model or a day in the chart for exact counts. Cursor costs are estimates from the provider.

## Desktop widget

<p align="center">
  <img src="docs/images/en-widget-small.png" width="158" height="158" alt="Small widget">
  <img src="docs/images/en-widget-medium.png" width="338" height="158" alt="Medium widget">
</p>

Launch the installed app once. On macOS 14 or later, right-click the desktop, choose **Edit Widgets**, search for **AI Usage** and drag the small or medium widget onto the desktop. You can also add it to Notification Center. Click it to open usage details.

The small widget shows Cursor and the five-hour and weekly Codex limits. The medium widget adds reset times. Keep AI Usage running in the menu bar. macOS schedules widget updates, so the numbers may lag behind the app. A dash means the limit is missing, has reset or is over an hour old.

## Settings and shortcuts

Choose **Settings…** from the gear menu or press **⌘,** while the panel is open. Under **Language**, select **English** or **Русский**. The change takes effect immediately and persists across launches. On first launch the app follows the first supported language in macOS preferences, with English as the fallback.

In Settings, choose the menu bar icons, refresh interval (30 seconds, 1 minute or 5 minutes), launch at login, automatic updates and notifications. Changes apply immediately. Select **About AI Usage** from the gear menu to see the installed version, build number and GitHub link.

| Shortcut | With the panel open |
| --- | --- |
| ⌘1 | Show Cursor |
| ⌘2 | Show Codex |
| ⌘R | Refresh the selected tab |
| ⌘, | Open Settings |

### Updates and alerts

Install version 1.1.0 or later manually once. With **Automatically install updates** enabled, Sparkle checks GitHub Releases in the background on every launch and daily while AI Usage stays open. When an update is ready, choose **Update and Restart** or **Install on Quit**. macOS may ask you to authorize installation.

Enable **Usage alerts at 80%, 90% and 100%** in Settings and allow notifications in macOS. AI Usage tracks the active Cursor limit and the five-hour and weekly Codex limits separately. When usage jumps across several thresholds, only the highest one triggers an alert. Notifications are local and off by default.

## Data access

AI Usage has no separate backend or analytics service. Preferences are stored in macOS user defaults.

- **Widget** reads percentages, reset times, observation times and the selected language from a shared local file. It has no network access and receives no tokens or email addresses.
- **Cursor** reads the signed-in email and credentials from `~/Library/Application Support/Cursor/User/globalStorage/state.vscdb` in read-only mode. It uses Keychain for encrypted credentials and contacts `api2.cursor.sh` for usage and token refresh. AI Usage does not write credentials back to Cursor.
- **Codex** reads usage records and limit snapshots in `~/.codex/sessions` and `~/.codex/archived_sessions`. It reads the account email from `~/.codex/auth.json`. Live queries go through the local `codex app-server` process over standard input and output.

## Troubleshooting

| Symptom | What to try |
| --- | --- |
| Cursor asks for access or shows an error | Open Cursor, confirm you’re signed in, then click **Retry**. Only grant Keychain access to a build you trust. |
| Codex shows local data only | Check that the CLI is signed in. If the app can’t find it, quit AI Usage and run the command below from the repository. |
| An indicator is missing | Check **Settings → Show in Menu Bar**. If the entire app is missing, open the built app from Finder. |

```sh
CODEX_USAGE_CODEX_BIN="$(command -v codex)" "./build/AI Usage.app/Contents/MacOS/AIUsage"
```

Provider APIs and local storage formats can change. If a number looks wrong, compare it with the provider’s dashboard using the link at the bottom of the panel.

## Development

Run `./Tests/previews.sh` to check translations, formatting, language switching and layout using sample accounts. It writes previews to `build/` without linking the provider clients, reading real sessions or accessing Keychain.

To open a debug window with **real account data**, build first, then run

```sh
AI_USAGE_DEBUG_WINDOW=1 AI_USAGE_TAB=codex "./build/AI Usage.app/Contents/MacOS/AIUsage"
```

Translations live in [English](Resources/en.lproj/Localizable.strings) and [Russian](Resources/ru.lproj/Localizable.strings) string tables. Keep keys and placeholders in sync.

For [bug reports](https://github.com/s1mba121/AIUsageMonitor/issues), include your macOS version, provider and steps to reproduce. Remove emails, tokens and session content from screenshots and logs.

## Credits

The tabs use artwork from installed apps when available. The menu bar and fallback artwork use [Lobe Icons](https://github.com/lobehub/lobe-icons) under the [MIT license for those assets](Resources/LobeIcons-LICENSE.txt).

## License

AI Usage is released under the [MIT License](LICENSE). Third-party components remain under their own licenses.
