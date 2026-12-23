# AI Usage for Windows

[Русский](#проверка-на-windows-11) · [English](#test-on-windows-11)

## Проверка на Windows 11

Распакуйте архив целиком. Для сборки нужны [SDK .NET 10](https://dotnet.microsoft.com/download/dotnet/10.0) и доступ к NuGet. Файлы запуска находятся в папке `Windows`. Права администратора приложению не нужны.

1. Завершите старую версию через значок в трее → **Выйти**. Запустите **Build.cmd**. Скрипт проверит логику, соберёт автономную версию для x64 или ARM64, проверит окна в деморежиме и запустит приложение с вашими данными.
2. Для следующих запусков открывайте **AIUsage.exe** в `Windows\artifacts\AI-Usage-win-x64` или `Windows\artifacts\AI-Usage-win-arm64`. При переносе копируйте папку целиком. В настройках можно включить запуск в трее при входе в Windows. Если перенесёте приложение, включите автозапуск заново из новой папки.
3. Щёлкните по сервису на панели задач, чтобы увидеть лимиты и время сброса. Раскройте «Токены» для разбивки по моделям и графика Codex. История охватывает последние 7 или 30 календарных дней, включая сегодня. Наведите мышь на столбец для точного значения.
4. F5 обновляет данные. Esc закрывает настройки или сворачивает окно в трей. Повторный запуск возвращает окно. Для полного выхода выберите **Выйти**.

**Run.cmd** запускает приложение из исходников, **Run-Demo.cmd** показывает примеры без чтения аккаунтов, записи настроек и запросов к сервисам.

### Учётные записи

- **Codex**. Войдите в Codex Desktop под своей учётной записью, откройте **Аккаунты → Codex** в AI Usage и нажмите **Обновить**. Для актуальных лимитов приложение ищет встроенный компонент Codex Desktop и запрашивает данные через локальный `app-server`. Если компонент не найден, используется уже установленный CLI. Переменная `CODEX_USAGE_CODEX_BIN` с абсолютным путём к исполняемому файлу имеет приоритет.
- **Локальные данные Codex**. Если получить лимиты напрямую не удалось, AI Usage показывает историю из `CODEX_HOME` или `%USERPROFILE%\.codex`. Для лимитов подходят записи не старше часа до момента сброса. Источник данных указан в разделе «Аккаунты».
- **Cursor**. В разделе **Аккаунты** введите свой токен доступа Cursor. По умолчанию он действует до выхода. Если выбрать «Запомнить на этом компьютере», после успешной проверки приложение сохранит токен через Windows DPAPI в `%LOCALAPPDATA%\AI Usage\cursor.dat` для текущего пользователя. «Отключить» удалит сохранённый токен. Переменная `CURSOR_USAGE_TOKEN` имеет приоритет при запуске. Приложение отправляет токен только на `api2.cursor.sh`. Автоматического входа через установленный Cursor нет.
- Настройки хранятся в `%LOCALAPPDATA%\AI Usage\settings.json`. Уведомления выключены по умолчанию. При включении они появляются при пересечении 80%, 90% и 100% в пределах одного периода.

### Панель задач

Индикатор занимает первое свободное место у левого края основной панели задач. В разделе **Настройки → Показывать на панели задач → Сервисы** выберите **Оба**, **Cursor** или **Codex**. Рядом с иконкой Cursor показан процент расхода с одним знаком после запятой. Для Codex первое число показывает расход за пять часов, второе — за неделю. Если доступен только недельный лимит, перед ним стоит «нед». Щёлкните по иконке или числу, чтобы перейти к карточке сервиса.

Включите «Показывать остаток лимита», чтобы видеть доступную долю вместо расхода. Выбор влияет на панель задач и подсказку в трее. Оба сервиса остаются в основном окне. При обычном запуске выбор сохраняется. В деморежиме по умолчанию видны оба сервиса.

Если слева есть кнопка «Пуск» или погода, индикатор сместится за них. Для точной настройки включите **Выбрать положение вручную** и переместите ползунок. Ручной режим не проверяет занятость позиции. Индикатор выводится поверх панели. Чтобы увидеть координаты и результат проверки отрисовки, наведите мышь на подсказку под выбором сервисов.

## Test on Windows 11

Extract the entire archive. Install the [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0) and allow NuGet access for the first build. Quit any older copy from the tray. In the `Windows` folder, run **Build.cmd** to test, publish a self-contained x64 or ARM64 build, smoke-test the UI and launch live usage. No elevation is required. Next time, open **AIUsage.exe** under `Windows\artifacts\AI-Usage-win-x64` or `Windows\artifacts\AI-Usage-win-arm64`. Keep the entire output folder together. Enable sign-in startup in Settings after moving it to a permanent location.

**Run.cmd** runs live from source. **Run-Demo.cmd** skips account access and settings writes. F5 refreshes usage. Esc returns from settings or hides the window. Expand Tokens for model counts and daily Codex activity over 7 or 30 local calendar days including today. Hover over a bar for the exact count.

Choose **Show remaining quota** for available percentages instead of usage. The meter uses the first free space at the left edge of the primary taskbar. Choose **Both**, **Cursor** or **Codex** in **Settings → Show on the taskbar → Services**. The Cursor icon shows usage to one decimal place. Codex shows five-hour and weekly usage in that order. A lone weekly percentage is marked “wk”. Click an icon or percentage to open the corresponding provider card. This selection updates the taskbar and tray tooltip, and leaves both providers in the main window. Normal launches remember the selection. Demo mode starts with both.

For manual positioning, enable **Choose position manually** and move the slider to a free space. The indicator sits over the taskbar. Hover over the position hint in Settings for actual window coordinates and rendering diagnostics. Closing the main window keeps the app in the tray.

- Sign in to Codex Desktop and choose **Accounts → Codex → Refresh**. AI Usage looks for the bundled app-server in the Windows package and user installation. An existing CLI is a fallback. An absolute executable path in `CODEX_USAGE_CODEX_BIN` takes precedence.
- **Accounts** shows the active source. If live limits are unavailable, AI Usage reads local sessions under `CODEX_HOME` (default `%USERPROFILE%\.codex`). Local limits expire after one hour or at reset.
- Enter a Cursor access token in **Accounts**. It goes only to `api2.cursor.sh`. Opt in to remember it after a successful check using Windows DPAPI for the current user in `%LOCALAPPDATA%\AI Usage\cursor.dat`. Disconnect removes the saved token. An explicit `CURSOR_USAGE_TOKEN` overrides storage at startup. Cursor desktop sign-in is not imported.
- Preferences are saved in `%LOCALAPPDATA%\AI Usage\settings.json` without tokens. Optional notifications fire when usage crosses 80%, 90% or 100% in a given window.

## Build and test

Run from the `Windows` directory. Only the core tests are cross-platform.

```powershell
dotnet run --project AIUsage.Tests -c Release
dotnet build AIUsage.slnx -c Release
dotnet run --project AIUsage.Windows -c Release -- --smoke-test
dotnet run --project AIUsage.Windows -c Release -- --demo
./Publish.ps1 win-x64
./Publish.ps1 win-arm64
```

The smoke test loads the demo, visits the four navigation pages, checks the compact layout, checks each icon and label off-screen in all three modes and both themes and exits without attaching to Explorer. Check the actual taskbar in an interactive Windows session. The publish script writes unsigned, self-contained ZIP archives and SHA-256 files under `artifacts`. Extract a matching archive and run `AIUsage.exe` without installing the SDK. Portable builds do not check for updates.

The project uses WPF UI and Microsoft.Windows.CsWin32. Cursor and Codex artwork comes from the same Lobe Icons assets as the macOS app. See [license](../Resources/LobeIcons-LICENSE.txt).

## Windows releases

Use .NET 10 and Inno Setup 6.3 or later on Windows. Run `./Package.ps1` from this folder to create two self-contained installers, two portable ZIPs and `artifacts/SHA256SUMS.txt`. The installers are unsigned. The x64 install/uninstall test runs on a clean Windows CI machine only.

For 1.4.0 and later follow the [shared release checklist](../docs/RELEASING.md). Use one `vX.Y.Z` tag. The manual Windows workflow builds test artifacts only. The shared workflow creates one draft with the release notes from [CHANGELOG.md](../CHANGELOG.md).

Install 1.4.0 manually over Windows 1.3.x once. Installed versions from 1.4.0 check the 100 most recent releases at launch and every six hours, including stable `vX.Y.Z` and legacy `windows-vX.Y.Z` tags. Setup must match the CPU and version. The updater verifies the file size and GitHub SHA-256 digest before running the installer. This relies on GitHub release access and does not provide an independent publisher signature.

Open **About → Open source licenses** to read the license files offline. Keep the root `LICENSE`, `NOTICE.txt`, Windows notices and `Resources/LobeIcons-LICENSE.txt` with the source tree when building.

Setup installs per user. Uninstall keeps preferences and saved account data. Disconnect Cursor in Accounts before uninstalling to remove its saved token.
