# Comprehensive Code Review & Release Readiness Audit

- **Проект:** AI Usage (`AIUsageMonitor`)
- **Версия:** 1.5.0 (macOS build 16, Windows `Directory.Build.props` 1.5.0, `Package.appxmanifest` 1.5.0.0)
- **Дата:** 2026-12-25
- **Ветка:** `windows-win11-design`
- **Commit:** `7fdbae686647a80c7718952d91decd09bee27be1`
- **Предыдущий стабильный тег:** `v1.5.0` (`d6a7368`)
- **Состояние рабочей директории:** dirty на момент завершения (неотслеживаемые `.github/prompts/`, `.github/scripts/`, `.github/workflows/ai-code-review.yml`; в commit не входят). Исходный код не изменялся.
- **Ограничение:** Windows-сборка и Windows-тесты не запускались на этой машине — .NET SDK отсутствует в окружении (см. `TEST_REPORT.md`). Выводы по Windows основаны на статическом анализе исходного кода, тестов и конфигурации CI.

## 1. Скоуп и методология

Проверены:

- macOS-приложение: `Sources/*.swift`, `Sources/{Cursor,Codex,Claude}/*.swift`, `Widget/*.swift`, `Tests/*.swift`.
- Windows-приложение: `Windows/AIUsage.Core/*.cs`, `Windows/AIUsage.Windows/*.cs/*.xaml`, `Windows/AIUsage.Startup/Program.cs`, `Windows/AIUsage.Tests/*.cs`.
- Сценарии сборки, упаковки, подписи, нотаризации и обновления: `build.sh`, `Scripts/*`, `Tools/*`, `Tests/*.sh`, `Tests/*.py`.
- CI/CD: `.github/workflows/{apple-silicon,release,windows}.yml`.
- Документация и метаданные: `README.md`, `README.ru.md`, `docs/*`, `Windows/README.md`, `Info.plist`, `Package.appxmanifest`, `CHANGELOG.md`.
- Git-история: `d6a7368..7fdbae6` (3 коммита после `v1.5.0`), сравнение с `origin/main`.

Не проверялись: реальные аккаунты Cursor/OpenAI/Claude, интерактивная работа на Windows 11, фактическое поведение дочернего окна на панели задач Windows, сетевой dependency audit.

## 2. Оценки категорий

| Категория | Вес | Оценка (0–10) | Обоснование |
|---|---:|---:|---|
| Architecture | 15% | 7.0 | Чёткое разделение провайдеров (`UsageProvider` в Swift и Windows), общий реестр, отдельные слои Core/UI на Windows. Минусы: неизбежное дублирование логики между платформами, недоделанный API «слотов» taskbar на Windows (CR-007), отсутствие общего контракта данных между платформами. |
| Code Quality | 15% | 6.5 | Код читаемый, с явной обработкой ошибок, аккуратной работой с токенами и блокировками. Есть реальные дефекты: неверная команда PowerShell-моста (CR-001), пропущенные срабатывания уведомлений (CR-004), неограниченный буфер строк (CR-005), избыточное чтение `.claude.json` (CR-006), широкое определение «своей» команды (CR-011), мёртвый код (CR-007). |
| Security | 20% | 7.0 | Нет собственного сервера; токенов на диске минимум (macOS Keychain, Windows DPAPI по выбору); проверка подписи Codex.app, контр-суммы Sparkle и SHA-256 обновлений. Снижение: наследование `CURSOR_USAGE_TOKEN` процессом Codex на macOS (CR-003), неподписанные Windows-установщики/апдейтер (задокументированный остаточный риск), устаревшая политика конфиденциальности для Claude (CR-002). |
| Business Logic | 15% | 6.0 | Основные сценарии работают, Windows-тесты покрывают много логики, macOS-сборка и локальная упаковка проходят. Однако новая ключевая функция Claude Code на Windows не работает при стандартной политике PowerShell (CR-001), есть расхождение в уведомлениях (CR-004) и устаревшие live-лимиты Codex (CR-008). |
| Performance | 10% | 6.5 | Чтение транскриптов инкрементальное, UI Automation вынесена в фоновый поток, интервалы обновления разумны. Минусы: неограниченный `pending` для очень длинных строк на macOS (CR-005), полный парсинг растущего `.claude.json` каждые 30 секунд (CR-006), неограниченное накопление записей истории в памяти. |
| Testing | 10% | 5.5 | Сильные Windows-тесты (парсинг, Claude reader/statusline, миграция, обновления, манифест), macOS имеет проверки переводов, виджета, уведомлений, installer cleanup и локальную упаковку. Критическая macOS-логика Claude/Cursor/Codex не покрыта (CR-010); macOS CI запускается только на тегах (CR-009). |
| DevOps & Infrastructure | 10% | 7.0 | Хорошо проработанные release-скрипты: проверка версии, подпись/нотаризация macOS, контроль ключа Sparkle, SHA-256, атомарная сборка релиза, Store-пакет. Снижение: нет PR-проверок macOS (CR-009), версия/CHANGELOG не обновлены после `v1.5.0` (CR-012), ветка отстаёт от `origin/main`, dirty-дерево. |
| Documentation | 5% | 5.5 | README, macOS/Windows-руководства и privacy-политика подробные, но не обновлены под Claude Code 1.5.0: privacy-политика вообще не упоминает Claude (CR-002), README/Windows README описывают только Cursor/Codex, Store-манифест содержит устаревшее описание. |

**Итоговая взвешенная оценка:**

```
7.0*0.15 + 6.5*0.15 + 7.0*0.20 + 6.0*0.15 + 6.5*0.10
+ 5.5*0.10 + 7.0*0.10 + 5.5*0.05 = 6.50 (из 10) => 65.0 / 100
```

**Интерпретация:** 60–69 — **Needs Improvement**.

## 3. Подтверждённые проблемы

### CR-001 — Windows Claude status line bridge не запускается при стандартной политике PowerShell `Restricted`

