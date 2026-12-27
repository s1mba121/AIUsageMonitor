# Privacy Policy for AI Usage

**Effective date:** December 23, 2026
**Last updated:** December 27, 2026

AI Usage ("AI Usage", "the app", "we", "us") is an independent desktop application for macOS and Windows that helps you view usage limits and token consumption for AI coding services. This Privacy Policy explains what information the app accesses, how it is used, and the choices you have.

AI Usage is not affiliated with, endorsed by, or sponsored by Cursor, OpenAI, Anthropic, or any other service it helps you monitor.

## Summary

- **No developer servers.** AI Usage has no backend of its own. We do not receive, collect, or store your personal information on servers we control.
- **No telemetry.** The app contains no analytics, crash reporting, advertising, or cross-site tracking.
- **Local processing.** Information read from your accounts and local files stays on your device.
- **Direct connections only.** To show your usage, the app communicates directly with Cursor's API using your own authorization token. Builds distributed outside the Microsoft Store also check GitHub for updates. If you use Codex, the app starts your locally installed Codex component, which communicates with OpenAI under your own account. Claude Code data is read locally from transcripts and an optional local status line bridge; AI Usage does not contact Anthropic.
- **Your choice.** You decide whether to connect each service, enable notifications, or keep automatic updates on.

## Scope

This Privacy Policy applies to the AI Usage application for macOS and Windows, including its desktop widgets, the Windows taskbar meter, notifications, and update features, whether obtained from this repository, a release archive, or the Microsoft Store.

It does not apply to third-party services such as Cursor, OpenAI or Codex, Anthropic or Claude Code, GitHub, or the Microsoft Store. Those services process information under their own privacy policies.

## Information the app accesses and processes

### Cursor

**macOS**

- **Account email and plan.** AI Usage reads your email address and plan name from Cursor's local database (`~/Library/Application Support/Cursor/User/globalStorage/state.vscdb`) to display the connected account in the app.
- **Authentication tokens.** The app reads your Cursor access and refresh tokens from the same local database. If a token is encrypted, it is decrypted using the "Cursor Safe Storage" item in the macOS Keychain, which may ask for your permission. Tokens are kept in memory while the app is running. AI Usage does not write tokens back to Cursor or save them elsewhere.
- **Usage data.** The app sends requests to Cursor's API using your token and receives usage information such as usage percentages, reset times, token counts by model, request counts, plan details, and estimated costs. This information is shown in the app and kept in memory.

**Windows**

- **Access token.** You provide a Cursor access token yourself. It is kept in memory for the current session. If you explicitly choose to remember it, the token is encrypted with Windows Data Protection API (DPAPI) for your Windows user account and saved as `cursor.dat` in the Windows app data folder described below. Selecting "Disconnect" deletes the saved token. The Windows version does not read your Cursor email address.
- **Usage data.** The app sends requests to Cursor's API using the provided token and receives usage information similar to the macOS version.

### Codex

- **Account email (macOS).** The app extracts your email address from the ID token in `~/.codex/auth.json` to display the connected account in the app. It is not saved by AI Usage.
- **Local session metadata.** The app reads Codex session files from `~/.codex/sessions` and `~/.codex/archived_sessions` on macOS, and from `CODEX_HOME` or `%USERPROFILE%\.codex` on Windows. From these files it extracts only usage-related metadata: token counts, model names, timestamps, and rate-limit information. The text of your conversations is not extracted, stored, or transmitted by AI Usage.
- **Live limits.** The app starts the locally installed Codex CLI or the Codex app-server component and communicates with it over local standard input and output. The app sends basic client information (such as its name and version) and requests rate-limit and usage data. The Codex component may contact OpenAI using its own authenticated session and is governed by OpenAI's privacy policy. AI Usage does not connect to OpenAI servers directly.

### Claude Code

