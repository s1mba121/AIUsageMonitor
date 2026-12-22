namespace AIUsage.Desktop;

public partial class Meter : UserControl
{
    public Meter() => InitializeComponent();

    public void Render(Limits cursor, Limits codex, string summary)
    {
        static void Set(TextBlock label, Limit? value)
        {
            label.Text = value == null ? "—" : value.Used > 100 ? "100+" : $"{Math.Floor(value.Used):0}%";
            label.Foreground = value?.Used >= 100 ? Brushes.Salmon : value?.Used >= 80 ? Brushes.Orange : Brushes.White;
        }
        Set(CursorValue, cursor.Primary);
        Set(ShortValue, codex.Primary);
        Set(WeekValue, codex.Weekly);
        ToolTip = summary;
        System.Windows.Automation.AutomationProperties.SetName(this, summary);
    }
}
