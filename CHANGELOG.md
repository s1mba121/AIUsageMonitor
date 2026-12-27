# Changelog

## 1.7.0

### English

- Customize the macOS menu bar with five layouts, service order, selected limits, colors and progress rings. The usage panel stays in place when the menu bar hides.
- Set up usage forecasts, reset reminders, restored quota alerts and unused weekly quota notifications. Click an alert to open the corresponding service.
- Use the redesigned Settings window to manage services, appearance, privacy and widgets. Preview each widget size, save templates and choose readings, remaining quota, charts and click actions. Manually selected readings keep their place when data is missing.
- Enabled services refresh on wake. Turning a service off under **Settings → Menu Bar** pauses background polling. Open its tab to refresh on demand.
- Claude Code limits expire at reset or one hour after capture. Older Codex and Claude session records are summarized to reduce memory use.
- Windows packages are included with no functional changes.

### Русский

- Настройте строку меню macOS. Доступны пять режимов, порядок сервисов, выбор лимитов, цвета и кольца прогресса. Панель расхода остаётся на месте, когда строка меню скрывается.
- Включите прогноз исчерпания лимита, напоминания о сбросе, восстановлении лимита и неиспользованном недельном остатке. Нажатие на уведомление открывает нужный сервис.
- В обновлённых настройках можно управлять сервисами, оформлением, конфиденциальностью и виджетами. Настройте каждый размер виджета в предпросмотре, сохраните шаблоны, выберите показатели, расход или остаток, графики и действия по нажатию. Выбранные вручную строки сохраняют место, даже если данных пока нет.
- После пробуждения Mac включённые сервисы обновляются сразу. Если выключить сервис в разделе **«Настройки → Строка меню»**, фоновое обновление приостановится. Чтобы запросить данные вручную, откройте его вкладку.
- Лимиты Claude Code действуют до сброса или один час после замера. Старые записи сессий Codex и Claude сворачиваются в сводки, чтобы сократить расход памяти.
- Сборки Windows включены в выпуск без изменений функциональности.