- **Local transcripts.** The app reads Claude Code session files under `~/.claude/projects/**/*.jsonl` (or `$CLAUDE_CONFIG_DIR/projects`) on macOS and Windows, as well as the `~/.claude.json` account email and the optional status line cache. From these files it extracts only usage-related metadata: token counts, model names, timestamps, rate limits, and the account email shown in the app. The text of your conversations is not extracted, stored, or transmitted by AI Usage.
- **Temporary index on macOS.** To avoid counting duplicate Claude records, AI Usage uses a temporary local SQLite database for older entries. It contains message or request identifiers (or a file path and line number), session identifiers, dates and token counts. It contains no conversation text. SQLite removes the temporary database when it closes.
- **Optional status line bridge.** To display Claude Code limits, you can enable the status line bridge in the app. When enabled, AI Usage updates the `statusLine` entry in `~/.claude/settings.json`, creates a managed script (`aiusage-statusline.sh` on macOS, `aiusage-statusline.ps1` on Windows), saves any previous command to `aiusage-statusline-previous`, and stores the latest status line JSON (rate limits, reset times, and model display name) in `aiusage-statusline.json` in the same Claude configuration directory. On Windows the bridge runs PowerShell with `-ExecutionPolicy Bypass` for that process only. Claude Code sends that JSON to the script locally. The bridge does not access OAuth credentials or the macOS Keychain. Disabling it restores your previous status line command and removes the managed files. When the bridge is not enabled, the app still reads local transcripts to show token usage.
- **No direct connection.** AI Usage does not connect to Anthropic servers. Claude Code itself remains governed by Anthropic's privacy policy: <https://www.anthropic.com/legal/privacy>.

### App data stored on your device

- **Settings.** Your preferences, such as language, refresh interval, selected reporting period, menu bar or taskbar options, startup behavior, notification settings, and update preferences, are stored locally. On macOS they are stored in UserDefaults; on Windows they are stored as `settings.json` in the Windows app data folder described below.
- **Windows app data location.** Standalone Windows builds store `settings.json` and `cursor.dat` in `%LOCALAPPDATA%\AI Usage`. Builds installed from the Microsoft Store use the package's local storage at `%LOCALAPPDATA%\Packages\s1mba121.AIUsageMonitor_3g39c16cndfwa\LocalCache\Local\AI Usage`. When a Store build starts for the first time, it checks the standalone location once and copies `settings.json` and `cursor.dat` if they do not already exist in the package storage. It never overwrites files already saved by the Store build. The original standalone files are left in place until you remove them or uninstall the standalone app.
- **Notification history.** On macOS, to avoid repeating notifications for the same limit, the app stores the last notified threshold and the relevant reset time locally. This record is keyed by a SHA-256 hash of your lowercased account email address. Windows keeps limit alert history in memory and saves the last version selected for an update alert as `NotifiedVersion` in `settings.json` to avoid repeats.
- **Widget data (macOS).** The app writes a small shared file to its App Group container for the desktop widgets. It contains the selected readings, their order, usage percentages, reset and observation times, and the selected language. For visible Codex and Claude readings, it includes up to 14 relative daily activity levels, each scaled to the busiest day for that service. It excludes email addresses, credentials, raw token counts and session content.
- **Notifications.** Limit alerts are generated locally on your device. Alerts may show the limit name, usage percentage, forecast and reset time. They omit your email address. macOS uses the system notification center. Windows displays cards over other windows on the selected monitor or all monitors.
- **Environment variables.** The app reads optional configuration from environment variables such as `CURSOR_USAGE_TOKEN`, `CODEX_HOME`, `CODEX_USAGE_CODEX_BIN`, `CLAUDE_CONFIG_DIR`, and `HOME`. These values are used only to configure the app and are not stored by it.

## Network requests and third-party services

AI Usage does not operate any servers and does not send your information to us. The app makes network requests only in the following cases:

- **Cursor.** Requests are sent to `https://api2.cursor.sh` using your authorization token to retrieve usage and limits, and to refresh an expired access token. Cursor receives your token and, like any online service, your IP address and standard request metadata. Cursor's handling of this information is governed by Cursor's privacy policy: <https://cursor.com/privacy>.
- **GitHub.** On macOS, the app checks a release feed hosted on GitHub and downloads updates from GitHub Releases when automatic updates are enabled. On Windows builds distributed outside the Microsoft Store, the app queries the GitHub Releases API for updates and downloads the installer. These requests include your IP address, a User-Agent string, and standard HTTP headers, but no account data. See the GitHub Privacy Statement: <https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement>. Builds distributed through the Microsoft Store do not run the in-app updater; updates are delivered by the Microsoft Store.
- **OpenAI (through Codex).** AI Usage does not send requests to OpenAI. If you have Codex installed and signed in, the local Codex component started by the app may contact OpenAI to obtain your account's limits and usage, under OpenAI's privacy policy: <https://openai.com/policies/privacy-policy>.
- **Anthropic (through Claude Code).** AI Usage does not send requests to Anthropic. AI Usage reads local Claude Code transcripts and, when enabled by you, the local status line bridge output. Claude Code itself communicates with Anthropic under Anthropic's privacy policy: <https://www.anthropic.com/legal/privacy>.
- **Microsoft Store.** If you install AI Usage from the Microsoft Store, Microsoft handles installation, updates, and may collect information about store activity under the Microsoft Privacy Statement: <https://privacy.microsoft.com/privacystatement>. We do not receive that information.

