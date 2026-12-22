# AI Usage

Одно приложение для строки меню macOS, которое объединяет **Cursor Usage** и **Codex Usage**.
Старые приложения и их исходники остаются на месте — это отдельное, новое приложение.

## Что умеет

- **Две вкладки в одном поповере** — `Cursor` и `Codex`. Выберите приложение по значку в верхней части окна. В строке меню значки монохромные и меняют цвет вместе с оформлением macOS.
- **Гибкая строка меню** (шестерёнка → «В строке меню»):
  - `Cursor` — только индикатор Cursor / Grok: `42.1%`.
  - `Codex` — только индикатор Codex: `66% · 10%` (5 часов · неделя).
  - `Оба` (по умолчанию) — два отдельных индикатора рядом. Клик по индикатору Cursor открывает поповер сразу на вкладке Cursor, клик по индикатору Codex — на вкладке Codex.
- Если убрать один из индикаторов из строки меню (Cmd-перетаскивание), приложение автоматически переключится на оставшийся.
- **Вкладка Cursor / Grok** — недельный пул Grok, сброс, токены Cursor за текущий цикл или 30 дней, запросы, оценка стоимости и разбивка по моделям.
- **Вкладка ChatGPT Codex** — лимит 5 часов, недельный лимит, кредиты, токены Codex за 5 часов / 7 / 30 дней, запросы, модели и активность за 14 дней.
- Общее для обоих источников обновление: 30 секунд / 1 минута / 5 минут.
- Автозапуск при входе (для нового приложения).
- Ссылки на кабинет Cursor и лимиты ChatGPT, выход — в меню шестерёнки.

## Как читать сводку

Полоса показывает использованную долю лимита. Наведите на неё указатель, чтобы узнать остаток. Под полосой видны время до сброса и дата. При расходе от 70% полоса становится оранжевой, от 90% — красной. Прочерк означает, что свежих данных пока нет. Если Cursor вернул только данные тарифа, заголовок меняется на «Лимит тарифа Cursor».

- Период для токенов и моделей сохраняется отдельно для каждой вкладки. На лимиты и график за 14 дней он не влияет.
- Нажмите «Показать все», чтобы развернуть список моделей. Последний столбец показывает долю токенов каждой модели за выбранный период. При наведении на модель видны её полное имя и точное число токенов. Наведите указатель на столбец графика Codex, чтобы посмотреть данные за день.
- В открытом окне доступны сочетания ⌘1 для Cursor, ⌘2 для Codex и ⌘R для обновления.
- Длинную сводку можно прокрутить. Переключатель вкладок и ссылка на личный кабинет остаются на месте.

## Сборка и установка

```bash
cd ~/projects/AIUsageMonitor
./build.sh --install
```

Скрипт соберёт `build/AI Usage.app`, скопирует его в `/Applications/AI Usage.app` и запустит.
Старые `/Applications/Cursor Usage.app` и `/Applications/Codex Usage.app` не удаляются и не изменяются.

Чтобы в строке меню не было дублей, закройте старые приложения (или отключите у них автозапуск) и пользуйтесь новым `AI Usage`.

Требования: macOS 14+, Xcode Command Line Tools (`swiftc`), установленный Codex CLI (`codex`) для API-данных Codex.

## Первый запуск и Keychain

Cursor хранит access token в `state.vscdb` в зашифрованном виде. Ключ лежит в Keychain в записи **Cursor Safe Storage** (account `Cursor`).

При первом запуске нового приложения macOS спросит доступ к этой записи. Введите пароль связки ключей и нажмите **«Разрешать всегда»**, чтобы приложение не спрашивало при каждом старте. Если случайно нажали «Отказать» — нажмите «Повторить» в поповере на вкладке Cursor.

Токен используется только в памяти приложения и уходит только на `api2.cursor.sh`. Приложение не пишет в базу Cursor.
Если Cursor закрыт и рядом со `state.vscdb` нет `-wal`/`-shm`, база читается в режиме `immutable` (только чтение).

## Источники данных

**Cursor**
- `~/Library/Application Support/Cursor/User/globalStorage/state.vscdb` + Keychain — токен и email.
- Dashboard API Cursor: `GetSandUsageStatus`, `GetCurrentPeriodUsage`, `GetPlanInfo`, `GetAggregatedUsageEvents`, `GetFilteredUsageEvents`.

**Codex**
- `~/.codex/sessions/**/*.jsonl` и `~/.codex/archived_sessions/**/*.jsonl` — токены и локальные снимки лимитов.
- `codex app-server --listen stdio://` — `account/rateLimits/read`, `account/usage/read`.
- `~/.codex/auth.json` — email из JWT.

Если API Cursor или Codex недоступен, соответствующая вкладка показывает баннер с ошибкой и кнопкой «Повторить» (Codex при этом продолжает работать на локальных сессиях).

## Разработка

```bash
# обычная сборка
./build.sh

# Превью обеих тем и проверка отображения на тестовых данных.
# Снимки сохраняются в build/*.png. Сеть и связка ключей не используются.
./Tests/previews.sh

# дополнительное отладочное окно
AI_USAGE_DEBUG_WINDOW=1 "./build/AI Usage.app/Contents/MacOS/AIUsage"

# открыть сразу вкладку Codex
AI_USAGE_DEBUG_WINDOW=1 AI_USAGE_TAB=codex "./build/AI Usage.app/Contents/MacOS/AIUsage"

# подставить токен Cursor без Keychain (только для отладки)
CURSOR_USAGE_TOKEN="$(cat token.txt)" AI_USAGE_DEBUG_WINDOW=1 "./build/AI Usage.app/Contents/MacOS/AIUsage"

# сразу открыть нужный период
CURSOR_USAGE_PERIOD=monthly CODEX_USAGE_PERIOD=month AI_USAGE_DEBUG_WINDOW=1 ...
```

Структура:

- `Sources/AIUsageApp.swift` — `MenuBarExtra` для Cursor и Codex, `AppDelegate`, отладочное окно.
- `Sources/AppSettings.swift` — режим строки меню (`Cursor` / `Codex` / `Оба`) и общий интервал обновления.
- `Sources/RootPopover.swift` — поповер с переключателем вкладок, кнопкой обновления и меню настроек.
- `Sources/MenuBarLabels.swift` — индикаторы строки меню.
- `Sources/Shared.swift` — форматирование и состояния загрузки и ошибок.
- `Sources/LimitRow.swift` и `Sources/UsageBreakdown.swift` — общие блоки лимитов, токенов и моделей.
- `Sources/ProviderIcons.swift` — значки из Cursor.app и Codex.app в `~/Applications` и `/Applications`. Для строки меню и для машин без этих приложений в сборку включены [значки Lobe Icons](https://github.com/lobehub/lobe-icons/tree/master/packages/static-svg/icons). Лицензия MIT находится в `Resources/LobeIcons-LICENSE.txt`.
- `Sources/AppIcon.swift` — знак приложения. При сборке `Tools/RenderIcon.swift` создаёт из него `Contents/Resources/AppIcon.icns`.
- `Sources/Cursor/` — модели, чтение токена, API-клиент, хранилище и вкладка Cursor.
- `Sources/Codex/` — модели, чтение сессий, клиент `codex app-server`, хранилище и вкладка Codex.
