# AI Usage · macOS

[← AI Usage](../README.md)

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
| Codex | Sign in to Codex Desktop and refresh AI Usage. A separate CLI is optional. Local session history also works offline. | Five-hour and weekly limits, available credits, local token counts by model and 14 days of activity. |

Tabs work independently. All services refresh in the background, even when their menu bar icons are hidden.

AI Usage checks the user and system Applications folders and apps registered with macOS. It verifies the Codex Desktop signature before launching the bundled helper. If the helper is missing or fails to start, AI Usage tries the standalone CLI. An executable path set in `CODEX_USAGE_CODEX_BIN` takes priority.

## Read the numbers

- **Percentages show usage by default.** Choose **Show remaining quota in menu bar** in Settings to switch just the menu bar. The two Codex values are the five-hour and weekly figures, in that order. Hover over a bar to see the remaining percentage. A dash means the app has no current value.
- **Changing the period** updates the token totals and model shares. It leaves the quota windows and 14-day chart unchanged. Each tab remembers its own period.
- **Token counts and quota percentages have different scopes.** The Grok pool may include activity outside Cursor. Codex token totals come from sessions on this Mac, while limits and the activity summary may cover the whole account. Reasoning tokens are already included in output.
- Hover over a model or a day in the chart for exact counts. Cursor costs are estimates from the provider.

## Desktop widget

<p align="center">
  <img src="images/en-widget-small.png" width="158" height="158" alt="Small widget">
  <img src="images/en-widget-medium.png" width="338" height="158" alt="Medium widget">
</p>

Launch the installed app once. On macOS 14 or later, right-click the desktop, choose **Edit Widgets**, search for **AI Usage** and drag the small or medium widget onto the desktop. You can also add it to Notification Center. Click it to open usage details.

In **Widgets**, select readings and drag them into order or use the arrows. The small widget shows the first three available readings and the medium one shows the first five. Both previews use the same order as all installed widgets. AI Usage skips readings after their reset or one hour after observation. Keep AI Usage running. macOS schedules desktop widget refreshes.

## Settings and shortcuts

Choose **Settings…** from the gear menu or press **⌘,** while the panel is open. Under **Language**, select **English** or **Русский**. The change takes effect immediately and persists across launches. On first launch the app follows the first supported language in macOS preferences, with English as the fallback.

The resizable Settings window has seven sections.

| Section | Available controls |
| --- | --- |
| General | Language, system, light or dark appearance, launch at login, data refresh interval, automatic updates and manual update checks |
| Services | Account, plan and last refresh. Open Cursor or Codex to sign in, set up Claude Code limits, refresh data and expand diagnostics |
| Menu Bar | Display mode, limits and icon order |
| Notifications | Thresholds, forecasts and reminders |
| Widgets | Reading selection, order and previews of both sizes |
| Privacy | Hide email addresses, turn off widget sharing and clear notification history |
| About | Version, build number, licenses and GitHub link |

| Shortcut | With the panel open |
| --- | --- |
| ⌘1 | Show Cursor |
| ⌘2 | Show Codex |
| ⌘R | Refresh the selected tab |
| ⌘, | Open Settings |

### Menu bar

Open **Settings → Menu Bar**. Drag a service by its name or use the arrows to reorder it. The top row corresponds to the leftmost icon. The preview updates immediately.

| Mode | What you see |
| --- | --- |
| Standard | Each enabled service and its selected limits |
| Compact | One percentage per service, using the first available selected limit from left to right |
| Single service | The icon and selected limits of one service you choose |
| Icons only | Icons without numbers. Hover over an icon for percentages |
| Highest usage | The limit with the highest percentage used. Ties follow the service order |

For Codex and Claude, select the five-hour limit, the weekly limit or both. Claude also has an optional dollar spending limit marked **$**. A weekly figure shown on its own starts with **wk**. A dash means no current value is available for the selected limits.