- **Severity:** HIGH
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** Business Logic (ядро функциональности Claude Code на Windows)
- **Файлы и строки:**
  - `Windows/AIUsage.Core/ClaudeStatusline.cs:30`
  - `Windows/AIUsage.Core/ClaudeStatusline.cs:156-204` (генерация PowerShell-скрипта)
  - `Windows/AIUsage.Tests/Program.cs:596-603, 757-760` (тест маскирует проблему)
- **Фрагмент кода:**

```csharp
public string CommandString => "powershell -NoProfile -File \"" + ScriptPath.Replace('\\', '/') + "\"";
```

```csharp
// Тест вызывает скрипт не через сохранённую CommandString, а с Bypass:
var info = new ProcessStartInfo("powershell.exe",
    "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\"")
```

- **Описание:** Команда, записываемая в `~/.claude/settings.json` как `statusLine.command`, запускает PowerShell без `-ExecutionPolicy Bypass`. На клиентских Windows (включая Windows 11) политика выполнения по умолчанию — `Restricted`: запуск `.ps1` скриптов запрещён. В результате Claude Code не сможет выполнить `aiusage-statusline.ps1`: кэш `aiusage-statusline.json` не обновится, лимиты Claude в приложении не появятся, а прежняя команда строки состояния пользователя, которую мост должен вызывать цепочкой, не выполнится. Тест `RunBridge` всегда добавляет `-ExecutionPolicy Bypass`, поэтому дефект не обнаруживается.
- **Условия воспроизведения:**
  1. Windows 11 с политикой выполнения по умолчанию (`Get-ExecutionPolicy` -> `Restricted`).
  2. Открыть Claude Code в AI Usage и нажать «Включить» мост строки состояния.
  3. Отправить запрос в Claude Code.
  4. Проверить `~/.claude/aiusage-statusline.json` — файл не создаётся/не обновляется; в строке состояния Claude пропадает вывод прежней команды.
- **Возможные последствия:** Новая заявленная в 1.5.0 функция лимитов Claude на Windows не работает «из коробки» у большинства пользователей; существующая строка состояния пользователя ломается до отключения моста. Это блокирующий дефект основной функциональности.
- **Рекомендуемое исправление:** Добавить `-ExecutionPolicy Bypass` (например, `powershell -NoProfile -ExecutionPolicy Bypass -File "..."`). Альтернативно запускать скрипт через `powershell -NoProfile -Command "& { ... }"` или подписанный/встроенный сценарий; для group policy `AllSigned` предусмотреть понятную ошибку. Обновить тест: он должен проверять и исполнять фактическую `CommandString`, а не свою версию с Bypass; отдельно проверить сценарий при `Restricted` (например, через запуск с `-ExecutionPolicy Restricted` для проверки отказа и с исправленной командой для успеха).
- **Пример исправления:**

```csharp
public string CommandString =>
    "powershell -NoProfile -ExecutionPolicy Bypass -File \"" +
    ScriptPath.Replace('\\', '/') + "\"";
```

- **Рекомендуемый тест:** Запуск сгенерированного скрипта с аргументами из `CommandString` (разбор строки на executable/arguments), проверка записи cache и цепочки предыдущей команды; отдельный тест, что `CommandString` содержит `-ExecutionPolicy Bypass` и что скрипт исполняется в окружении с `Restricted`.
- **Сложность исправления:** S

---

### CR-002 — Документация и политика конфиденциальности не раскрывают работу с Claude Code

- **Severity:** MEDIUM
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** Documentation
- **Файлы и строки:**
  - `docs/privacy.md:24-53, 76-99` — разделы «Information the app accesses and processes», «Data retention and deletion» не содержат Claude Code (0 упоминаний `Claude` во всём файле)
  - `README.md:21, 43, 49, 58, 65` — описание и инструкции только про Cursor/Codex
  - `README.ru.md:21, 43, 49, 58, 65`
  - `docs/macOS.md:20-27` — таблица провайдеров только Cursor/Codex
  - `Windows/README.md:25-37, 53-60` — нет Claude Code, инструкция taskbar всё ещё «Оба / Cursor / Codex»
  - `Windows/AIUsage.Windows/Package.appxmanifest:18, 32-34` — `Properties/Description` упоминает Claude, а `uap:VisualElements/Description` всё ещё «Track Cursor and Codex usage...»
- **Фрагмент кода/текста:**

```markdown
### Codex
- **Local session metadata.** ... `~/.codex/sessions` ...
### App data stored on your device
- **Settings.** ...
```

- **Описание:** В 1.5.0 добавлен провайдер Claude Code, который читает `~/.claude/projects/**/*.jsonl`, `~/.claude.json` (email), `~/.claude/settings.json` и `aiusage-statusline.json`; по кнопке пользователя изменяет `statusLine` в `~/.claude/settings.json`, создаёт `aiusage-statusline.sh`/`.ps1`, сохраняет прежнюю команду в `aiusage-statusline-previous` и кэширует полный JSON строки состояния (может содержать рабочую директорию/идентификаторы сессии) в `aiusage-statusline.json`. Политика конфиденциальности перечисляет только Cursor и Codex и утверждает, что собираемые/обрабатываемые данные ограничены этим списком; README и руководства не описывают настройку Claude и новый мост. Store-манифест содержит противоречивое описание.
- **Условия воспроизведения:** Открыть `docs/privacy.md` и найти Claude — совпадений нет; открыть README/Windows README — Claude отсутствует; открыть манифест — два разных описания.
- **Возможные последствия:** Некорректное информирование пользователей о доступе к локальным данным и модификации конфигурации стороннего приложения; риск замечаний при сертификации Microsoft Store; пользователи не знают, как включить/отключить мост Claude и где хранится кэш.
- **Рекомендуемое исправление:** Добавить раздел «Claude Code» в `docs/privacy.md` (macOS/Windows): какие файлы читаются, какие настройки изменяются, что пишется в кэш/резервную копию, как удалить данные; обновить README/README.ru, `docs/macOS.md`, `Windows/README.md` (включая раздел taskbar и настройки Claude), синхронизировать оба описания в `Package.appxmanifest`.
- **Пример исправления:**

