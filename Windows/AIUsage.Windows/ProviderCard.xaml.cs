using System.Globalization;
using System.Windows.Automation;

namespace AIUsage.Desktop;

public partial class ProviderCard : UserControl
{
    private static readonly Brush Blue = new SolidColorBrush(Color.FromRgb(49, 142, 228));
    private static readonly Brush Teal = new SolidColorBrush(Color.FromRgb(24, 166, 152));
    public event Action? SetupRequested;
    public ProviderCard() => InitializeComponent();

    private void OpenSetup(object sender, RoutedEventArgs e) => SetupRequested?.Invoke();

    private void ToggleBreakdown(object sender, RoutedEventArgs e)
    {
        bool expand = !Breakdown.IsVisible;
        Breakdown.Visibility = expand ? Visibility.Visible : Visibility.Collapsed;
        Arrow.Text = expand ? "\uE70E" : "\uE70D";
        if (expand) Dispatcher.InvokeAsync(() => Breakdown.BringIntoView(), System.Windows.Threading.DispatcherPriority.Loaded);
    }

    private static DockPanel Pair(string left, string right)
    {
        var line = new DockPanel { Margin = new Thickness(0, 9, 0, 3) };
        var value = new TextBlock { Text = right, FontWeight = FontWeights.SemiBold, Margin = new Thickness(8,0,0,0) };
        DockPanel.SetDock(value, Dock.Right);
        line.Children.Add(value);
        line.Children.Add(new TextBlock { Text = left, ToolTip = left, TextTrimming = TextTrimming.CharacterEllipsis });
        return line;
    }