[Source code / Исходный код](https://github.com/s1mba121/AIUsageMonitor/releases/download/v1.7.0/AI-Usage-1.7.0-source.zip) · [English](https://github.com/s1mba121/AIUsageMonitor/blob/v1.7.0/README.md) · [Русский](https://github.com/s1mba121/AIUsageMonitor/blob/v1.7.0/README.ru.md)

## 1.6.1

### English

- Windows now shows the taskbar background behind the usage meter. The rounded highlight still appears on hover, and you can click anywhere in the meter, including the gaps between numbers.
- No changes to macOS functionality in this release.

### Русский

- В Windows убрали прямоугольную подложку под индикатором расхода на панели задач. При наведении остаётся скруглённая подсветка. Нажать можно в любом месте индикатора, в том числе между цифрами.
- Функции приложения для macOS не изменились.

[Source code / Исходный код](https://github.com/s1mba121/AIUsageMonitor/releases/download/v1.6.1/AI-Usage-1.6.1-source.zip) · [English](https://github.com/s1mba121/AIUsageMonitor/blob/v1.6.1/README.md) · [Русский](https://github.com/s1mba121/AIUsageMonitor/blob/v1.6.1/README.ru.md)

## 1.6.0

### English

- Choose a main monitor in **System** on Windows. In **Notifications**, choose where alert cards appear, how long they stay and how loud they sound.
- Get alerts when the first reading in a window already exceeds a threshold, when a limit is restored or when usage is likely to reach the limit soon. Optional reminders cover upcoming resets, unused weekly quota and available updates.
- On macOS, Codex no longer receives the Cursor token. Live limits expire after an hour. Claude and Codex read transcripts in chunks and skip lines over 1 MiB.
- Both platforms reuse unchanged Claude account details and preserve custom status line commands that mention the bridge filename. The Windows bridge uses `-ExecutionPolicy Bypass` for its PowerShell process.

### Русский

- В Windows выберите основной монитор в разделе **Система**. В разделе **Уведомления** настройте экран, положение карточек, длительность показа и громкость звука.
- Приложение предупредит, если порог уже достигнут при первой проверке периода, лимит восстановился или скоро закончится. Можно включить напоминания о скором сбросе, неиспользованном недельном лимите и доступных обновлениях.
- В macOS Codex больше не получает токен Cursor. Через час данные о лимитах из Codex перестают считаться актуальными. Журналы Claude и Codex читаются частями, строки длиннее 1 МиБ пропускаются.
- На обеих платформах приложение повторно использует неизменившиеся данные аккаунта Claude и сохраняет пользовательские команды с именем скрипта моста. В Windows мост запускает PowerShell с параметром `-ExecutionPolicy Bypass` для этого процесса.

[Source code / Исходный код](https://github.com/s1mba121/AIUsageMonitor/releases/download/v1.6.0/AI-Usage-1.6.0-source.zip) · [English](https://github.com/s1mba121/AIUsageMonitor/blob/v1.6.0/README.md) · [Русский](https://github.com/s1mba121/AIUsageMonitor/blob/v1.6.0/README.ru.md)

## 1.5.0

### English

- Claude Code is now a provider on macOS and Windows. See five-hour and weekly limits, optional spend limits, token breakdowns and alerts.
- Token usage is read from local Claude transcripts. To see limits, enable the optional status line bridge. It does not access OAuth credentials or Keychain, keeps your existing status line command and restores it when disabled. On Windows the bridge runs with the default PowerShell execution policy.
- Refreshed the Claude view on macOS with shared activity charts, clearer transcript and status line read errors, and more reliable popover sizing.
- Redesigned the Windows app for Windows 11: Fluent navigation with **Limits**, **Widget**, **System** and **About** pages, refreshed icons and artwork, and instant app theme switching.
- The Windows taskbar meter now shows up to three chosen values across Cursor, Codex and Claude Code, supports left, right and manual placement on a selected display, and opens a compact flyout with limits and reset times when clicked.
- Windows **System** now includes a tray icon toggle, update check feedback and the option to open the releases page from portable builds.

### Русский

- Добавили Claude Code на macOS и Windows: пятичасовой и недельный лимиты, лимит расходов (если есть), разбивка по токенам и уведомления.
- Расход токенов читается из локальных записей сессий Claude. Для лимитов включите мост строки состояния. Он не обращается к OAuth-данным и Keychain, сохраняет вашу прежнюю команду и восстанавливает её при отключении. В Windows мост запускается при стандартной политике выполнения PowerShell.
- Обновили раздел Claude в macOS: общие графики активности, понятные сообщения об ошибках чтения диалогов и строки состояния, более надёжный размер всплывающего окна.
- Переработали интерфейс Windows в стиле Windows 11: навигация **Лимиты**, **Виджет**, **Система** и **О приложении**, обновлённые значки и оформление, мгновенное переключение темы приложения.
- Индикатор на панели задач Windows теперь показывает до трёх выбранных показателей Cursor, Codex и Claude Code, размещается слева, справа или вручную на выбранном экране, а по щелчку открывает компактную панель с лимитами и временем сброса.
- В разделе **Система** Windows появились скрытие значка в трее, понятный результат проверки обновлений и переход на страницу релизов из портативной сборки.

[Source code / Исходный код](https://github.com/s1mba121/AIUsageMonitor/releases/download/v1.5.0/AI-Usage-1.5.0-source.zip) · [English](https://github.com/s1mba121/AIUsageMonitor/blob/v1.5.0/README.md) · [Русский](https://github.com/s1mba121/AIUsageMonitor/blob/v1.5.0/README.ru.md)

## 1.4.0

### English

- On macOS, sign in to Codex Desktop to see live limits without installing a separate CLI. Weekly-only plans now show the weekly limit in the correct row. Missing usage no longer appears as zero.
- Choose **Show remaining quota** in Settings to switch from used to available quota in the Mac menu bar or Windows taskbar. Open a provider for the full usage breakdown.
- Windows now also warns at 90%. Both apps offer optional alerts at 80%, 90% and 100% of usage.
- Open **About → Open source licenses** to review licenses locally. AI Usage is now licensed under GPL-3.0-or-later.

**macOS 14+** · Open the universal DMG and drag AI Usage to Applications. The ZIP contains the same app for Apple Silicon and Intel.

**Windows 11** · Quit AI Usage from the tray. Choose the x64 Setup for Intel or AMD, or ARM64 Setup for Windows on ARM. Both include .NET. The installers are unsigned. Compare the downloaded file with `SHA256SUMS.txt`.

**Windows 1.3.x users** · Install 1.4.0 manually once. The older updater only looks for Windows-specific releases. Installed copies of 1.4.0 will check for shared releases. Portable ZIPs always update manually.

### Русский

- На Mac для актуальных лимитов достаточно войти в Codex Desktop. Отдельная установка CLI больше не требуется. Исправили отображение тарифов с одним недельным лимитом и убрали ложные нули при отсутствии данных.
- Включите показ остатка в настройках, чтобы видеть доступный лимит в строке меню macOS или на панели задач Windows. Подробная сводка по-прежнему показывает расход.
- В Windows добавили предупреждение при 90%. На обеих платформах можно включить уведомления при расходе 80%, 90% и 100%.
- Лицензии доступны без интернета в разделе «О приложении → Лицензии открытого ПО». AI Usage переходит на GPL-3.0-or-later.

**macOS 14 и новее** · Откройте универсальный DMG и перетащите AI Usage в «Программы». В ZIP находится то же приложение для Apple Silicon и Intel.

**Windows 11** · Закройте AI Usage через трей. Для Intel и AMD выберите установщик x64, для Windows на ARM — ARM64. В оба установщика входит .NET. Установщики без цифровой подписи. Сверьте хеш файла с `SHA256SUMS.txt`.

**Для пользователей Windows 1.3.x** · Один раз установите 1.4.0 вручную. Раньше приложение искало только отдельные релизы Windows. Установленная версия 1.4.0 будет проверять общие релизы. Портативные ZIP всегда обновляются вручную.

[Source code / Исходный код](https://github.com/s1mba121/AIUsageMonitor/releases/download/v1.4.0/AI-Usage-1.4.0-source.zip) · [English](https://github.com/s1mba121/AIUsageMonitor/blob/v1.4.0/README.md) · [Русский](https://github.com/s1mba121/AIUsageMonitor/blob/v1.4.0/README.ru.md)

## 1.3.0

### English

Add AI Usage to your Mac desktop or Notification Center. The small widget shows Cursor and both Codex limits. The medium widget also shows reset times. Click either size to open detailed usage. Keep AI Usage running in the menu bar for fresh data.

### Русский

Добавьте AI Usage на рабочий стол Mac или в Центр уведомлений. Малый виджет показывает расход Cursor и оба лимита Codex, средний — ещё и время сброса. Нажмите на виджет, чтобы открыть подробную статистику. Для обновления данных оставьте AI Usage запущенным в строке меню.

## 1.2.0

### English

- Choose **Settings…** from the gear menu or press **⌘,** to manage language, menu bar icons, refresh interval, launch at login, updates and notifications in one window.
- Open **About AI Usage** to see your version, build number and a link to the project on GitHub.

### Русский

- Выберите **«Настройки…»** в меню с шестерёнкой или нажмите **⌘,**. В одном окне можно выбрать язык, значки, интервал обновления данных, настроить автозапуск, обновления и уведомления.
- В окне **«Об AI Usage»** доступны версия приложения, номер сборки и ссылка на проект на GitHub.

## 1.1.0

### English

- AI Usage checks for updates on every launch and daily while running. Once an update is ready, you can restart now or install it on quit.
- Enable usage notifications for Cursor and Codex at 80%, 90% and 100%. Each limit is tracked separately.
- Install this version manually once to receive future updates through Sparkle.

### Русский

- AI Usage проверяет обновления при каждом запуске и раз в сутки во время работы. После загрузки можно обновить приложение сразу с перезапуском или при выходе.
- Включите уведомления при расходовании 80%, 90% и 100% лимита. Приложение отслеживает каждый лимит Cursor и Codex отдельно.
- Один раз установите эту версию вручную. Следующие обновления будут приходить через Sparkle.

## 1.0.6

### English

Open AI Usage from Applications while the installer is mounted. On first launch, you can eject the disk image, eject it and move the DMG to the Trash, or keep it mounted.

### Русский

Запустите AI Usage из «Программ», пока образ установщика подключён. При первом запуске можно извлечь образ, извлечь его и переместить DMG в Корзину или оставить образ подключённым.

## 1.0.5

### English

The universal DMG now opens in a compact installer window. Drag AI Usage onto Applications, then launch it from Applications. The app supports macOS 14 or later on Apple Silicon and Intel.

### Русский

Универсальный DMG теперь открывается в компактном окне установки. Перетащите AI Usage в «Программы» и запустите приложение оттуда. Поддерживаются Mac с Apple Silicon и Intel на macOS 14 и новее.

## 1.0.4

The mounted DMG failed strict signature verification. No packages were published.

Проверка подписи приложения внутри DMG завершилась ошибкой. Пакеты не публиковались.

## 1.0.3

### English

AI Usage brings Cursor and Codex to the macOS menu bar. Click either icon to see quota usage, reset times, token counts and the models behind them.

- Track the weekly Grok pool or Cursor plan limit, request counts and estimated cost.
- Check five-hour and weekly Codex limits, credits and 14 days of activity.
- Switch between English and Russian, choose the menu bar icons and set a refresh interval.

**Install on macOS 14 or later** — Download the universal DMG, drag AI Usage to Applications and open it there. The ZIP contains the same app. Both packages support Apple Silicon and Intel.

The app uses your existing sign-ins. Cursor may request Keychain access. Live Codex limits require the Codex CLI. See the [setup guide](https://github.com/s1mba121/AIUsageMonitor#connect-your-accounts).

### Русский

AI Usage показывает расход Cursor и Codex в строке меню macOS. Нажмите на значок сервиса, чтобы увидеть лимиты, время сброса и расход токенов по моделям.

- Проверяйте недельный пул Grok или лимит тарифа Cursor, число запросов и оценку стоимости.
- Следите за пятичасовым и недельным лимитами Codex, кредитами и активностью за 14 дней.
- Переключайте язык между русским и английским, выбирайте значки и частоту обновления.

**Установка на macOS 14 и новее** — Скачайте универсальный DMG, перетащите AI Usage в «Программы» и откройте его оттуда. В ZIP находится то же приложение. Оба пакета подходят для Apple Silicon и Intel.

Приложение использует ваши текущие аккаунты. Для Cursor может понадобиться доступ к связке ключей. Для актуальных лимитов Codex нужен Codex CLI. Подробнее в [инструкции](https://github.com/s1mba121/AIUsageMonitor/blob/main/README.ru.md).

## 1.0.2

The release workflow still depended on Apple Silicon runner availability.

Подготовка релиза зависела от доступности машин Apple Silicon в GitHub Actions.

## 1.0.1

Both native builds passed. The release stopped during signing setup.

Обе сборки прошли тесты. Подготовка релиза остановилась на этапе настройки подписи.

## 1.0.0

The Intel build stopped during icon rendering. No packages were published.

Сборка для Intel остановилась при отрисовке иконки. Пакеты не публиковались.
