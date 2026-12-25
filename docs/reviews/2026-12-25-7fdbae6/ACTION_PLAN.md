# План исправлений (Action Plan)

- **Проект:** AI Usage
- **Commit:** `7fdbae686647a80c7718952d91decd09bee27be1`
- **Дата:** 2026-12-25
- **Всего подтверждённых проблем:** 12 (Critical 0, High 1, Medium 8, Low 3). Отдельно: 2 гипотезы (H-001, H-002).

## P0 — обязательные блокирующие исправления (до релиза/тега)

### P0.1 — CR-001: Добавить `-ExecutionPolicy Bypass` в Windows-команду моста Claude Code

- **ID:** CR-001 (HIGH)
- **Необходимые действия:**
  - Изменить `ClaudeStatusline.CommandString` на `powershell -NoProfile -ExecutionPolicy Bypass -File "..."`.
  - Обновить `Windows/AIUsage.Tests/Program.cs`: проверять фактическую `CommandString` и запускать скрипт с её аргументами, а не с отдельной строкой `-ExecutionPolicy Bypass`.
  - Проверить поведение при `Restricted`-политике и предусмотреть понятную диагностику, если Group Policy запрещает даже `Bypass`.
- **Критерии приёмки:** На Windows 11 с `Get-ExecutionPolicy = Restricted` включение моста и один запрос в Claude Code создают/обновляют `aiusage-statusline.json`; предыдущая команда строки состояния вызывается и выводит результат; тест, использующий `CommandString`, проходит.
- **Сложность:** S
- **Способ проверки:** `dotnet run --project Windows/AIUsage.Tests -c Release`; ручной/скриптовый тест на Windows 11 с политикой Restricted; проверка `settings.json` и cache/previous файлов.

### P0.2 — CR-002: Обновить политику конфиденциальности и документацию для Claude Code

- **ID:** CR-002 (MEDIUM, блокирует Store/публичный релиз из-за раскрытия данных)
- **Необходимые действия:**
  - Добавить в `docs/privacy.md` раздел Claude Code: читаемые файлы (`~/.claude/projects/**/*.jsonl`, `~/.claude.json`, `~/.claude/settings.json`, cache), запись/изменение `statusLine`, `aiusage-statusline.sh`/`.ps1`, `aiusage-statusline-previous`, `aiusage-statusline.json`, срок хранения/удаления, отсутствие передачи данных разработчику.
  - Обновить `README.md`, `README.ru.md`, `docs/macOS.md`, `docs/macOS.ru.md`, `Windows/README.md` (провайдер Claude, настройка моста, актуальные варианты выбора сервисов taskbar, 3 провайдера).
  - Синхронизировать `Properties/Description` и `uap:VisualElements/Description` в `Windows/AIUsage.Windows/Package.appxmanifest`.
- **Критерии приёмки:** `grep -i claude docs/privacy.md` находит раздел с перечислением файлов и модификаций; README/Windows README описывают Claude Code и мост; оба Description в манифесте согласованы; чек-лист `docs/RELEASING.md` пройден.
- **Сложность:** S
- **Способ проверки:** Ручная проверка diff документации; линт/скрипт проверки ключевых слов и манифеста.

### P0.3 — CR-012: Привести релизную ветку/версию в порядок

