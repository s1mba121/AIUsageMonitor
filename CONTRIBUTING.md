# Contributing to AI Usage

Bug reports, translations and code changes are welcome in English or Russian. Please read the [code of conduct](CODE_OF_CONDUCT.md).

## Report a problem

Check the [issues](https://github.com/s1mba121/AIUsageMonitor/issues) first. Include the AI Usage version, OS, CPU architecture, provider and steps to reproduce. Describe what you expected and what happened. Use sample data and remove account identifiers, access tokens, conversation text and local paths from screenshots and logs.

## Test a change

- **macOS** · Follow the [build guide](docs/macOS.md), then run `./Tests/previews.sh --headless`, `./Tests/codex.sh` and `./Tests/appcast.sh`. Run the full previews for layout changes. To regenerate the README cards from sample screenshots, run `swift Tools/ReadmeCards.swift` from the repository root.
- **Windows** · Run `dotnet run --project Windows/AIUsage.Tests -c Release` with .NET 10. Run `Windows\Run-Demo.cmd` on Windows 11 to check the UI using sample accounts. See the [Windows guide](Windows/README.md).
- **Release tooling** · Run `python3 Tests/release.py`. Use the [release checklist](docs/RELEASING.md) to review distribution changes.

Keep English and Russian strings and placeholders in sync. Add tests for changed behavior and list the platforms you checked in your pull request. Only submit work you can share under [GPL-3.0-or-later](NOTICE.txt). Include attribution and license terms for third-party material.

## По-русски

Можно писать по-русски. Укажите версию приложения, ОС, архитектуру, сервис и шаги для воспроизведения ошибки. Удалите из логов и снимков экрана адреса почты, токены, личные пути и тексты диалогов. Для интерфейса используйте демоданные и проверяйте оба языка. Инструкции по сборке есть для [macOS](docs/macOS.ru.md) и [Windows](Windows/README.md#проверка-на-windows-11).