```markdown
### Claude Code
- **Local transcripts.** AI Usage reads `~/.claude/projects/**/*.jsonl` (or `CLAUDE_CONFIG_DIR`) only for token counts, model names, timestamps and session identifiers.
- **Account email.** Reads `oauthAccount.emailAddress` from `~/.claude.json`; not stored.
- **Status line bridge (optional, user-enabled).** Updates `statusLine` in `~/.claude/settings.json`, writes `aiusage-statusline.sh`/`.ps1` and `aiusage-statusline-previous`, and stores the captured status JSON locally in `aiusage-statusline.json` (user-only permissions on macOS).
```

- **Рекомендуемый тест:** Проверка наличия раздела Claude и упоминания `settings.json`/`aiusage-statusline.json` в `docs/privacy.md`; линт-проверка соответствия описаний в манифесте; ручная проверка Store-листинга по чек-листу `docs/RELEASING.md`.
- **Сложность исправления:** S

---

### CR-003 — macOS-помощник Codex наследует `CURSOR_USAGE_TOKEN`

- **Severity:** MEDIUM
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** Security
- **Файлы и строки:**
  - `Sources/Codex/CodexAppServerClient.swift:143-156`
  - Для сравнения: `Windows/AIUsage.Core/CodexClient.cs:59` (там переменная удаляется)
- **Фрагмент кода:**

```swift
let proc = Process()
proc.executableURL = binary
proc.arguments = ["app-server", "--listen", "stdio://"]
...
proc.standardInput = inPipe
proc.standardOutput = outPipe
proc.standardError = FileHandle.nullDevice
```

- **Описание:** `Process` на macOS наследует окружение родительского процесса. Если пользователь задал документированную переменную `CURSOR_USAGE_TOKEN` (используется в `CursorTokenProvider`), она попадает в окружение локального процесса Codex (`codex app-server`), хотя не нужна ему для работы. В Windows-версии разработчик явно делает `info.Environment.Remove("CURSOR_USAGE_TOKEN")`; на macOS аналогичной защиты нет.
- **Условия воспроизведения:** Запустить macOS-приложение с `CURSOR_USAGE_TOKEN=<токен>` в окружении и открыть вкладку Codex/выполнить обновление; дочерний codex-процесс получает переменную в своём окружении.
- **Возможные последствия:** Избыточное раскрытие bearer-токена Cursor стороннему дочернему процессу (Codex/CLI, локальным плагинам/обёрткам); при компрометации/логировании окружения дочерним процессом токен может утечь. Секрет остаётся локальным, поэтому severity ограничена MEDIUM.
- **Рекомендуемое исправление:** Формировать окружение для `proc` копией `ProcessInfo.processInfo.environment`, удаляя `CURSOR_USAGE_TOKEN` (и другие переменные-секреты, если появятся). Добавить тест с подставным helper-скриптом, который выводит наличие чувствительных переменных.
- **Пример исправления:**

```swift
var childEnvironment = ProcessInfo.processInfo.environment
childEnvironment.removeValue(forKey: "CURSOR_USAGE_TOKEN")
proc.environment = childEnvironment
```

- **Рекомендуемый тест:** В `Tests/CodexTests` запустить фиктивный сервер, который в `initialize` возвращает список/наличие `CURSOR_USAGE_TOKEN`; выставить переменную в тестовом процессе и убедиться, что дочерний процесс её не видит.
- **Сложность исправления:** S

---

### CR-004 — Windows-уведомления пропускают пересечения порогов в первом сэмпле нового окна/при запуске

- **Severity:** MEDIUM
- **Confidence:** MEDIUM
- **Статус:** подтверждено (поведение кода); намеренность спорна из-за теста
- **Категория:** Business Logic
- **Файлы и строки:**
  - `Windows/AIUsage.Core/Usage.cs:47-58`
  - `Windows/AIUsage.Windows/MainWindow.xaml.cs:582-589`
  - `Windows/AIUsage.Tests/Program.cs:34` (тест явно ожидает `false` при смене reset даже для 100%)
- **Фрагмент кода:**

```csharp
public bool Crossed(Limit? value)
{
    if (value is null) return false;
    var previous = last;
    last = value;
    return previous is not null && previous.Reset == value.Reset &&
           ((previous.Used < 80 && value.Used >= 80) ||
            (previous.Used < 90 && value.Used >= 90) ||
            (previous.Used < 100 && value.Used >= 100));
}
```

- **Описание:** `Threshold.Crossed` возвращает `false`, если предыдущего значения нет (`previous is null`), либо если изменился `Reset`. При этом `last` всё равно обновляется на текущее значение. Следствия:
  1. При первом запуске приложения с уже израсходованным лимитом (например, 85%) уведомление не появится никогда, пока значение не перейдёт следующий порог.
  2. После сброса окна, если первый полученный сэмпл уже >= 80/90/100%, уведомление не срабатывает, а значение запоминается; при последующих 95/99% пересечения относительно 95% не будет.
  3. В отличие от macOS (`AlertHistory.next` возвращает наивысший пересечённый порог при пустой истории/новом окне), поведение платформ расходится.
- **Условия воспроизведения:** Включить уведомления; выставить лимит с `used=95%` и новым/изменённым `Reset`; выполнить обновление. Уведомление не появляется. Либо запустить Windows-приложение при 85% расхода.
- **Возможные последствия:** Пользователь не получает предупреждения 80%/90% в новом периоде или после запуска приложения; пропуск уведомления о достижении 100% в первом сэмпле.
- **Рекомендуемое исправление:** Явно сбрасывать baseline на 0 при первом наблюдении и при смене `Reset` (или считать пересечение от 0 до `value.Used` в новом окне), выбирая максимальный пересечённый порог; синхронизировать с macOS. Обновить/добавить тесты на первый сэмпл >=80/>=90/>=100 и на смену окна.
- **Пример исправления:**