- **ID:** CR-012 (MEDIUM)
- **Необходимые действия:**
  - Синхронизировать `windows-win11-design` с `origin/main` (включить исправления Claude из PR #6) — rebase/merge.
  - Выбрать новую версию (не `1.5.0`), обновить `Info.plist` (`CFBundleShortVersionString`, `CFBundleVersion`), `Windows/Directory.Build.props`, `Package.appxmanifest` (4 части) и добавить раздел в `CHANGELOG.md`.
  - Разобраться с неотслеживаемыми файлами `.github/prompts/`, `.github/scripts/`, `.github/workflows/ai-code-review.yml` (удалить из рабочей директории или оформить отдельным PR с валидным содержимым).
- **Критерии приёмки:** `git merge-base --is-ancestor origin/main HEAD` успешно; `git status --porcelain` пуст (кроме ожидаемых артефактов); `Scripts/check-version.sh v<НоваяВерсия>` проходит; тег новой версии ещё не существует; CHANGELOG содержит раздел новой версии на EN/RU.
- **Сложность:** S
- **Способ проверки:** Git-команды из критериев, `Scripts/check-version.sh`, `python3 Tests/release.py`.

## P1 — исправить до ближайшего релиза

### P1.1 — CR-003: Удалять `CURSOR_USAGE_TOKEN` из окружения дочернего Codex на macOS

- **ID:** CR-003 (MEDIUM, Security)
- **Действия:** В `CodexAppServerClient.start` формировать `proc.environment` копией окружения без `CURSOR_USAGE_TOKEN`; добавить тест с фиктивным helper, проверяющим переменную.
- **Критерии приёмки:** Дочерний процесс Codex не видит `CURSOR_USAGE_TOKEN`; функциональность Codex не меняется; тест проходит.
- **Сложность:** S
- **Проверка:** `./Tests/codex.sh` + новый тест.

### P1.2 — CR-004: Исправить уведомления Windows для первого сэмпла и смены окна

- **ID:** CR-004 (MEDIUM)
- **Действия:** В `Threshold.Crossed` считать базовую линию 0 при первом наблюдении и при смене `Reset`; выбирать/эмитить срабатывание для максимального пересечённого порога; синхронизировать с macOS; обновить существующий тест и добавить кейсы первого сэмпла >=80/90/100 и нового периода.
- **Критерии приёмки:** Новый `Threshold` на 95% возвращает `true`; новый `Reset` с 95% возвращает `true`; повторные обновления без пересечения не дублируют уведомление; тесты проходят на Windows.
- **Сложность:** S
- **Проверка:** `dotnet run --project Windows/AIUsage.Tests -c Release`.

### P1.3 — CR-005: Ограничить размер строки в macOS-ридерах JSONL

- **ID:** CR-005 (MEDIUM, Performance/Stability)
- **Действия:** Ввести `maxLineBytes` (например, 1 MiB) и флаг пропуска строки в `ClaudeSessionReader.process` и `CodexSessionReader.process`; не копировать весь `pending` на каждом чанке; добавить тесты на огромную строку.
- **Критерии приёмки:** Строка > 2 MiB не приводит к неограниченному росту памяти; следующая валидная строка учитывается; тесты Claude/Codex reader проходят.
- **Сложность:** M
- **Проверка:** Новые macOS-тесты (см. P1.5), профилирование на синтетическом файле.

### P1.4 — CR-006: Кэшировать чтение `~/.claude.json` при обновлении

- **ID:** CR-006 (MEDIUM, Performance)
- **Действия:** Кэшировать email с проверкой `mtime`/`size` на macOS и Windows; не парсить файл целиком каждый цикл; при изменении файла обновлять значение; добавить тесты/замеры.
- **Критерии приёмки:** Повторные `Read()` без изменения файла не вызывают повторный полный парсинг; изменение файла приводит к обновлению email.
- **Сложность:** S
- **Проверка:** Unit-тесты macOS и Windows; профилирование.

### P1.5 — CR-010: Добавить автоматические тесты критической macOS-логики

- **ID:** CR-010 (MEDIUM, Testing)
- **Действия:** Добавить тестовый harness (например, `Tests/core.sh` или XCTest) для `ClaudeSessionReader`, `ClaudeStatuslineController`, `CursorAPIClient`, `CodexSessionReader`, `CodexUsageStore`; покрыть partial/huge/dedup/truncate/deleted, enable/disable/idempotent/restore/invalid settings, API parsing/401/refresh, stale live limits.
- **Критерии приёмки:** Новые тесты выполняются одной командой в CI на macOS; покрывают перечисленные сценарии; `./Tests/previews.sh --headless` остаётся зелёным.
- **Сложность:** M/L
- **Проверка:** `./Tests/core.sh` (или XCTest) на macOS CI.

### P1.6 — CR-009: Добавить macOS CI на pull request/push и закрепить actions

- **ID:** CR-009 (MEDIUM, DevOps/Testing)
- **Действия:** Добавить workflow `pull_request`/`push` для macOS с `./build.sh`, `Tests/previews.sh --headless`, `Tests/codex.sh`, `Tests/appcast.sh`, `Tests/release.py`; при желании вынести reusable job; закрепить `actions/setup-dotnet`/`upload-artifact` на commit SHA.
- **Критерии приёмки:** PR с изменением в `Sources/` запускает macOS-проверки; падение теста блокирует merge (branch protection); workflow не дублирует релизную публикацию.
- **Сложность:** S
- **Проверка:** Тестовый PR / `act` или запуск workflow.

## P2 — исправить в следующих версиях

### P2.1 — CR-007: Реализовать или удалить недоделанный API слотов taskbar

- **ID:** CR-007 (LOW)
- **Действия:** Решить судьбу `Slots`/`MeterKinds`/`MeterLimit`: либо реализовать UI выбора слотов, рендеринг и валидацию, либо удалить мёртвый код из релизной ветки.
- **Критерии приёмки:** Нет неиспользуемых публичных API; при реализации — тесты на `Slots`, `MeterKinds`, `MeterLimit("spend")` и рендер taskbar.
- **Сложность:** S (удалить) / M (реализовать)
- **Проверка:** Сборка Windows, тесты, grep по использованиям.

### P2.2 — CR-008: Ограничить время жизни live-лимитов Codex на macOS

- **ID:** CR-008 (LOW)
- **Действия:** Проверять `now.timeIntervalSince(liveLimitsAt) < 3600` в `chooseLimits`; после истечения не помечать лимиты как live; добавить тест.
- **Критерии приёмки:** После 1 часа без успешного `app-server` лимиты не отображаются как live и не используются в снапшоте/виджете; тест проходит.
- **Сложность:** S
- **Проверка:** Новый macOS-тест (P1.5).

### P2.3 — CR-011: Ужесточить проверку «нашей» команды строки состояния

- **ID:** CR-011 (LOW)
- **Действия:** Заменить поиск по `lastPathComponent` на точное сравнение с `CommandString`/полным путём скрипта с корректной обработкой кавычек; на Windows убрать избыточный `OrdinalIgnoreCase` для имени; добавить тесты на похожие пользовательские команды.
- **Критерии приёмки:** Команда `my-aiusage-statusline.sh` не считается управляемой; enable сохраняет её в `previous`; disable не удаляет пользовательский `statusLine`.
- **Сложность:** S
- **Проверка:** Тесты statusline (Windows + новые macOS).

## P3 — необязательные улучшения

### P3.1 — H-001: Проверить поддержку legacy `token_count` в macOS Codex reader

- **ID:** H-001 (гипотеза)
- **Действия:** Собрать реальные `~/.codex/sessions/**/*.jsonl` с macOS/Windows, проверить наличие `token_usage_record` vs `token_count`; при необходимости добавить fallback и тесты.
- **Критерии приёмки:** Подтверждено/опровергнуто на реальных логах; при подтверждении — паритет с Windows reader.
- **Сложность:** S/M
- **Проверка:** Сравнение выводов обоих ридеров на наборе логов.

### P3.2 — H-002: Проверить ротацию refresh token Cursor на macOS

- **ID:** H-002 (гипотеза)
- **Действия:** Проверить, возвращает ли `/oauth/token` новый `refresh_token` и требуется ли его сохранять; при подтверждении — предусмотреть безопасное хранение/документирование ограничения.
- **Критерии приёмки:** Задокументировано поведение; сценарий перезапусков после истечения access token проверен.
- **Сложность:** M
- **Проверка:** Интеграционный сценарий с тестовым/реальным аккаунтом (без вывода секретов).

### P3.3 — Усиление supply-chain и доступности

- **ID:** INFO/улучшение
- **Действия:** Рассмотреть подпись Windows-установщиков/апдейтера (Authenticode) или публикацию подписанных хешей; закрепить версии GitHub Actions на commit SHA; добавить автоматический dependency audit (NuGet audit, проверка обновлений Sparkle) в CI; добавить smoke-проверку attach taskbar на интерактивном Windows-раннере, если возможно.
- **Критерии приёмки:** CI выполняет dependency audit; версии actions закреплены; политика подписи Windows задокументирована/реализована.
- **Сложность:** M
- **Проверка:** CI logs, `dotnet list package --vulnerable`, ревью workflow.
