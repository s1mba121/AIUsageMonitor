using System.Globalization;
using System.Windows.Automation;

namespace AIUsage.Desktop;

public partial class ProviderCard : UserControl
{
    private string providerId = "";
    public event Action<string>? SetupRequested;
    public ProviderCard() => InitializeComponent();

    private void OpenSetup(object sender, RoutedEventArgs e) => SetupRequested?.Invoke(providerId);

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

    internal void Render(ProviderCardModel model, bool ru)
    {
        string T(string en, string russian) => ru ? russian : en;
        var culture = CultureInfo.GetCultureInfo(ru ? "ru-RU" : "en-US");
        providerId = model.ProviderId;
        Provider.Text = model.Title;
        Logo.Data = model.Icon;
        Plan.Text = model.Plan;
        Plan.ToolTip = model.Plan;
        Rows.Children.Clear();
        foreach (var gauge in model.Gauges)
            Row(gauge.Title, gauge.Limit, gauge.Color, ru, culture);
        for (int index = 0; index < model.Metrics.Count; index++)
        {
            var metric = model.Metrics[index];
            var line = Pair(metric.Label, metric.Value);
            line.Margin = new Thickness(0, index == 0 ? 20 : 10, 0, 0);
            Rows.Children.Add(line);
        }
        State.Text = model.State;
        Signal.Fill = model.Signal;
        Hint.Text = model.Hint;
        Hint.Visibility = Hint.Text.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
        Setup.Visibility = model.ShowSetup ? Visibility.Visible : Visibility.Collapsed;
        Setup.Content = model.SetupLabel;
        Models.Children.Clear();
        Activity.Children.Clear();
        History.Visibility = model.Totals == null ? Visibility.Collapsed : Visibility.Visible;
        if (model.Totals is not Totals totals) return;
        TokensLabel.Text = T("Tokens", "Токены");
        Total.Text = totals.Count.ToString("N0", culture);
        AutomationProperties.SetName(Details, $"{model.Title} · {TokensLabel.Text} {Total.Text}");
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
                    Background = model.Accent, Opacity = day.Tokens == 0 ? .22 : 1,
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
