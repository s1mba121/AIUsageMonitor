# AI Usage for Windows

[Русский](#проверка-на-windows-11) · [English](#test-on-windows-11)

## Проверка на Windows 11

### Установка из Магазина Microsoft

Установите AI Usage из [Магазина Microsoft](https://apps.microsoft.com/detail/9N0WT3LJK1KX). Пакет поддерживает Windows 11 22000 или новее на x64 и ARM64. Магазин подписывает сборку и устанавливает обновления; встроенное обновление с GitHub в этой версии отключено. В **Системе** можно включить запуск в трее при входе в Windows — используется задача запуска пакета (`startupTask`).

Данные версии из Магазина хранятся в `%LOCALAPPDATA%\Packages\s1mba121.AIUsageMonitor_3g39c16cndfwa\LocalCache\Local\AI Usage` и удаляются при удалении пакета. При первом запуске приложение один раз копирует `settings.json` и `cursor.dat` из `%LOCALAPPDATA%\AI Usage`, если этих файлов ещё нет в хранилище пакета; существующие файлы пакета не перезаписываются. Автономная установка и её файлы в `%LOCALAPPDATA%\AI Usage` остаются на месте. Закройте работающую копию через трей перед переключением между установками.

### Сборка и запуск из исходников

Распакуйте архив целиком. Для сборки нужны [SDK .NET 10](https://dotnet.microsoft.com/download/dotnet/10.0) и доступ к NuGet. Файлы запуска находятся в папке `Windows`. Права администратора приложению не нужны.

1. Завершите старую версию через значок в трее → **Выйти**. Запустите **Build.cmd**. Скрипт проверит логику, соберёт автономную версию для x64 или ARM64, проверит окна в деморежиме и запустит приложение с вашими данными.
2. Для следующих запусков открывайте **AIUsage.exe** в `Windows\artifacts\AI-Usage-win-x64` или `Windows\artifacts\AI-Usage-win-arm64`. При переносе копируйте папку целиком. В настройках можно включить запуск в трее при входе в Windows. Если перенесёте приложение, включите автозапуск заново из новой папки.
3. Щёлкните по сервису на панели задач, чтобы увидеть лимиты и время сброса. Раскройте «Токены» для разбивки по моделям и графика Codex. История охватывает последние 7 или 30 календарных дней, включая сегодня. Наведите мышь на столбец для точного значения.
4. F5 обновляет данные. Esc закрывает настройки или сворачивает окно в трей. Повторный запуск возвращает окно. Для полного выхода выберите **Выйти**.

**Run.cmd** запускает приложение из исходников, **Run-Demo.cmd** показывает примеры без чтения аккаунтов, записи настроек и запросов к сервисам.

### Учётные записи

- **Codex**. Войдите в Codex Desktop под своей учётной записью, откройте **Аккаунты → Codex** в AI Usage и нажмите **Обновить**. Для актуальных лимитов приложение ищет встроенный компонент Codex Desktop и запрашивает данные через локальный `app-server`. Если компонент не найден, используется уже установленный CLI. Переменная `CODEX_USAGE_CODEX_BIN` с абсолютным путём к исполняемому файлу имеет приоритет.
- **Локальные данные Codex**. Если получить лимиты напрямую не удалось, AI Usage показывает историю из `CODEX_HOME` или `%USERPROFILE%\.codex`. Для лимитов подходят записи не старше часа до момента сброса. Источник данных указан в разделе «Аккаунты».
- **Claude Code**. Расход токенов читается из локальных диалогов Claude в `%USERPROFILE%\.claude\projects` (или в `CLAUDE_CONFIG_DIR`). Для пятичасового, недельного и денежного лимитов откройте **Аккаунты → Claude Code** и включите мост строки состояния. Приложение изменит `statusLine` в `%USERPROFILE%\.claude\settings.json`, сохранит вашу прежнюю команду и создаст служебный скрипт `aiusage-statusline.ps1` и кэш `aiusage-statusline.json`. Мост запускает PowerShell с параметром `-ExecutionPolicy Bypass` только для этого процесса. OAuth-данные и Keychain не читаются. Отключение моста восстанавливает прежнюю команду и удаляет служебные файлы.
- **Cursor**. В разделе **Аккаунты** введите свой токен доступа Cursor. По умолчанию он действует до выхода. Если выбрать «Запомнить на этом компьютере», после успешной проверки приложение сохранит токен через Windows DPAPI в `%LOCALAPPDATA%\AI Usage\cursor.dat` (автономная установка) или в `%LOCALAPPDATA%\Packages\s1mba121.AIUsageMonitor_3g39c16cndfwa\LocalCache\Local\AI Usage\cursor.dat` (Магазин Microsoft) для текущего пользователя. «Отключить» удалит сохранённый токен. Переменная `CURSOR_USAGE_TOKEN` имеет приоритет при запуске. Приложение отправляет токен только на `api2.cursor.sh`. Автоматического входа через установленный Cursor нет.
- Настройки хранятся в `settings.json` в той же папке данных Windows. Уведомления выключены по умолчанию. В разделе **Уведомления** выберите экран, расположение и длительность показа карточек, звук, пороги 80%, 90% и 100%, прогнозы и напоминания о сбросе. Если при первой проверке периода порог уже достигнут, приложение покажет одну карточку.

### Панель задач

В разделе **Виджет** включите «Показывать на панели задач» и выберите до трёх показателей: лимит Cursor, пятичасовой или недельный лимит Codex, пятичасовой или недельный лимит Claude Code либо его денежный лимит. Второй и третий показатели можно скрыть. Если выбраны два показателя одного сервиса, они показываются рядом с его значком. Щелчок по индикатору открывает компактную панель со значениями и временем сброса и кнопкой «Открыть приложение».

Включите «Показывать остаток лимита», чтобы видеть доступную долю вместо расхода. Для точного положения выберите экран и **Слева**, **Справа** или **Вручную** с ползунком. При автоматическом размещении индикатор занимает свободное место рядом с приложениями или треем и не перекрывает кнопки. Ручной режим не проверяет занятость позиции. Чтобы увидеть координаты и результат проверки отрисовки, наведите мышь на подсказку под выбором положения.

В разделе **Система** можно выбрать тему приложения, язык, интервал обновления, скрыть значок в трее, выбрать основной монитор и включить запуск при входе в Windows. Закрытие окна оставляет приложение в трее. Если значок в трее скрыт, вернуть окно можно повторным запуском приложения.

## Test on Windows 11

### Install from Microsoft Store

Install AI Usage from the [Microsoft Store](https://apps.microsoft.com/detail/9N0WT3LJK1KX). The package supports Windows 11 22000 or later on x64 and ARM64. Microsoft Store signs the package and delivers updates; the in-app GitHub updater is disabled in this build. **System** can enable startup in the tray at sign-in through the package's `startupTask`.

Store builds keep `settings.json` and `cursor.dat` in `%LOCALAPPDATA%\Packages\s1mba121.AIUsageMonitor_3g39c16cndfwa\LocalCache\Local\AI Usage`. This package-local data is removed when you uninstall the app. On first launch the app copies `settings.json` and `cursor.dat` from `%LOCALAPPDATA%\AI Usage` once when those files do not already exist in package storage; it never overwrites existing Store files. The standalone installation and its files under `%LOCALAPPDATA%\AI Usage` are left in place. Quit any running copy from the tray before switching between installations.

### Build and run from source

Extract the entire archive. Install the [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0) and allow NuGet access for the first build. Quit any older copy from the tray. In the `Windows` folder, run **Build.cmd** to test, publish a self-contained x64 or ARM64 build, smoke-test the UI and launch live usage. No elevation is required. Next time, open **AIUsage.exe** under `Windows\artifacts\AI-Usage-win-x64` or `Windows\artifacts\AI-Usage-win-arm64`. Keep the entire output folder together. Enable sign-in startup in Settings after moving it to a permanent location.

**Run.cmd** runs live from source. **Run-Demo.cmd** skips account access and settings writes. F5 refreshes usage. Esc returns from settings or hides the window. Expand Tokens for model counts and daily Codex activity over 7 or 30 local calendar days including today. Hover over a bar for the exact count.

In **Widget**, enable **Show on the taskbar** and choose up to three values: the Cursor quota, the Codex five-hour or weekly limit, or the Claude Code five-hour, weekly or spend limit. The second and third values can be hidden. Two values from the same service appear next to its icon. Click the meter to open a compact panel with values, reset times and an **Open app** button.

Choose **Show remaining quota** for available percentages instead of usage. Pick a screen and **Left**, **Right** or **Manual** positioning with the slider. Automatic placement uses free space next to apps or the tray and avoids overlapping buttons. Manual mode does not check whether a position is occupied. Hover over the position hint for actual window coordinates and rendering diagnostics. The indicator sits over the taskbar.

In **System**, choose the app theme, language and refresh interval, hide the tray icon, choose the main monitor and enable sign-in startup. Closing the main window keeps the app in the tray. If the tray icon is hidden, launch the app again to bring the window back.

- Sign in to Codex Desktop and choose **Accounts → Codex → Refresh**. AI Usage looks for the bundled app-server in the Windows package and user installation. An existing CLI is a fallback. An absolute executable path in `CODEX_USAGE_CODEX_BIN` takes precedence.
- **Claude Code** reads token usage from local transcripts under `%USERPROFILE%\.claude\projects` (or `CLAUDE_CONFIG_DIR`). For five-hour, weekly and spend limits, open **Accounts → Claude Code** and enable the status line bridge. It updates `statusLine` in `%USERPROFILE%\.claude\settings.json`, keeps your previous command and writes `aiusage-statusline.ps1` and `aiusage-statusline.json`. The bridge uses `-ExecutionPolicy Bypass` for its PowerShell process only. It does not read OAuth credentials or Keychain. Disabling it restores the previous command and removes the managed files.
- **Accounts** shows the active source. If live limits are unavailable, AI Usage reads local sessions under `CODEX_HOME` (default `%USERPROFILE%\.codex`). Local limits expire after one hour or at reset.
- Enter a Cursor access token in **Accounts**. It goes only to `api2.cursor.sh`. Opt in to remember it after a successful check using Windows DPAPI for the current user in `%LOCALAPPDATA%\AI Usage\cursor.dat` (standalone) or `%LOCALAPPDATA%\Packages\s1mba121.AIUsageMonitor_3g39c16cndfwa\LocalCache\Local\AI Usage\cursor.dat` (Microsoft Store). Disconnect removes the saved token. An explicit `CURSOR_USAGE_TOKEN` overrides storage at startup. Cursor desktop sign-in is not imported.
- Preferences are saved as `settings.json` in the same Windows data folder without tokens. Notifications are off by default. In **Notifications**, choose a screen, card position, duration, sound, thresholds (80%, 90% and 100%), forecasts and reset reminders. An initial reading at or above a selected threshold triggers one card for that reading.

## Build and test

Run from the `Windows` directory. Only the core tests are cross-platform.

```powershell
dotnet run --project AIUsage.Tests -c Release
dotnet build AIUsage.slnx -c Release
dotnet run --project AIUsage.Windows -c Release -- --smoke-test
dotnet run --project AIUsage.Windows -c Release -- --demo
./Publish.ps1 win-x64
./Publish.ps1 win-arm64
./Package.Msix.ps1
```

The smoke test loads the demo, visits the four navigation pages, checks the compact layout, checks each icon and label off-screen in all three modes and both themes and exits without attaching to Explorer. Check the actual taskbar in an interactive Windows session. The publish script writes unsigned, self-contained ZIP archives and SHA-256 files under `artifacts`. Extract a matching archive and run `AIUsage.exe` without installing the SDK. Portable builds do not check for updates.

The Store packaging script requires the Windows 11 SDK (`makeappx.exe` and `makepri.exe`) and .NET 10 SDK. It publishes self-contained x64 and ARM64 builds, generates `resources.pri` for the scale-qualified tile and icon artwork, and writes `artifacts/msix/AI-Usage-<version>.msixbundle`, both architecture `.msix` files and `SHA256SUMS.txt`. The packages are unsigned for Partner Center submission; Microsoft Store signs the submitted bundle. The `store` job in `.github/workflows/windows.yml` runs this script and uploads the `AI-Usage-Windows-Store` artifact.

The project uses WPF UI and Microsoft.Windows.CsWin32. Cursor and Codex artwork comes from the same Lobe Icons assets as the macOS app. See [license](../Resources/LobeIcons-LICENSE.txt).

## Windows releases

Use .NET 10 and Inno Setup 6.3 or later on Windows. Run `./Package.ps1` from this folder to create two self-contained installers, two portable ZIPs and `artifacts/SHA256SUMS.txt`. The installers are unsigned. The x64 install/uninstall test runs on a clean Windows CI machine only.

For 1.4.0 and later follow the [shared release checklist](../docs/RELEASING.md). Use one `vX.Y.Z` tag. The manual Windows workflow builds test artifacts only. The shared workflow creates one draft with the release notes from [CHANGELOG.md](../CHANGELOG.md).

Install 1.4.0 manually over Windows 1.3.x once. Installed versions from 1.4.0 check the 100 most recent releases at launch and every six hours, including stable `vX.Y.Z` and legacy `windows-vX.Y.Z` tags. Setup must match the CPU and version. The updater verifies the file size and GitHub SHA-256 digest before running the installer. This relies on GitHub release access and does not provide an independent publisher signature.

Open **About → Open source licenses** to read the license files offline. Keep the root `LICENSE`, `NOTICE.txt`, Windows notices and `Resources/LobeIcons-LICENSE.txt` with the source tree when building.

Setup installs per user. Uninstalling a standalone installation keeps preferences and saved account data. Disconnect Cursor in Accounts before uninstalling to remove its saved token. Uninstalling the Microsoft Store build removes its package-local data.

## Microsoft Store channel

Store packages use `Package.appxmanifest` and `Package.Msix.ps1` and are submitted separately from GitHub Releases. The package identity is `s1mba121.AIUsageMonitor`, publisher `CN=71D4C92F-A4FC-4522-A3FF-23EBFBE88DE1`, package family name `s1mba121.AIUsageMonitor_3g39c16cndfwa`, Store ID `9N0WT3LJK1KX`. Package versions are padded from `Directory.Build.props` to four numeric parts.

The `store` job in `.github/workflows/windows.yml` runs the cross-platform tests, builds `Windows/artifacts/msix/` and uploads the bundle, per-architecture packages and `SHA256SUMS.txt` as `AI-Usage-Windows-Store`. Download that artifact and upload the `.msixbundle` to the app's **Packages** page in Partner Center. Do not upload the standalone Setup executable there.

Store builds support x64 and ARM64 on Windows 11 22000 or later. They write settings and an optional remembered Cursor token under package-local storage, import legacy `%LOCALAPPDATA%\AI Usage` data once, disable the standalone installer updater, and use the package `startupTask` (`AIUsageStartup.exe`) for sign-in launch. Store builds do not query other packages to locate Codex Desktop; they use the regular Codex Desktop runtime locations under `%LOCALAPPDATA%`. See [privacy.md](../docs/privacy.md#app-data-stored-on-your-device) for storage details and [RELEASING.md](../docs/RELEASING.md#microsoft-store-channel) for the submission checklist.