We do not sell, rent, or share personal information with advertisers or data brokers. We do not use your information for profiling, marketing, or training AI models.

## What we do not collect

We do not collect or receive:

- your name, email address, or other account identifiers;
- your Cursor, Codex, or Claude tokens or OAuth credentials;
- the content of your prompts, code, or conversations;
- usage statistics or limit data shown in the app;
- device identifiers, advertising identifiers, or location data;
- analytics, diagnostics, or crash reports.

## Data retention and deletion

Because AI Usage does not send data to us, there is no server-side data to retain or delete.

On your device:

- Settings remain until you change them or remove them.
- On Windows, a remembered Cursor token remains in `cursor.dat` until you select "Disconnect" or remove the app's data. Uninstalling a Microsoft Store build removes its package local storage, including imported copies of `settings.json` and `cursor.dat`. Uninstalling a standalone build keeps its data in `%LOCALAPPDATA%\AI Usage`; delete that folder if you also want to remove it.
- On macOS, notification history remains in the app's preferences until you reset or uninstall the app.
- Widget data remains until it is overwritten or the app is uninstalled.
- Claude Code status line bridge files (`aiusage-statusline.sh` or `.ps1`, `aiusage-statusline-previous`, and `aiusage-statusline.json`) remain in the Claude configuration directory until you disable the bridge or delete them. Your original Claude Code transcripts and `.claude.json` remain under Claude Code's control.
- You can also remove local app data manually according to your operating system's usual procedures.

For information held by Cursor, OpenAI, Anthropic, GitHub, or Microsoft, please use their privacy controls or contact those providers directly.

## Security

AI Usage is designed to keep your information on your device. Authentication tokens are handled in memory, and on Windows are only written to disk when you opt in, encrypted with DPAPI. On macOS, Cursor's encrypted token is decrypted using a Keychain item that macOS protects. Network requests use HTTPS. No method of storage or transmission is completely secure, and the security of data on your device also depends on your device and account security.

## Your choices and rights

- Disconnect any connected account in the app's Accounts settings, which removes access tokens saved by AI Usage.
- Disable the Claude Code status line bridge in the Claude provider to restore your previous status line command and remove AI Usage's bridge files.
- Disable alerts in **Notifications** on Windows or in the app or system settings on macOS.
- Disable automatic update checks in the app (for versions distributed outside the Microsoft Store).
- Uninstall the app to remove its local data. For standalone Windows builds, also delete `%LOCALAPPDATA%\AI Usage` if you want to remove saved settings and a remembered Cursor token.

Depending on where you live, you may have rights under applicable data protection laws, such as the right to access, correct, delete, or restrict processing of your personal information. Because we do not hold your personal information, we cannot retrieve or delete data held on your device or by third-party services. You can exercise your choices directly through the app and by contacting the relevant service providers.

## Children's privacy

AI Usage is a developer tool and is not directed to children. We do not knowingly collect personal information from children.

## International users

AI Usage itself does not transfer your information internationally. When the app contacts Cursor, GitHub, or the Microsoft Store, or when your local OpenAI Codex or Anthropic Claude Code component communicates with its provider, those providers may process information in countries other than yours under their own privacy policies.

## Changes to this Privacy Policy

We may update this Privacy Policy from time to time, for example if the app adds support for new services or changes how it handles data. The updated version will be posted in this repository with a new effective date. If the changes are material, we will make reasonable efforts to highlight them in the app's release notes or store listing.

## Contact

If you have questions about this Privacy Policy or the app's privacy practices, please open an issue at:

https://github.com/s1mba121/AIUsageMonitor/issues

Please do not include tokens, email addresses, or session logs in public issues.
