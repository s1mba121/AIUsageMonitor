using System.Globalization;

namespace AIUsage.Desktop;

public partial class ProviderCard : UserControl
{
    public ProviderCard() => InitializeComponent();

    private static DockPanel Pair(string left, string right)
    {
        var line = new DockPanel { Margin = new Thickness(0, 9, 0, 3) };
        var value = new TextBlock { Text = right, FontWeight = FontWeights.SemiBold };
        DockPanel.SetDock(value, Dock.Right);
        line.Children.Add(value);
        line.Children.Add(new TextBlock { Text = left, TextTrimming = TextTrimming.CharacterEllipsis });
        return line;
    }

    private void Row(string title, Limit? limit, bool ru)
    {
        var reset = limit?.Reset?.ToLocalTime().ToString("d MMM, HH:mm", CultureInfo.GetCultureInfo(ru ? "ru-RU" : "en-US"));
        var label = reset == null ? title : title + (ru ? "   ·   Сброс " : "   ·   Resets ") + reset;
        Rows.Children.Add(Pair(label, limit?.Percent ?? "—"));
        Rows.Children.Add(new ProgressBar
        {
            Height = 5, Minimum = 0, Maximum = 100, Value = Math.Min(100, limit?.Used ?? 0),
            Foreground = limit?.Used >= 100 ? Brushes.IndianRed : limit?.Used >= 80 ? Brushes.DarkOrange
                : new SolidColorBrush(Color.FromRgb(45, 136, 219)),
            Margin = new Thickness(0, 3, 0, 4)
        });
    }

    public void Render(string provider, Usage usage, DateTimeOffset now, bool ru)
    {
        string T(string en, string russian) => ru ? russian : en;
        var cursor = provider == "Cursor";
        Provider.Text = provider;
        Logo.Data = (Geometry)FindResource(provider + "Icon");
        var limits = usage.Visible(now);
        Plan.Text = limits.Plan ?? "";
        if (limits.Credits is string balance) Plan.Text += T("  ·  Credits ", "  ·  Кредиты ") + balance;
        Rows.Children.Clear();
        if (cursor) Row(T("Quota", "Лимит"), limits.Primary, ru);
        else
        {
            Row(T("5 hours", "5 часов"), limits.Primary, ru);
            Row(T("Weekly", "Неделя"), limits.Weekly, ru);
        }
        Hint.Text = usage.Status switch
        {
            Status.Loading => T("Checking…", "Проверка…"),
            Status.Disconnected when cursor => T("Connect Cursor in Settings.", "Подключите Cursor в настройках."),
            Status.Disconnected => T("Install the Codex CLI and run codex login.", "Установите Codex CLI и выполните codex login."),
            Status.Failed when cursor => T("Check your connection and Cursor token.", "Проверьте сеть и токен Cursor."),
            Status.Failed => T("Check your Codex CLI sign-in.", "Проверьте вход в Codex CLI."),
            Status.Local when limits.Empty => T("Local history only. Sign in with codex login for live limits.", "Локальная история. Для актуальных лимитов выполните codex login."),
            Status.Local => T("Local session at ", "Локальная сессия в ") + usage.Observed?.ToLocalTime().ToString("HH:mm"),
            _ => ""
        };
        Hint.Visibility = Hint.Text.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
        Models.Children.Clear();
        Breakdown.Visibility = usage.Totals == null ? Visibility.Collapsed : Visibility.Visible;
        if (usage.Totals is not Totals totals) return;
        Breakdown.Header = T("Tokens  ", "Токены  ") + totals.Count.ToString("N0");
        if (totals.Requests is long requests) Models.Children.Add(Pair(T("Requests", "Запросы"), requests.ToString("N0")));
        if (totals.Cost is double cost) Models.Children.Add(Pair(T("Estimated cost", "Оценка стоимости"), $"$ {cost:N2}"));
        foreach (var item in totals.Models) Models.Children.Add(Pair(item.Model, item.Count.ToString("N0")));
    }
}