```csharp
public bool Crossed(Limit? value)
{
    if (value is null) return false;
    var previous = last;
    last = value;
    double baseline = previous is not null && previous.Reset == value.Reset ? previous.Used : 0;
    return (baseline < 80 && value.Used >= 80) ||
           (baseline < 90 && value.Used >= 90) ||
           (baseline < 100 && value.Used >= 100);
}
```

- **Рекомендуемый тест:** `new Threshold().Crossed(new Limit(95, reset)) == true`; после `Crossed(95)` новый `Reset` с 100 -> `true`; отсутствие повторного срабатывания на том же пороге.
- **Сложность исправления:** S
- **Примечание:** существующий тест `"Threshold crossings per window"` кодирует текущее поведение (`!Crossed(new(100, now.AddDays(1)))`); при исправлении его нужно осознанно обновить.

---

### CR-005 — Неограниченный буфер незавершённой строки в macOS-ридерах Claude/Codex

- **Severity:** MEDIUM
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** Performance / Stability
- **Файлы и строки:**
  - `Sources/Claude/ClaudeSessionReader.swift:123-143`
  - `Sources/Codex/CodexSessionReader.swift:103-117`
  - Сравнение с защитой в Windows: `Windows/AIUsage.Core/ClaudeSessions.cs:263, 391-395`, `Windows/AIUsage.Core/Sessions.cs:90`
- **Фрагмент кода:**

```swift
private func process(chunk: Data, path: String, into state: inout FileState) {
    var buffer = state.pending
    buffer.append(chunk)
    ...
    state.pending = lineStart < buffer.endIndex ? Data(buffer[lineStart...]) : Data()
}
```

- **Описание:** macOS-ридеры не ограничивают размер накапливаемой строки (`pending`) и при каждом чтении копируют весь `pending` + новый чанк. Если в JSONL-транскрипте встретится строка без `\n` большого размера (например, огромный tool-output в одном сообщении Claude/Codex), `pending` растёт без ограничения; копирование `Data` на каждом обновлении даёт квадратичную нагрузку и риск нехватки памяти/краша. Windows-версии явно ограничивают строку 1 MiB и отбрасывают её.
- **Условия воспроизведения:** Наличие в `~/.claude/projects/**/*.jsonl` (или `~/.codex/sessions/**/*.jsonl`) строки размером десятки/сотни МБ без перевода строки (или очень длинной, часто дописываемой). Обновление раз в 30 секунд читает и копирует буфер.
- **Возможные последствия:** Рост потребления памяти, зависание/замедление обновлений, падение приложения при обработке больших локальных файлов.
- **Рекомендуемое исправление:** Ввести лимит накопления строки (как `MaxLineBytes = 1 MiB` в Windows): при превышении сбрасывать `pending`, устанавливать флаг `discardLine` до следующего `\n`; избегать копирования всего буфера (использовать накопитель/`Data` с удалением обработанной части). Добавить тесты на строку > лимита и на возобновление после неё.
- **Пример исправления:**

```swift
if state.pending.count + chunk.count > Self.maxLineBytes {
    state.pending.removeAll(keepingCapacity: true)
    state.discardLine = true
}
if !state.discardLine {
    // разобрать полные строки; остаток сохранить
}
```

- **Рекомендуемый тест:** Строка > 2 MiB с переводом строки, затем обычная строка: первая игнорируется без неограниченного роста памяти, вторая учитывается; тест для Claude и Codex reader.
- **Сложность исправления:** M

---

### CR-006 — Повторное полное чтение и парсинг `~/.claude.json` на каждом обновлении

- **Severity:** MEDIUM
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** Performance
- **Файлы и строки:**
  - `Sources/Claude/ClaudeSessionReader.swift:118-120, 223-237`
  - `Windows/AIUsage.Core/ClaudeSessions.cs:334-336, 472-495`
- **Фрагмент кода:**

```swift
for url in candidates {
    guard let data = try? Data(contentsOf: url),
          let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let account = raw["oauthAccount"] as? [String: Any],
          let email = account["emailAddress"] as? String,
          !email.isEmpty else { continue }
    return email
}
```

```csharp
using var document = JsonDocument.Parse(File.ReadAllBytes(path));
var account = document.RootElement.Get("oauthAccount");
```

- **Описание:** `readEmail` вызывается при каждом `ClaudeSessionReader.read()` / `ClaudeSessions.Read()`, то есть при каждом цикле обновления (по умолчанию 30 секунд). Файл `~/.claude.json` у Claude Code может быть большим (хранит историю/состояние проектов); он читается целиком и парсится как JSON только ради поля `oauthAccount.emailAddress`. На Windows то же самое. Дополнительно на macOS все записи транскриптов хранятся в памяти без ограничения (`FileState.records`), а `buildSnapshot` несколько раз проходит по всем записям.
- **Условия воспроизведения:** Любой пользователь Claude Code с большим `~/.claude.json`; приложение работает в фоне и обновляется каждые 30 секунд; каждый цикл заново читает и парсит файл.
- **Возможные последствия:** Лишние дисковые операции и CPU каждые 30 секунд, замедление обновления, конкуренция за файл с Claude Code; при росте файла — заметный нагрев/энергопотребление.
- **Рекомендуемое исправление:** Кэшировать email с проверкой `mtime`/`size` (или читать один раз за запуск и обновлять только при изменении файла), не парсить весь файл без необходимости; на macOS/Windows можно также использовать потоковый/частичный разбор или кэш метаданных. Рассмотреть ограничение/агрегацию записей истории.
- **Пример исправления:**

```swift
private var cachedEmail: (mtime: Date, size: UInt64, value: String)?
// читать JSON только если изменились mtime/size; иначе вернуть cached value
```

- **Рекомендуемый тест:** Замерить/проверить, что повторный `Read()` без изменения `~/.claude.json` не вызывает повторный `JSONSerialization`; при изменении файла email обновляется (через инъекцию/мок файловой системы или счётчик).
- **Сложность исправления:** S

---

### CR-007 — Недоделанный API «слотов» taskbar на Windows: мёртвый код в HEAD

