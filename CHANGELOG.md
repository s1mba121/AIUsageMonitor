# Changelog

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