    private void Row(string title, Limit limit, Brush color, bool ru, CultureInfo culture)
    {
        var reset = limit.Reset?.ToLocalTime().ToString("d MMM, HH:mm", culture);
        var label = reset == null ? title : title + (ru ? "   ·   Сброс " : "   ·   Resets ") + reset;
        var line = Pair(label, limit.Used.ToString("0.#", culture) + "%");
        var percent = (TextBlock)line.Children[0];
        percent.FontSize = 19;
        ((TextBlock)line.Children[1]).VerticalAlignment = VerticalAlignment.Center;
        line.Margin = new Thickness(0,14,0,6);
        Rows.Children.Add(line);
        var track = new Grid { Height = 6 };
        track.Children.Add(new Border { Background = Foreground, Opacity = .11, CornerRadius = new CornerRadius(3) });
        var ratio = Math.Clamp(limit.Used / 100, 0, 1);
        var fill = new Grid();
        fill.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(ratio, GridUnitType.Star) });
        fill.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1 - ratio, GridUnitType.Star) });
        fill.Children.Add(new Border
        {
            Background = limit.Used >= 100 ? Brushes.IndianRed : limit.Used >= 80 ? Brushes.DarkOrange : color,
            CornerRadius = new CornerRadius(3)
        });
        track.Children.Add(fill);
        Rows.Children.Add(track);
    }

    public void Render(string provider, Usage usage, DateTimeOffset now, bool ru)
    {
        string T(string en, string russian) => ru ? russian : en;
        var culture = CultureInfo.GetCultureInfo(ru ? "ru-RU" : "en-US");
        bool cursor = provider == "Cursor";
        Provider.Text = provider;
        Logo.Data = (Geometry)FindResource(provider + "Icon");
        var limits = usage.Visible(now);
        Plan.Text = limits.Plan ?? "";
        if (limits.Credits is string balance)
            Plan.Text += T("  ·  Credits ", "  ·  Кредиты ") + balance;
        Plan.ToolTip = Plan.Text;
        Rows.Children.Clear();
        if (limits.Primary is Limit first)
            Row(cursor ? T("Quota", "Лимит") : T("5 hours", "5 часов"), first, cursor ? Blue : Teal, ru, culture);
        if (!cursor && limits.Weekly is Limit weekly) Row(T("Weekly", "Неделя"), weekly, Teal, ru, culture);
        if (cursor && usage.Totals is { Requests: long requestsCount, Cost: double estimate })
        {
            var metrics = Pair(T("Requests", "Запросы") + "   " + requestsCount.ToString("N0", culture),
                T("Est. ", "≈ ") + "$" + estimate.ToString("N2", culture));
            metrics.Margin = new Thickness(0,20,0,0);
            Rows.Children.Add(metrics);
        }
        State.Text = usage.Status switch
        {
            Status.Loading => T("Checking…", "Проверка…"),
            Status.Disconnected => T("Offline", "Не подключён"),
            Status.Unauthorized => T("Sign in", "Нужен вход"),
            Status.Failed => T("Unavailable", "Недоступно"),
            Status.Local => T("Local", "Локально"),
            Status.Demo => T("Demo", "Демо"),
            Status.Cached => T("Saved", "Из кэша"),
            Status.Live when !cursor => usage.FromDesktop ? "Desktop" : "CLI",
            _ => T("Connected", "Подключён")
        };
        Signal.Fill = usage.Status switch
        {
            Status.Live => Brushes.MediumSeaGreen,
            Status.Failed or Status.Unauthorized or Status.Cached => Brushes.DarkOrange,
            Status.Local or Status.Demo => Blue,
            _ => Brushes.Gray
        };
        Hint.Text = usage.Status switch
        {
            Status.Loading => "",
            Status.Disconnected when cursor => T("Add a Cursor access token to see usage and costs.",
                "Добавьте токен доступа Cursor, чтобы видеть расход и стоимость."),
            Status.Disconnected => T("Sign in to Codex Desktop, start a session, then refresh.",
                "Войдите в Codex Desktop, начните сеанс и обновите данные."),
            Status.Unauthorized => T("Cursor rejected the token. Disconnect and enter a new one.",
                "Cursor отклонил токен. Отключите аккаунт и введите новый токен."),
            Status.Failed when cursor => T("Could not load usage. Check your connection and retry.",
                "Не удалось получить расход. Проверьте сеть и обновите данные."),
            Status.Failed => T("Check your connection and sign-in in Codex.", "Проверьте соединение и вход в Codex."),
            Status.Local when limits.Empty => T("Local history only. Open Codex and refresh to check limits.",
                "Доступна только история. Откройте Codex и обновите данные."),
            Status.Local => T("Local session at ", "Локальная сессия в ") + usage.Observed?.ToLocalTime().ToString("HH:mm"),
            Status.Cached when limits.Empty => T("Offline. Limits expired.", "Нет связи. Лимиты устарели."),
            Status.Cached => T("Offline. Last update at ", "Нет связи. Последнее обновление в ") + usage.Observed?.ToLocalTime().ToString("HH:mm"),
            _ when limits.Empty => T("Waiting for new limits.", "Ожидаем новые лимиты."),
            _ => ""
        };
        Hint.Visibility = Hint.Text.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
        Setup.Visibility = usage.Status is Status.Disconnected or Status.Unauthorized || (!cursor && usage.Status == Status.Failed)
            ? Visibility.Visible : Visibility.Collapsed;
        Setup.Content = cursor ? T("Set up Cursor", "Настроить Cursor") : T("Check connection", "Проверить подключение");
        Models.Children.Clear();
        Activity.Children.Clear();
        History.Visibility = usage.Totals == null ? Visibility.Collapsed : Visibility.Visible;
        if (usage.Totals is not Totals totals) return;
        TokensLabel.Text = T("Tokens", "Токены");
        Total.Text = totals.Count.ToString("N0", culture);
        AutomationProperties.SetName(Details, $"{provider} · {TokensLabel.Text} {Total.Text}");
        Activity.Visibility = Dates.Visibility = totals.Daily.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
        if (totals.Daily.Length > 0)
        {
            var max = Math.Max(1L, totals.Daily.Max(day => day.Tokens));
            Start.Text = totals.Daily[0].Date.ToString("d MMM", culture);
            End.Text = T("Today", "Сегодня");
            foreach (var day in totals.Daily)
            {
                var tip = day.Date.ToString("d MMM", culture) + " · " + day.Tokens.ToString("N0", culture);
                var column = new Grid { ToolTip = tip, Background = Brushes.Transparent };
                AutomationProperties.SetName(column, tip);
                column.Children.Add(new Border
                {
                    Height = Math.Max(2, 56.0 * day.Tokens / max), MaxWidth = 28,
                    Background = Teal, Opacity = day.Tokens == 0 ? .22 : 1,
                    VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(2,0,2,0),
                    CornerRadius = new CornerRadius(2)
                });
                Activity.Children.Add(column);
            }
        }
        if (totals.Cost == null && totals.Requests is long requests) Models.Children.Add(Pair(T("Requests", "Запросы"), requests.ToString("N0", culture)));
        if (totals.Requests == null && totals.Cost is double cost) Models.Children.Add(Pair(T("Estimated cost", "Оценка стоимости"), "$ " + cost.ToString("N2", culture)));
        foreach (var item in totals.Models) Models.Children.Add(Pair(item.Model, item.Count.ToString("N0", culture)));
    }
}