- **Severity:** LOW
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** Code Quality / Architecture
- **Файлы и строки:**
  - `Windows/AIUsage.Windows/Preferences.cs:17-18` (`Slots`)
  - `Windows/AIUsage.Windows/Provider.cs:69-73` (`MeterKinds`, `MeterLimit`)
  - `Windows/AIUsage.Windows/CursorProvider.cs:124-125`
  - `Windows/AIUsage.Windows/ClaudeProvider.cs:206-211`
  - `Windows/AIUsage.Windows/MainWindow.xaml.cs` — ни одного использования `Slots`, `MeterKinds`, `MeterLimit` (проверено grep по `Windows/AIUsage.Windows/*.cs` и `Windows/AIUsage.Tests/Program.cs`)
- **Фрагмент кода:**

```csharp
// Preferences.cs
// Taskbar slots as "provider/kind". Null until the user picks them.
public string[]? Slots { get; init; }
```

```csharp
// Provider.cs — нигде не вызывается
public virtual IEnumerable<(string Kind, string Name)> MeterKinds(bool russian) => ...
public virtual Limit? MeterLimit(string kind, DateTimeOffset now) => ...
```

- **Описание:** Коммит `7fdbae6` добавляет в настройки `Slots`, а в провайдеры — `MeterKinds`/`MeterLimit` (для Claude — `5h`, `week`, `spend`), но `MainWindow` по-прежнему строит taskbar по одному `TaskbarEntry` на провайдера, UI выбора слотов нет, `Slots` не читается и не валидируется, тестов на новый API нет. Комментарий «Null until the user picks them» не соответствует фактическому поведению: пользователь не может выбрать слоты.
- **Условия воспроизведения:** Статический анализ/поиск по репозиторию; функция недоступна пользователю.
- **Возможные последствия:** Мёртвый код и неопределённость контракта; `Slots` сохраняется в `settings.json`, но игнорируется; риск, что будущая интеграция сломает совместимость или добавит непроверенную функциональность в релиз; загрязнение HEAD перед релизом.
- **Рекомендуемое исправление:** Либо реализовать функцию полностью (UI выбора слотов, рендеринг taskbar по `provider/kind`, валидация `Slots`, миграция/null-default, тесты), либо удалить неиспользуемые `Slots`/`MeterKinds`/`MeterLimit` из релизной ветки до появления реализации.
- **Пример исправления:** удалить `Slots` из `Options` и переопределения `MeterKinds`/`MeterLimit` в `Provider.cs`/`CursorProvider.cs`/`ClaudeProvider.cs` (если не планируется в этом релизе).
- **Рекомендуемый тест:** Если оставляем — тест сериализации `Options.Slots`, валидации, порядка/рендера слотов и `MeterLimit("spend")`; если удаляем — сборка без предупреждений и отсутствие упоминаний.
- **Сложность исправления:** S (удалить) / M (реализовать)

---

### CR-008 — macOS Codex хранит устаревшие live-лимиты без срока давности

- **Severity:** LOW
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** Business Logic / Consistency
- **Файлы и строки:**
  - `Sources/Codex/CodexUsageStore.swift:88-93, 130-150, 208`
  - `Sources/Codex/CodexModels.swift:151-158`
- **Фрагмент кода:**

```swift
private func chooseLimits(local: CodexLocalData, now: Date) -> (limits: CodexRateLimits?, live: Bool) {
    if let live = liveLimits, let liveAt = liveLimitsAt {
        if let localAt = local.latestRateLimitsAt, ...
        return (live, true)
    }
    return (local.latestRateLimits, false)
}
```

- **Описание:** Для `liveUsage` есть срок свежести 6 часов (`usageIsFresh`), а для `liveLimits` проверки возраста нет: после одного успешного `app-server`-запроса значения `liveLimits/liveLimitsAt` остаются навсегда, пока не будет успешного нового запроса или пока не истечёт `resetsAt`. При последующих ошибках `fetchLive()` `snapshot` продолжает собираться с этими лимитами и `limitsAreLive: true`; `UsageProvider` показывает предупреждение в поповере, но меню-бар/виджет/алерты могут использовать устаревшие проценты (виджет скрывает по `observed=liveLimitsAt` через час, меню-бар — нет). Windows-версия ограничивает свежесть `Visible(now)` одним часом.
- **Условия воспроизведения:** Успешно получить live-лимиты Codex (например, недельный лимит с `resetsAt` через 5 дней), затем отключить сеть/Codex на несколько часов; приложение продолжает показывать старые проценты как live в меню-баре/поповере.
- **Возможные последствия:** Введение пользователя в заблуждение устаревшими процентами лимита; несогласованность платформ.
- **Рекомендуемое исправление:** Проверять возраст `liveLimitsAt` (например, `< 1 час`, как `Usage.Visible` в Windows); после истечения сбрасывать/игнорировать live-лимиты, помечать `limitsAreLive = false` или использовать локальные; добавить тест.
- **Пример исправления:**

```swift
if let live = liveLimits, let liveAt = liveLimitsAt,
   now.timeIntervalSince(liveAt) < 3600 { ... }
```

- **Рекомендуемый тест:** В `Tests` (или новом тесте `CodexUsageStore`) после установки live-лимитов с `liveLimitsAt = now - 2h` `chooseLimits` не возвращает их как live; UI/снимок не содержит устаревших процентов.
- **Сложность исправления:** S

---

### CR-009 — macOS CI не запускается на pull request/push (только на теги)

- **Severity:** MEDIUM
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** DevOps & Infrastructure / Testing
- **Файлы и строки:**
  - `.github/workflows/apple-silicon.yml:3-5` (`on: push: tags: ['v*']`)
  - `.github/workflows/release.yml:3-5` (`on: push: tags: ['v*']`)
  - `.github/workflows/windows.yml:3-12` — PR-триггер только для `Windows/**`, workflow, лицензий
- **Фрагмент кода:**

```yaml
on:
  push:
    tags: ['v*']
```

