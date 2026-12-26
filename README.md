<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/brand-dark.svg">
    <img src="docs/images/brand-light.svg" alt="AI Usage" width="480">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/s1mba121/AIUsageMonitor/releases/latest"><img alt="GitHub release" src="https://img.shields.io/github/v/release/s1mba121/AIUsageMonitor?color=1683df"></a>
  <a href="https://github.com/s1mba121/AIUsageMonitor/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/s1mba121/AIUsageMonitor/total?color=149467"></a>
  <a href="https://github.com/s1mba121/AIUsageMonitor/graphs/contributors"><img alt="Contributors" src="https://img.shields.io/github/contributors/s1mba121/AIUsageMonitor?color=8b5cf6"></a>
  <a href="LICENSE"><img alt="GPL-3.0-or-later" src="https://img.shields.io/badge/license-GPL--3.0--or--later-f46922"></a>
</p>

<p align="center"><strong>English</strong> · <a href="README.ru.md">Русский</a></p>

<p align="center"><a href="https://ko-fi.com/H0H62CXLEN"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Support AI Usage on Ko-fi"></a></p>

---

See how much Cursor, Codex and Claude Code you have left without leaving your editor. Click an icon to see when your limits reset and which models used the most tokens.

<p align="center">
  <a href="#install-on-macos-14-or-later"><img width="246" src="docs/images/download-en.svg" alt="Download for macOS · Apple Silicon + Intel"></a>
  <a href="#install-on-windows-11"><img width="246" src="docs/images/download-win-en.svg" alt="Download for Windows 11 · x64 + ARM64"></a>
</p>

<img src="docs/images/en-overview.png" width="100%" alt="Cursor and Codex panels showing sample usage and reset times">

## On your desktop

<p align="center">
  <img src="docs/images/en-taskbar.png" width="49%" alt="Windows 11 taskbar with both providers pinned">
  <img src="docs/images/en-desktop.png" width="49%" alt="macOS desktop widget with reset times">
</p>
<p align="center">
  <img src="docs/images/en-balance.png" width="49%" alt="64% used means 36% remaining">
  <img src="docs/images/en-alerts.png" width="49%" alt="Usage notifications at 80%, 90% and 100%">
</p>

*Illustrations use sample data. AI Usage is independent of Cursor, OpenAI and Anthropic.*

Choose **Cursor**, **Codex**, **Claude Code**, or any combination. Show usage or remaining quota in the macOS menu bar or Windows taskbar. Codex shows the five-hour limit first and the weekly limit second; Claude Code shows five-hour, weekly and optional spend limits. On Windows, choose up to three values for the taskbar meter in **Widget**. Details always show usage. Turn on alerts at 80%, 90% and 100% in Settings.

## Install on macOS 14 or later

1. Download the **universal.dmg** from the [latest release](https://github.com/s1mba121/AIUsageMonitor/releases/latest). The same image works on Apple Silicon and Intel.
2. Drag AI Usage into Applications and open it there. Look for its icons in the menu bar. Sparkle handles updates.
3. Sign in to Cursor. For live limits, sign in to Codex Desktop and refresh AI Usage. No separate CLI installation is required.
4. Claude Code usage is read from local transcripts. To see Claude Code limits, enable the optional status line bridge in its panel; it keeps your existing status line command and can be disabled at any time.

To add a widget, right-click your desktop and choose **Edit Widgets → AI Usage**. [Build instructions, shortcuts and troubleshooting](docs/macOS.md)

## Install on Windows 11

Install from the [Microsoft Store](https://apps.microsoft.com/detail/9N0WT3LJK1KX) for automatic Store updates, or choose a standalone installer:

1. For a standalone install, choose **win-x64-Setup.exe** for Intel or AMD, or **win-arm64-Setup.exe** for Windows on ARM, from [Releases](https://github.com/s1mba121/AIUsageMonitor/releases). Both installers include .NET and are unsigned. See `SHA256SUMS.txt` for file hashes.
2. Sign in to Codex Desktop. Open **Accounts** to refresh Codex, optionally enter a Cursor token, and set up Claude Code.
3. Choose the taskbar values, position, theme, main monitor and tray options in **Widget** and **System**.
4. In **Notifications**, turn on alert cards, choose their screen and sound, and set thresholds, forecasts and reset reminders.

**Upgrading from Windows 1.3.x** requires a one-time manual installation of 1.4.0. Quit AI Usage from the tray before installing. Starting with 1.4.0, installed standalone copies check shared releases at launch and every six hours, while portable ZIPs update manually. Microsoft Store builds update through the Store and do not run the GitHub updater; on first launch they import existing standalone settings and a saved Cursor token once. [Windows builds and setup](Windows/README.md#test-on-windows-11)

## Data and privacy

AI Usage has no separate backend or analytics service. It queries Cursor directly, uses local Codex sessions, reads Claude Code local transcripts and an optional local status line cache, and only checks GitHub for updates in standalone Windows builds and macOS builds. Cursor may request Keychain access on Mac. On Windows, saving a Cursor token is optional and uses DPAPI. [Privacy policy](docs/privacy.md) · [macOS data access](docs/macOS.md#data-access) · [Windows setup](Windows/README.md#test-on-windows-11)

## Contributing

[Report an issue](https://github.com/s1mba121/AIUsageMonitor/issues) · [Contribute](CONTRIBUTING.md) · [Code of conduct](CODE_OF_CONDUCT.md) · [Changelog](CHANGELOG.md)

## Dependencies

- macOS · [Sparkle 2.11.0](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0)
- Windows · [.NET 10 / WPF](https://github.com/dotnet/wpf) · [WPF UI 4.3.0](https://www.nuget.org/packages/WPF-UI/4.3.0) · [ProtectedData 10.0.0](https://www.nuget.org/packages/System.Security.Cryptography.ProtectedData/10.0.0)
- Build tools · [CsWin32](https://www.nuget.org/packages/Microsoft.Windows.CsWin32/0.3.382) · [Inno Setup](https://jrsoftware.org/isinfo.php)
- Icons · [Lobe Icons](https://github.com/lobehub/lobe-icons) · [MIT](Resources/LobeIcons-LICENSE.txt)

## License

© 2026 s1mba121 · [GNU GPL version 3 or later](LICENSE) · `GPL-3.0-or-later`. See [NOTICE](NOTICE.txt). Third-party licenses are available in **About → Open source licenses**.
