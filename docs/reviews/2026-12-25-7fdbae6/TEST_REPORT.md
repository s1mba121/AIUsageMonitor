# Отчёт о выполненных проверках

- **Проект:** AI Usage
- **Commit:** `7fdbae686647a80c7718952d91decd09bee27be1`
- **Окружение:** macOS, `x86_64` (Apple Swift 6.2.4, `swiftc` доступен), Python 3 доступен, `dotnet` отсутствует (`dotnet: command not found`).
- **Дата:** 2026-12-25.
- **Важно:** Исходный код не изменялся. Артефакты сборки создавались только в игнорируемой `build/`. На момент завершения проверки в рабочей директории появились неотслеживаемые файлы `.github/prompts/code-review.md`, `.github/scripts/ai-review.py`, `.github/workflows/ai-code-review.yml` (0 байт, не созданы данным ревью, в commit не входят).

## Сводка

| Проверка | Команда | Статус | Результат |
|---|---|---|---|
| Git status/branch/commit | `git status --porcelain=v1; git branch --show-current; git rev-parse HEAD` | INFO | Ветка `windows-win11-design`, HEAD `7fdbae686647a80c7718952d91decd09bee27be1`. На старте дерево чистое; в конце — 3 неотслеживаемых пути (`.github/prompts/`, `.github/scripts/`, `.github/workflows/ai-code-review.yml`). |
| Сборка macOS | `./build.sh` | PASS | `build/AI Usage.app` собран, Sparkle checksum OK, widget extension подписан ad hoc, `Validated WidgetKit bundle, resources and App Group entitlements`, `Built: build/AI Usage.app`. |
| Headless-проверки macOS | `./Tests/previews.sh --headless` | PASS | `Checked 165 translations and placeholders`; `Passed installer cleanup checks`; `Passed usage alert checks`; `Passed widget snapshot checks`; `Passed checks for en`; `Passed checks for ru`. |
| Тесты Codex | `./Tests/codex.sh` | PASS | `Passed Desktop discovery, signature rejection, stdio, CLI fallback and quota checks`. |
| Тест Sparkle-фида | `./Tests/appcast.sh` | PASS | `Validated Sparkle feed and signing key checks`. |
| Тест release-сборщика | `python3 Tests/release.py` | PASS | `Verified combined release, feed, missing and corrupt artifacts`. |
| Локальная упаковка macOS | `./Tests/packages.sh` | PASS | Universal app (x86_64+arm64) собран, local DMG/ZIP созданы, `hdiutil verify` VALID, SHA256SUMS и `unzip -t` OK, `Validated app Finder metadata, installer window, background alias and icon positions`. |
| Проверка версии | `Scripts/check-version.sh v1.5.0` | PASS | Выведен раздел CHANGELOG 1.5.0, exit 0. (Примечание: тег `v1.5.0` уже указывает на `d6a7368`, см. CR-012.) |
| Синтаксис shell-скриптов | `bash -n build.sh Scripts/*.sh Tests/*.sh` | PASS | Синтаксических ошибок нет. |
| Синтаксис Python-скриптов | `python3 -m py_compile Scripts/assemble-release.py Scripts/installer.py Tests/release.py Tests/installer.py Tests/widget_bundle.py` | PASS | Ошибок компиляции нет; созданные `__pycache__` удалены. |
| Локализация (ключи/плейсхолдеры) | Python-скрипт сравнения `Resources/{en,ru}.lproj/Localizable.strings` + поиск `localized("...")` | PASS | en 165 ключей, ru 165; пропущенных ключей нет; несовпадений числа `%@` нет; все использованные в коде ключи присутствуют в en. |
| Статическая проверка XAML/XML | Python `xml.etree.ElementTree.parse` для `MainWindow.xaml`, `ProviderCard.xaml`, `App.xaml`, `Icons.xaml`; поиск дублей `x:Name` и отсутствующих обработчиков | PASS | XML корректен; дублей `x:Name` нет; все XAML-обработчики событий найдены в C#. Это не заменяет компиляцию WPF. |
| Windows build | `dotnet build Windows/AIUsage.slnx -c Release` | NOT RUN | Причина: `dotnet` не установлен в окружении ревью; в `~/.dotnet` только sentinel-файлы без SDK. Не считается пройденной. |
| Windows core/UI tests | `dotnet run --project Windows/AIUsage.Tests -c Release` | NOT RUN | Причина: отсутствует .NET SDK. Не считается пройденной. |
| Windows smoke test | `dotnet run --project Windows/AIUsage.Windows -c Release -- --smoke-test` | NOT RUN | Причина: отсутствует .NET SDK и Windows-окружение. Не считается пройденной. |
| Windows packaging / Store MSIX | `./Windows/Package.ps1`, `./Windows/Package.Msix.ps1` | NOT RUN | Причина: отсутствует .NET SDK/Windows/Windows SDK; не запускалось. |
| Dependency audit | `dotnet list package --vulnerable` / аудит зависимостей | NOT RUN | Причина: отсутствует .NET SDK/NuGet-доступ; не выполнялось. Зафиксированы только версии из `*.csproj`: WPF-UI 4.3.0, ProtectedData 10.0.0, CsWin32 0.3.382, Sparkle 2.11.0 (проверяется контрольная сумма в `Scripts/sparkle.sh`). |
| Полные визуальные превью macOS | `./Tests/previews.sh` (без `--headless`) | NOT RUN | Причина: требует GUI/дисплей и не нужен для базовой проверки; headless-вариант пройден. |
| Интерактивная проверка Windows taskbar / реальные аккаунты | — | NOT RUN | Причина: нет Windows 11 и доступа к аккаунтам; не проверялось. |