- **Описание:** Изменения в `Sources/`, `Widget/`, `Resources/`, `Tests/` не проверяются автоматически при pull request или push в ветку: macOS-workflow запускается только при пуше тега `v*`, а Windows PR-workflow срабатывает только на путях `Windows/**`. В результате регрессии macOS-кода (как, например, исправления Claude в `origin/main`, отсутствующие в этой ветке) можно слить без прогона сборки/тестов; проверка происходит только после публикации тега, когда релиз уже инициирован.
- **Условия воспроизведения:** Создать PR с изменением только в `Sources/` — ни один workflow не запустится.
- **Возможные последствия:** Позднее обнаружение регрессий, необходимость откатывать/перевыпускать релиз, нестабильность релизного процесса.
- **Рекомендуемое исправление:** Добавить workflow `pull_request`/`push` для macOS (сборка `./build.sh`, `Tests/previews.sh --headless`, `Tests/codex.sh`, `Tests/appcast.sh`, `Tests/release.py`), при необходимости вынести общий macOS-test-job в reusable workflow; расширить пути Windows PR при необходимости (общие ресурсы/лицензии уже учтены). Также закрепить `actions/setup-dotnet`/`upload-artifact` на commit SHA для снижения supply-chain риска.
- **Пример исправления:**

```yaml
on:
  pull_request:
  push:
    branches: [main]
  push:
    tags: ['v*']
```

- **Рекомендуемый тест:** PR с изменением в `Sources/AppSettings.swift` должен запускать macOS-job и блокировать merge при падении.
- **Сложность исправления:** S

---

### CR-010 — Критическая macOS-логика не покрыта автоматическими тестами

- **Severity:** MEDIUM
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** Testing
- **Файлы и строки:**
  - `Tests/previews.sh:9-11` — компилируется ограниченный набор файлов и только `Tests/WidgetTests.swift`, `AlertTests.swift`, `InstallerCleanupTests.swift`, `Tests/Previews.swift`
  - `Tests/Previews.swift:235-285` — проверки форматов/переводов/окон, но не бизнес-логики провайдеров
  - `Sources/Claude/ClaudeSessionReader.swift`, `Sources/Claude/ClaudeStatusline.swift`, `Sources/Cursor/CursorAPIClient.swift`, `Sources/Cursor/CursorTokenProvider.swift`, `Sources/Codex/CodexSessionReader.swift`, `Sources/Codex/CodexUsageStore.swift`, `Sources/WidgetPublisher.swift` — нет тестов
  - Для сравнения: `Windows/AIUsage.Tests/Program.cs` содержит обширные тесты Claude/Codex/Cursor/Core; macOS-аналогов нет
- **Фрагмент кода:**

```bash
swiftc -D PREVIEWS ... \
    Sources/*/*Models.swift Sources/Claude/ClaudeStatusline.swift Sources/*/*UsagePanel.swift \
    Tests/WidgetTests.swift Tests/AlertTests.swift Tests/InstallerCleanupTests.swift Tests/Previews.swift -o build/previews
```

- **Описание:** На macOS единственные автотесты — проверка переводов, виджет-снимка, истории алертов, installer cleanup и форматирования/превью. Нет тестов на:
  - парсинг/дедупликацию Claude/Codex JSONL-транскриптов, частичные строки, ротацию/усечение файлов, лимит размера строки;
  - enable/disable/chaining моста строки состояния Claude и сохранение/восстановление `settings.json` (на Windows такие тесты есть, на macOS — нет);
  - парсинг ответов Cursor API, обработку 401/refresh, кэширование токена;
  - выбор live/local лимитов Codex и срок их свежести;
  - Watch/WidgetPublisher concurrency.
  При этом Windows-тесты не собираются и не запускаются на macOS-хосте (проект `net10.0` без WPF для Core, но SDK отсутствует в данном окружении).
- **Условия воспроизведения:** Изменить логику `ClaudeSessionReader`/`ClaudeStatuslineController`/`CursorAPIClient` — `Tests/previews.sh` не заметит регрессию.
- **Возможные последствия:** Высокий риск регрессий в критической функциональности (особенно в новом Claude-провайдере и мосте), который не ловится до релиза; расхождение качества покрытия между платформами.
- **Рекомендуемое исправление:** Добавить macOS-тесты (в существующем лёгком harness или XCTest) по аналогии с Windows: `ClaudeSessionReader` (partial/huge/dedup/truncate/deleted), `ClaudeStatuslineController` (enable/idempotent/disable/restore/invalid JSON/permissions/script execution), `CursorAPIClient` (JSON-парсинг, unauthorized/refresh), `CodexSessionReader`/`CodexUsageStore` (live/local/expiry), `WidgetPublisher` (debounce/reload). Обновить `Tests/previews.sh` или добавить отдельный `Tests/core.sh`; запускать в CI (см. CR-009).
- **Пример исправления:**

```bash
# Tests/core.sh
swiftc -target "$(uname -m)-apple-macos14.0" \
  Sources/Localization.swift Sources/Shared.swift Sources/Claude/Claude{Models,SessionReader,Statusline}.swift \
  Sources/Codex/Codex{Models,SessionReader}.swift Tests/CoreTests.swift -o "$work/check"
"$work/check"
```

- **Рекомендуемый тест:** Набор кейсов, аналогичный `Windows/AIUsage.Tests/Program.cs` (Claude records 4/5/higher-output/partial/deleted/rewritten; settings invalid/unsupported/null/previous restore; statusline chaining; Cursor JWT/sand/period).
- **Сложность исправления:** M/L

---

### CR-011 — Слишком широкое определение «нашей» команды строки состояния

- **Severity:** LOW
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** Business Logic / Edge case
- **Файлы и строки:**
  - `Windows/AIUsage.Core/ClaudeStatusline.cs:408-411`
  - `Sources/Claude/ClaudeStatusline.swift:307-311`
- **Фрагмент кода:**