Rings and colors reflect the highest usage among the displayed limits for each service, even when the numbers show remaining quota. Icons only uses all selected limits. With highlighting enabled, icons turn orange at 80% usage and red at 90%. These settings leave notifications unchanged.

### Updates

Install version 1.1.0 or later manually once. With **Automatically install updates** enabled, Sparkle checks GitHub Releases in the background on every launch and daily while AI Usage stays open. When an update is ready, choose **Update and Restart** or **Install on Quit**. macOS may ask you to authorize installation.

### Smart notifications

Open **Settings → Notifications**, turn on **Usage notifications** and allow notifications in macOS. Select Cursor (including Grok), Codex and Claude independently of the menu bar icons. Click a notification to open the corresponding tab. Sound is optional. **Send test notification** checks delivery without changing thresholds or alert history.

| Event | When you get notified |
| --- | --- |
| Usage thresholds | At 80%, 90% and 100%. Select each threshold separately. When usage jumps across several levels, only the highest enabled level triggers an alert |
| Limit restored | A new reading after reset shows less than 80% used and the previous period reached at least 80% |
| Upcoming reset | Five minutes before a fully used limit resets, if the reset time is known |
| Forecast | At the current pace the limit will run out within 30, 60 or 120 minutes, more than five minutes before reset |
| Unused weekly quota | More than half the weekly limit remains in the final 24 hours of the period |

Forecasts use readings from the last 45 minutes and require at least 10 minutes of observations and a rise of at least three percentage points. Repeated reads of the same sample do not count. AI Usage evaluates alerts locally while running.

Notifications are off on first launch. Upgrades keep your previous notification setting and threshold history. Sound, forecasts and extra reminders are opt-in.

## Data access

AI Usage has no separate backend or analytics service. Preferences are stored in macOS user defaults.

In **Privacy**, you can clear the record of previous alerts and reset forecasts. Alerts may repeat on the next refresh. This preserves accounts, preferences, session logs and notifications already delivered to Notification Center. Turning off widget sharing clears the local snapshot. Previously rendered readings disappear when macOS refreshes the widget.

- **Widget** reads percentages, reset times, observation times and the selected language from a shared local file. It has no network access and receives no tokens or email addresses.
- **Cursor** reads the signed-in email and credentials from `~/Library/Application Support/Cursor/User/globalStorage/state.vscdb` in read-only mode. It uses Keychain for encrypted credentials and contacts `api2.cursor.sh` for usage and token refresh. AI Usage does not write credentials back to Cursor.
- **Codex** reads usage records and limit snapshots in `~/.codex/sessions` and `~/.codex/archived_sessions`. It reads the account email from `~/.codex/auth.json`. Live queries go through the local `codex app-server` process over standard input and output.

## Troubleshooting

| Symptom | What to try |
| --- | --- |
| Cursor asks for access or shows an error | Open Cursor, confirm you’re signed in, then click **Retry**. Only grant Keychain access to a build you trust. |
| Codex shows local data only | Open Codex Desktop, sign in and retry. If necessary, move Codex.app to Applications and restart AI Usage. To select a standalone CLI explicitly, quit AI Usage and run the command below from the repository. |
| An indicator is missing | Check the mode and enabled services under **Settings → Menu Bar**. If the entire app is missing, open the built app from Finder. |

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

Translations live in [English](../Resources/en.lproj/Localizable.strings) and [Russian](../Resources/ru.lproj/Localizable.strings) string tables. Keep keys and placeholders in sync.

For [bug reports](https://github.com/s1mba121/AIUsageMonitor/issues), include your macOS version, provider and steps to reproduce. Remove emails, tokens and session content from screenshots and logs.

## Credits

The tabs use artwork from installed apps when available. The menu bar and fallback artwork use [Lobe Icons](https://github.com/lobehub/lobe-icons) under the [MIT license for those assets](../Resources/LobeIcons-LICENSE.txt).