## Детали выполненных команд

### `./build.sh`

- Статус: PASS.
- Ключевой вывод:
  - `Sparkle.zip: OK` (скачан/an existing archive проверен по SHA-256; использован уже имеющийся `build/sparkle-2.11.0/Sparkle.zip`).
  - Подписаны вспомогательные компоненты Sparkle.
  - `Validated WidgetKit bundle, resources and App Group entitlements`.
  - `Built: build/AI Usage.app`.

### `./Tests/previews.sh --headless`

- Статус: PASS.
- Проверяет переводы (165), installer cleanup, историю уведомлений, сериализацию/миграцию WidgetSnapshot, форматирование и язык для en/ru.
- Не покрывает бизнес-логику провайдеров Claude/Cursor/Codex на macOS (см. CR-010).

### `./Tests/codex.sh`

- Статус: PASS.
- Проверяет discovery Codex.app/CLI, отклонение неподписанного приложения, JSON-RPC stdio, fallback на CLI, парсинг лимитов и квот.

### `./Tests/appcast.sh`

- Статус: PASS.
- Проверяет валидацию ключа Ed25519, отклонение несовпадающего ключа, генерацию `appcast.xml`, размер/подпись вложения.

### `python3 Tests/release.py`

- Статус: PASS.
- Проверяет объединение macOS/Windows артефактов, проверку SHA-256, appcast URL/length, отклонение отсутствующих/повреждённых файлов.

### `./Tests/packages.sh`

- Статус: PASS.
- Собирает universal-приложение, проверяет подписи/архитектуры/ресурсы, создаёт local DMG/ZIP, проверяет checksum и структуру DMG (Finder metadata, background alias, icon positions).
- Выходные файлы находятся в `build/packages/local/` (игнорируется git).

### `Scripts/check-version.sh v1.5.0`

- Статус: PASS.
- Подтверждает соответствие `Info.plist`, `Windows/Directory.Build.props` и CHANGELOG для `v1.5.0`; при этом сам тег `v1.5.0` уже относится к предыдущему коммиту `d6a7368`, а HEAD содержит изменения после него (см. CR-012).

## Изменения в рабочей директории

- До/после запуска проверок: `git status --porcelain=v1` показал только неотслеживаемые файлы:
  - `.github/prompts/` (`code-review.md`, 0 байт)
  - `.github/scripts/` (`ai-review.py`, 0 байт)
  - `.github/workflows/ai-code-review.yml` (0 байт)
- Эти файлы не входят в commit `7fdbae6`, не создавались ревью и не влияют на результаты сборки (не входят в цели Swift/WPF). Рекомендуется удалить/оформить отдельно до коммита/релиза.
- Исходный код проекта не изменялся; созданы только отчёты в `docs/reviews/2026-12-25-7fdbae6/`.