```csharp
private bool IsOurCommand(string command) =>
    string.Equals(command, CommandString, StringComparison.Ordinal) ||
    command.Contains(ScriptPath, StringComparison.OrdinalIgnoreCase) ||
    command.Contains(Path.GetFileName(ScriptPath), StringComparison.OrdinalIgnoreCase);
```

```swift
private func isOurCommand(_ command: String) -> Bool {
    command == commandString
        || command.contains(scriptURL.path)
        || command.contains(scriptURL.lastPathComponent)
}
```

- **Описание:** Команда считается управляемой AI Usage, если содержит имя файла `aiusage-statusline.sh`/`.ps1` (или путь к скрипту текущего конфига) в любом месте строки. Если пользовательская команда, например, запускает другой скрипт с таким же именем из другого каталога или обёртку `... && /path/to/aiusage-statusline.sh`, AI Usage сочтёт её своей: при `enable` не сохранит её как предыдущую (перезапишет), а при `disable` удалит `statusLine`/подставит чужой `previous` и удалит служебные файлы. На Windows сравнение ещё и `OrdinalIgnoreCase`, что увеличивает ложные совпадения.
- **Условия воспроизведения:** В `~/.claude/settings.json` указать `statusLine.command`, содержащую подстроку `aiusage-statusline.sh`/`.ps1`, но не являющуюся командой AI Usage (например, `/usr/local/bin/my-aiusage-statusline.sh` — содержит `aiusage-statusline.sh`). Нажать «Включить»/«Отключить».
- **Возможные последствия:** Потеря пользовательской команды строки состояния (не сохраняется в `previous`), некорректное восстановление, неожиданное удаление `statusLine`.
- **Рекомендуемое исправление:** Сравнивать точную команду (`CommandString`) либо путь скрипта с проверкой границ/кавычек и разрешением пути; для распознавания установленной версии можно добавить маркер в `statusLine` (например, отдельное поле или префикс) и/или проверять содержимое скрипта. Не использовать `lastPathComponent` как самостоятельный признак.
- **Пример исправления:**

```csharp
private bool IsOurCommand(string command) =>
    string.Equals(command.Trim(), CommandString, StringComparison.Ordinal) ||
    command.Replace('\\', '/').Contains("\"" + ScriptPath.Replace('\\', '/') + "\"", StringComparison.OrdinalIgnoreCase);
```

- **Рекомендуемый тест:** Команда `echo /tmp/aiusage-statusline.sh` и `custom-aiusage-statusline.sh` не считается нашей; enable сохраняет её в `previous`; disable не удаляет пользовательский `statusLine`.
- **Сложность исправления:** S

---

### CR-012 — Релизная гигиена: изменения после `v1.5.0` без версии/CHANGELOG, ветка отстаёт от `origin/main`, dirty tree

