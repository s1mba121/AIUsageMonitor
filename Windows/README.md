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

Индикатор занимает первое свободное место у левого края основной панели задач. В разделе **Настройки → Показывать на панели задач → Сервисы** выберите **Оба**, **Cursor** или **Codex**. Рядом с иконкой Cursor показан процент расхода с одним знаком после запятой. Для Codex первое число показывает расход за пять часов, второе — за неделю. Если доступен только недельный лимит, перед ним стоит «нед». Щёлкните по иконке или числу, чтобы перейти к карточке сервиса.

Выбор влияет на панель задач и подсказку в трее. Оба сервиса остаются в основном окне. При обычном запуске выбор сохраняется. В деморежиме по умолчанию видны оба сервиса.

Если слева есть кнопка «Пуск» или погода, индикатор сместится за них. Для точной настройки включите **Выбрать положение вручную** и переместите ползунок. Ручной режим не проверяет занятость позиции. По умолчанию индикатор выводится поверх панели. В режиме **Встроить в Проводник** после трёх неудачных проверок видимости приложение само переключается на отдельное окно в том же месте. Чтобы увидеть координаты и результат проверки отрисовки, наведите мышь на подсказку под выбором сервисов.

## Test on Windows 11

Extract the entire archive. Install the [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0) and allow NuGet access for the first build. Open the `Windows` folder and run **Run-Demo.cmd** for sample data. Demo mode skips account access and settings writes. Choose **Quit** from the tray, then use **Run.cmd** for live usage. No elevation is required.

The meter uses the first free space at the left edge of the primary taskbar. Choose **Both**, **Cursor** or **Codex** in **Settings → Show on the taskbar → Services**. The Cursor icon shows usage to one decimal place. Codex shows five-hour and weekly usage in that order. A lone weekly percentage is marked “wk”. Click an icon or percentage to open the corresponding provider card. This selection updates the taskbar and tray tooltip, and leaves both providers in the main window. Normal launches remember the selection. Demo mode starts with both.

For manual positioning, enable **Choose position manually** and move the slider to a free space. The default display mode is an overlay. If **Embed directly in Explorer** is enabled, three consecutive display failures switch back to the overlay. Hover over the position hint in Settings for actual window coordinates and rendering diagnostics. Closing the main window keeps the app in the tray.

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

The smoke test loads the demo, checks each icon and label off-screen in all three modes and both themes and exits without attaching to Explorer. Check the actual taskbar in an interactive Windows session. The publish script writes unsigned, self-contained ZIP archives and SHA-256 files under `artifacts`. Extract a matching archive and run `AIUsage.exe` without installing the SDK. No Windows automatic updater is included.

The project uses WPF UI and Microsoft.Windows.CsWin32. Cursor and Codex artwork comes from the same Lobe Icons assets as the macOS app. See [license](../Resources/LobeIcons-LICENSE.txt).
