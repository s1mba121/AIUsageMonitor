# AI Usage for Windows · Preview

[Русский](#проверка-на-windows-11) · [English](#test-on-windows-11)

## Проверка на Windows 11

Распакуйте архив целиком. Для сборки нужны [SDK .NET 10](https://dotnet.microsoft.com/download/dotnet/10.0) и доступ к NuGet. Файлы запуска находятся в папке `Windows`. Права администратора приложению не нужны.

1. Запустите **Run-Demo.cmd**. В деморежиме используются примеры данных. Приложение не читает историю, не обращается к сервисам и не сохраняет настройки.
2. Проверьте индикатор на основной панели задач. Слева показан расход Cursor, справа — расход Codex за 5 часов и неделю. Щелчок открывает окно с лимитами и временем сброса. Раскройте «Токены» для разбивки по моделям.
3. Откройте настройки. Проверьте смену языка, обновление и плавающий виджет. Его можно переместить мышью и дважды щёлкнуть для открытия окна.
4. Закройте окно крестиком. Приложение останется в трее. Выберите **Выйти** в меню значка, затем запустите **Run.cmd** для своих данных.

### Учётные записи

- **Codex**. Выполните `codex login` в установленном Codex CLI. Приложение запрашивает лимиты у локального `codex app-server`. Поддерживаются `codex.exe`, установка через npm с Node.js и абсолютный путь к исполняемому файлу в `CODEX_USAGE_CODEX_BIN`. При недоступности CLI приложение показывает сведения из локальных сессий в `CODEX_HOME` или `%USERPROFILE%\.codex`. Для лимитов используются записи не старше часа. Прочерк означает отсутствие актуальных данных.
- **Cursor**. Введите собственный токен доступа Cursor в настройках на время сеанса или укажите его через `CURSOR_USAGE_TOKEN` перед запуском. Пароль от аккаунта не подходит. Приложение отправляет токен только на `api2.cursor.sh` и не сохраняет его в настройках. Вход через уже установленное приложение Cursor в этой версии не реализован.
- Настройки хранятся в `%LOCALAPPDATA%\AI Usage\settings.json`. Уведомления выключены по умолчанию. При включении они появляются при пересечении 80% и 100% в пределах одного периода.

### Панель задач

Три столбика на основной панели задач показывают расход Cursor и двух лимитов Codex. Наведите мышь для точных процентов или нажмите, чтобы открыть приложение. Индикатор ищет свободное место рядом со значками. Если он не появился или перекрывает кнопку, откройте **Настройки → Показывать на панели задач → Выбрать положение вручную** и переместите ползунок. Ручной режим не проверяет занятость позиции. В настройках видны фактические координаты, размеры окна и результат проверки отрисовки. По умолчанию включено **Встроить в Проводник**. Если индикатор перекрыт или не отрисован три проверки подряд, приложение само переключается на отдельное окно поверх той же панели. Для принудительного переключения снимите флажок.

## Test on Windows 11

Extract the entire archive. Install the [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0) and allow NuGet access for the first build. Open the `Windows` folder and run **Run-Demo.cmd** for sample data. Demo mode skips account access and settings writes. Choose **Quit** from the tray, then use **Run.cmd** for live usage. No elevation is required.

The meter on the primary taskbar shows three bars for Cursor, Codex five-hour usage and Codex weekly usage. Hover for exact percentages or click to open details. If the meter is missing or overlaps an icon, go to **Settings → Show on the taskbar → Choose position manually** and move the slider to an empty space. Manual placement ignores occupied slots. Settings report the actual window bounds, painting and hit test results. Embedding is on by default. Three consecutive failures switch the meter to an independent overlay at the same location. Clear **Embed directly in Explorer** to use a separate overlay. Closing the main window keeps the app in the tray.

- Codex uses the local signed-in CLI or falls back to local JSONL sessions under `CODEX_HOME` (default `%USERPROFILE%\.codex`). Use `codex login` for live data. The executable override is `CODEX_USAGE_CODEX_BIN`. Local limits expire after one hour or at reset.
- Supply a Cursor access token in Settings for this session or via `CURSOR_USAGE_TOKEN`. It goes only to `api2.cursor.sh`. This preview does not reuse Cursor desktop sign-in.
- Preferences are saved in `%LOCALAPPDATA%\AI Usage\settings.json` without tokens. Optional notifications fire when usage crosses 80% or 100% in a given window.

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

The smoke test loads the demo, checks the pixels in all three meter bars off-screen and exits without attaching to Explorer. Check the actual taskbar in an interactive Windows session. The publish script writes unsigned, self-contained ZIP archives and SHA-256 files under `artifacts`. Extract a matching archive and run `AIUsage.exe` without installing the SDK. No Windows automatic updater is included.

The project uses WPF UI and Microsoft.Windows.CsWin32. Cursor and Codex artwork comes from the same Lobe Icons assets as the macOS app. See [license](../Resources/LobeIcons-LICENSE.txt).