- **Severity:** MEDIUM
- **Confidence:** HIGH
- **Статус:** подтверждено
- **Категория:** DevOps & Infrastructure / Release Readiness
- **Файлы и строки:**
  - `Info.plist:21-24` — `CFBundleShortVersionString=1.5.0`, `CFBundleVersion=16`
  - `Windows/Directory.Build.props:6` — `<Version>1.5.0</Version>`
  - `Windows/AIUsage.Windows/Package.appxmanifest:12` — `Version="1.5.0.0"`
  - `CHANGELOG.md:3` — единственный актуальный раздел `## 1.5.0`
  - Git: `v1.5.0` указывает на `d6a7368`; HEAD `7fdbae6` содержит 3 коммита после тега; `origin/main` (`96e4e51`) содержит отсутствующие в HEAD исправления Claude (`3cbb966`, `603a3c4`, PR #6).
- **Фрагмент кода/состояния:**

```text
HEAD -> windows-win11-design 7fdbae6
tag v1.5.0 -> d6a7368
commits after v1.5.0:
  7fdbae6 Enhance Claude and Cursor providers ...
  aa93c52 Refactor theme application ...
  b3c181e Windows: taskbar widget as child window

git status --porcelain=v1:
?? .github/prompts/
?? .github/scripts/
?? .github/workflows/ai-code-review.yml
```

- **Описание:** Ветка содержит пользовательские изменения Windows UI/taskbar после уже выпущенного тега `v1.5.0`, но версия во всех манифестах и CHANGELOG не изменена. `Scripts/check-version.sh v1.5.0` пройдёт на HEAD, однако тег `v1.5.0` уже существует и указывает на другой commit; выпустить HEAD как `v1.5.0` нельзя без перезаписи тега/нарушения release-процесса. Ветка также не содержит исправлений Claude из `origin/main` (отстаёт), а рабочая директория на момент завершения ревью содержит неотслеживаемые файлы, не входящие в commit (в том числе пустой workflow `.github/workflows/ai-code-review.yml`, который при коммите может быть некорректным workflow без триггеров).
- **Условия воспроизведения:** `git tag --points-at v1.5.0` -> `d6a7368`; `git log --oneline v1.5.0..HEAD` -> 3 коммита; `git merge-base --is-ancestor origin/main HEAD` -> exit 1; `git status --porcelain` -> `??` файлы.
- **Возможные последствия:** Изменения HEAD не попадут в релиз; либо релиз соберётся из неожиданного commit; отсутствие исправлений `main` может привести к регрессии/повторному дефекту; неотслеживаемые файлы могут случайно попасть в коммит/сломать CI.
- **Рекомендуемое исправление:** Перед релизом: синхронизировать ветку с `origin/main` (rebase/merge), определить целевую версию (например, 1.5.1/1.6.0), обновить `Info.plist` (version+build), `Windows/Directory.Build.props`, `Package.appxmanifest`, `CHANGELOG.md`, затем выполнить полный release-цикл; разобраться с неотслеживаемыми файлами (удалить/перенести/оформить отдельным PR); не тегировать HEAD как `v1.5.0`.
- **Пример исправления:** `git rebase origin/main`, обновить версию 1.5.1, добавить `## 1.5.1` в CHANGELOG, проверить `Scripts/check-version.sh v1.5.1`, затем тег.
- **Рекомендуемый тест:** `Scripts/check-version.sh "$TARGET_TAG"`, `git tag --list "$TARGET_TAG"` пусто, `git merge-base --is-ancestor origin/main HEAD`, чистый `git status`.
- **Сложность исправления:** S

## 4. Гипотезы, требующие дополнительной проверки

### H-001 — macOS Codex reader может не учитывать legacy-события `token_count`

- **Severity:** LOW
- **Confidence:** LOW/MEDIUM
- **Статус:** гипотеза
- **Файлы:** `Sources/Codex/CodexSessionReader.swift:119-165`; сравнение `Windows/AIUsage.Core/Sessions.cs:104-130`
- **Описание:** Windows-ридер Codex поддерживает как `token_usage_record`, так и legacy `event_msg` с `payload.type == "token_count"` (`last_token_usage`), с приоритетом `token_usage_record` и дедупликацией. macOS-ридер обрабатывает только `type == "token_usage_record"` (и `event_msg` только для `rate_limits`), поэтому если в локальных сессиях конкретной версии Codex остались/используются только `token_count`, история токенов на macOS будет пустой при наличии лимитов. Требуется проверить реальные логи актуальной версии Codex Desktop/CLI на macOS; если формат всегда содержит `token_usage_record`, проблема не воспроизводится.
- **Рекомендуемая проверка:** Собрать примеры `~/.codex/sessions/**/*.jsonl` разных версий Codex, прогнать через оба ридера/сравнить с Windows; при подтверждении добавить fallback и тесты.

### H-002 — macOS получит устаревший/недействующий refresh token Cursor после перезапуска

- **Severity:** LOW
- **Confidence:** LOW
- **Статус:** гипотеза
- **Файлы:** `Sources/Cursor/CursorTokenProvider.swift:79-119`
- **Описание:** `refreshAccessToken()` читает `refreshToken` из локальной БД Cursor, вызывает `/oauth/token`, но не сохраняет возможный новый `refresh_token` из ответа (и не обновляет БД Cursor — по дизайну приложение не пишет токены обратно). Если Cursor ротирует refresh token при обновлении, после перезапуска приложения старый refresh token может быть отклонён, и потребуется повторный вход в Cursor. Не подтверждено без проверки поведения OAuth-сервера Cursor; privacy-политика явно заявляет, что приложение не пишет токены обратно.
- **Рекомендуемая проверка:** Проверить документацию/фактический ответ `/oauth/token` (наличие и срок действия нового `refresh_token`) и сценарий нескольких перезапусков после истечения access token; при подтверждении — хранить refresh token в защищённом хранилище или документировать ограничение.

## 5. Автоматические проверки (сводка)

Подробности — в `TEST_REPORT.md`.

- Успешно выполнены: `./build.sh`, `./Tests/previews.sh --headless`, `./Tests/codex.sh`, `./Tests/appcast.sh`, `python3 Tests/release.py`, `./Tests/packages.sh`, `Scripts/check-version.sh v1.5.0`, проверка синтаксиса shell/Python, проверка 165 переводов и плейсхолдеров, статическая проверка XAML/XML.
- Не выполнены: Windows build/tests/smoke (`dotnet` отсутствует), dependency audit (`dotnet list package --vulnerable` и т.п.), интерактивная проверка taskbar на Windows 11, не-headless визуальные превью.

## 6. Итоговый вердикт

**RELEASE BLOCKED.**

Обоснование: подтверждена HIGH-проблема CR-001, ломающая заявленную основную функциональность Claude Code на Windows при стандартной конфигурации ОС; дополнительно есть MEDIUM-проблемы безопасности/приватности (CR-003, CR-002), производительности (CR-005, CR-006), тестирования/CI (CR-009, CR-010) и релизной гигиены (CR-012, включая несинхронизированную ветку и dirty tree).

Обязательные условия для выпуска:

1. Исправить CR-001 и подтвердить работу моста при стандартной политике PowerShell `Restricted`; обновить тест, чтобы он исполнял фактическую `CommandString`.
2. Обновить `docs/privacy.md`, README/Windows README, `docs/macOS.md` и описания в `Package.appxmanifest` для Claude Code (CR-002).
3. Привести релизную гигиену в порядок: синхронизировать с `origin/main`, выбрать новую версию, обновить манифесты и CHANGELOG, разобраться с неотслеживаемыми файлами (CR-012).
4. Прогнать Windows-сборку, тесты, smoke-test и упаковку на Windows с .NET 10; добавить macOS PR-CI и хотя бы базовые тесты критической macOS-логики (CR-009, CR-010) до релиза.
5. Устранить утечку `CURSOR_USAGE_TOKEN` в дочерний процесс Codex на macOS и остальные P1-задачи из `ACTION_PLAN.md`.

## 7. Ограничения ревью

- Windows-код проверен статически: `.NET SDK` отсутствует в данном окружении (`dotnet: command not found`; в `~/.dotnet` только служебные sentinel-файлы), поэтому `dotnet build`, `dotnet run --project Windows/AIUsage.Tests`, Windows smoke/package не выполнялись и не считаются пройденными.
- Не выполнялась интерактивная проверка на Windows 11 (attach дочернего окна к панели задач, UI Automation, DPI, полноэкранные приложения, Store-пакет), не проверялись реальные аккаунты Cursor/OpenAI/Claude и реальные сетевые API.
- Не выполнялся dependency audit (нет `.NET`/NuGet доступа в окружении; side-effects не проверялись).
- Не запускались не-headless визуальные превью (`Tests/previews.sh` без `--headless`) и не проверялась графика на реальном экране.
- Ветка `windows-win11-design` отстаёт от `origin/main`; исправления из `origin/main` (PR #6) в HEAD не входят и отдельно не ревьюились, кроме фиксации расхождения.
- Неотслеживаемые файлы `.github/prompts/code-review.md`, `.github/scripts/ai-review.py`, `.github/workflows/ai-code-review.yml` появились в рабочей директории в ходе ревью (timestamp 20:49–20:50), не созданы данным ревью и не входят в commit `7fdbae6`; их содержимое пустое.
