# Executive Summary

- **Проект:** AI Usage (`AIUsageMonitor`) — нативное приложение для macOS (SwiftUI/AppKit, виджет WidgetKit) и Windows (WPF/.NET 10), отображающее лимиты и расход Cursor, Codex и Claude Code.
- **Версия:** `1.5.0` (macOS build `16`, Windows `1.5.0.0`).
- **Дата проверки:** 2026-12-25.
- **Git branch:** `windows-win11-design`.
- **Commit:** `7fdbae686647a80c7718952d91decd09bee27be1` (`7fdbae6`).
- **Состояние рабочей директории:** на момент старта — чистая; на момент завершения — **dirty**: присутствуют неотслеживаемые файлы `.github/prompts/code-review.md`, `.github/scripts/ai-review.py`, `.github/workflows/ai-code-review.yml` (пустые, появились в ходе ревью, в ревьюируемый commit не входят). Исходный код в рамках ревью не изменялся.
- **Область проверки:** весь исходный код `Sources/`, `Widget/`, `Windows/AIUsage.Core/`, `Windows/AIUsage.Windows/`, `Windows/AIUsage.Startup/`, `Windows/AIUsage.Tests/`, скрипты сборки/релиза `Scripts/`, `Tools/`, `Tests/`, workflow-файлы `.github/workflows/`, документация и метаданные пакетов; HEAD относительно стабильного тега `v1.5.0`.
- **Итоговая оценка:** **65.0 / 100** — Needs Improvement.
- **Количество подтверждённых проблем:** 12 — Critical: 0, High: 1, Medium: 8, Low: 3, Info: 0. Дополнительно зафиксированы 2 гипотезы, требующие проверки.
- **Release Verdict:** **RELEASE BLOCKED**.

## Основные риски

1. **HIGH / CR-001:** Windows-мост строки состояния Claude Code записывает команду `powershell -NoProfile -File ...` без `-ExecutionPolicy Bypass`. На Windows 11 по умолчанию действует политика `Restricted`, поэтому мост не запускается, лимиты Claude не обновляются, а существующая строка состояния пользователя перестаёт отображаться. Автотест маскирует проблему, вызывая скрипт с явным `-ExecutionPolicy Bypass`, а не через реальную `CommandString`.
2. **MEDIUM / CR-002:** политика конфиденциальности, README/Windows README и описание приложения в Store-манифесте не отражают Claude Code: не описаны чтение локальных транскриптов, email, изменение `~/.claude/settings.json`, создание скрипта моста и кэша `aiusage-statusline.json`.
3. **MEDIUM / CR-012:** HEAD содержит 3 пользовательских изменения после уже выпущенного тега `v1.5.0`, но версия и CHANGELOG не обновлены; ветка отстаёт от `origin/main` (в ней отсутствуют исправления Claude из PR #6), а рабочая директория содержит неотслеживаемые файлы.
4. **MEDIUM / CR-003:** macOS-помощник Codex наследует переменную окружения `CURSOR_USAGE_TOKEN`, тогда как Windows-версия явно удаляет её перед запуском дочернего процесса.
5. **MEDIUM / CR-005, CR-006:** чтение локальных данных Claude/Codex имеет неограниченный буфер строки на macOS и повторно полностью парсит `~/.claude.json` на каждом обновлении на обеих платформах.
6. **MEDIUM / CR-009, CR-010:** macOS не имеет CI на pull request (только на теги) и не имеет автоматических тестов критической логики Claude/Cursor/Codex.

## Отчеты

- [CODE_REVIEW.md](CODE_REVIEW.md) — полный технический отчёт с доказательствами, оценками и рекомендациями.
- [ACTION_PLAN.md](ACTION_PLAN.md) — приоритизированный план исправлений P0–P3.
- [TEST_REPORT.md](TEST_REPORT.md) — результаты автоматических проверок и пропущенных проверок.
- [REVIEW_RESULT.json](REVIEW_RESULT.json) — машиночитаемый результат ревью.
