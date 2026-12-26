<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/brand-dark.svg">
    <img src="docs/images/brand-light.svg" alt="AI Usage" width="480">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/s1mba121/AIUsageMonitor/releases/latest"><img alt="GitHub release" src="https://img.shields.io/github/v/release/s1mba121/AIUsageMonitor?color=1683df"></a>
  <a href="https://github.com/s1mba121/AIUsageMonitor/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/s1mba121/AIUsageMonitor/total?color=149467"></a>
  <a href="https://github.com/s1mba121/AIUsageMonitor/graphs/contributors"><img alt="Contributors" src="https://img.shields.io/github/contributors/s1mba121/AIUsageMonitor?color=8b5cf6"></a>
  <a href="LICENSE"><img alt="GPL-3.0-or-later" src="https://img.shields.io/badge/license-GPL--3.0--or--later-f46922"></a>
</p>

<p align="center"><a href="README.md">English</a> · <strong>Русский</strong></p>

<p align="center"><a href="https://ko-fi.com/H0H62CXLEN"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Поддержать AI Usage на Ko-fi"></a></p>

---

Проверяйте лимиты Cursor, Codex и Claude Code прямо во время работы. Нажмите на значок сервиса, чтобы узнать, когда обновится лимит и на какие модели ушло больше всего токенов.

<p align="center">
  <a href="#установка-на-macos-14-и-новее"><img width="246" src="docs/images/download-ru.svg" alt="Скачать для macOS · Apple Silicon + Intel"></a>
  <a href="#установка-на-windows-11"><img width="246" src="docs/images/download-win-ru.svg" alt="Скачать для Windows 11 · x64 + ARM64"></a>
</p>

<img src="docs/images/ru-overview.png" width="100%" alt="Панели Cursor и Codex с примерами лимитов и времени сброса">

## На рабочем столе

<p align="center">
  <img src="docs/images/ru-taskbar.png" width="49%" alt="Оба сервиса в левом углу панели задач Windows 11">
  <img src="docs/images/ru-desktop.png" width="49%" alt="Виджет macOS со временем сброса">
</p>
<p align="center">
  <img src="docs/images/ru-balance.png" width="49%" alt="Потрачено 64%, осталось 36%">
  <img src="docs/images/ru-alerts.png" width="49%" alt="Уведомления при расходе 80%, 90% и 100%">
</p>

_Иллюстрации с демонстрационными данными. AI Usage — независимый проект, не связанный с Cursor, OpenAI или Anthropic._

Выберите **Cursor**, **Codex**, **Claude Code** или несколько сервисов сразу. В строке меню macOS и на панели задач Windows можно показывать расход или остаток. Первое число Codex относится к пяти часам, второе — к неделе; Claude Code показывает пятичасовой, недельный и, если доступно, денежный лимит. В Windows до трёх показателей для индикатора выбираются в разделе **Виджет**. В подробной сводке всегда показан расход. Уведомления при 80%, 90% и 100% можно включить в настройках.

## Установка на macOS 14 и новее

1. Скачайте **universal.dmg** из [последнего релиза](https://github.com/s1mba121/AIUsageMonitor/releases/latest). Один образ подходит для Apple Silicon и Intel.
2. Перетащите AI Usage в «Программы» и откройте оттуда. Значки появятся в строке меню. Для обновлений используется Sparkle.
3. Войдите в Cursor. Для актуальных лимитов войдите в Codex Desktop и обновите данные в AI Usage. Устанавливать CLI отдельно не нужно.
4. Расход Claude Code читается из локальных диалогов. Для лимитов включите необязательный мост строки состояния в панели Claude Code: он сохраняет вашу прежнюю команду и в любой момент отключается.

Для виджета нажмите на рабочем столе правой кнопкой мыши и выберите **Изменить виджеты → AI Usage**. [Сборка, сочетания клавиш и помощь](docs/macOS.ru.md)

## Установка на Windows 11

Установите приложение из [Магазина Microsoft](https://apps.microsoft.com/detail/9N0WT3LJK1KX) — обновления будет устанавливать Магазин. Либо выберите автономный установщик:

1. Для отдельной установки скачайте **win-x64-Setup.exe** для Intel и AMD или **win-arm64-Setup.exe** для Windows на ARM со страницы [релизов](https://github.com/s1mba121/AIUsageMonitor/releases). Установщики включают .NET и поставляются без цифровой подписи. Хеши файлов есть в `SHA256SUMS.txt`.
2. Войдите в Codex Desktop. В разделе **Аккаунты** обновите Codex, при необходимости добавьте токен Cursor и настройте Claude Code.
3. Показатели на панели задач, её положение, тему, основной монитор и параметры трея выберите в разделах **Виджет** и **Система**.
4. В разделе **Уведомления** включите карточки, выберите экран и звук, настройте пороги, прогнозы и напоминания о сбросе.

**Переход с Windows 1.3.x** требует однократной установки 1.4.0 вручную. Закройте AI Usage через трей перед установкой. Начиная с 1.4.0 отдельные установленные копии проверяют общие релизы при запуске и каждые шесть часов, а портативные ZIP обновляются вручную. Сборки из Магазина Microsoft обновляются через Магазин и не используют обновление с GitHub; при первом запуске они один раз переносят настройки и сохранённый токен Cursor из отдельной установки. [Сборка и настройка Windows](Windows/README.md#проверка-на-windows-11)

## Данные и конфиденциальность

У AI Usage нет собственного сервера и аналитики. Приложение получает данные Cursor через API сервиса, использует локальные сессии Codex, читает локальные диалоги Claude Code и необязательный кэш строки состояния, а обновления с GitHub проверяет только в отдельных сборках для Windows и в сборке для macOS. На Mac для Cursor может потребоваться доступ к связке ключей. В Windows токен Cursor сохраняется по желанию и защищён DPAPI. [Политика конфиденциальности](docs/privacy.md) · [Подробнее для macOS](docs/macOS.ru.md#доступ-к-данным) · [Подробнее для Windows](Windows/README.md#учётные-записи)

## Как помочь

[Сообщить об ошибке](https://github.com/s1mba121/AIUsageMonitor/issues) · [Предложить изменение](CONTRIBUTING.md) · [Правила общения](CODE_OF_CONDUCT.md) · [История версий](CHANGELOG.md)

## Зависимости

- macOS · [Sparkle 2.11.0](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0)
- Windows · [.NET 10 / WPF](https://github.com/dotnet/wpf) · [WPF UI 4.3.0](https://www.nuget.org/packages/WPF-UI/4.3.0) · [ProtectedData 10.0.0](https://www.nuget.org/packages/System.Security.Cryptography.ProtectedData/10.0.0)
- Инструменты сборки · [CsWin32](https://www.nuget.org/packages/Microsoft.Windows.CsWin32/0.3.382) · [Inno Setup](https://jrsoftware.org/isinfo.php)
- Значки · [Lobe Icons](https://github.com/lobehub/lobe-icons) · [MIT](Resources/LobeIcons-LICENSE.txt)

## Лицензия

© 2026 s1mba121 · [GNU GPL версии 3 или более поздней](LICENSE) · `GPL-3.0-or-later`. См. [условия](NOTICE.txt). Лицензии сторонних компонентов доступны в разделе **О приложении → Лицензии открытого ПО**.
