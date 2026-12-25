using System.Collections.Generic;

namespace AIUsage.Desktop;

internal static class ProviderPalette
{
    public static readonly Brush Blue = new SolidColorBrush(Color.FromRgb(49, 142, 228));
    public static readonly Brush Teal = new SolidColorBrush(Color.FromRgb(24, 166, 152));

    public static Brush Signal(Status status) => status switch
    {
        Status.Live => Brushes.MediumSeaGreen,
        Status.Failed or Status.Unauthorized or Status.Cached => Brushes.DarkOrange,
        Status.Local or Status.Demo => Blue,
        _ => Brushes.Gray
    };
}

internal sealed record ProviderGaugeModel(string Title, Limit Limit, Brush Color);

internal sealed record ProviderMetricModel(string Label, string Value);

internal sealed record ProviderCardModel(
    string ProviderId,
    string Title,
    Geometry Icon,
    string Plan,
    IReadOnlyList<ProviderGaugeModel> Gauges,
    IReadOnlyList<ProviderMetricModel> Metrics,
    string State,
    Brush Signal,
    string Hint,
    bool ShowSetup,
    string SetupLabel,
    Totals? Totals,
    Brush Accent);

internal sealed record ProviderAlert(string Key, string Name, Limit? Value);

internal interface IProviderUiHost
{
    bool IsRefreshing { get; }
    void RefreshRequested();
    void ProviderChanged(string providerId);
    void ShowOverview();
}

internal abstract class UsageProvider
{
    public abstract string Id { get; }
    public abstract string Title { get; }
    public abstract Geometry Icon { get; }
    public Usage State { get; protected set; } = Usage.Missing(Status.Loading);
    public virtual bool StorageFailed => false;
    public virtual string? StorageFailureMessage(bool russian) => StorageFailed
        ? (russian ? "Не удалось прочитать или сохранить сохранённые данные" : "Could not access saved credentials")
        : null;

    public abstract Task<Usage?> ReadAsync(int days, bool demo, CancellationToken cancel);

    public void Apply(Usage next, DateTimeOffset now) => State = State.OnRefresh(next, now);
    public void ClearTotals() => State = State with { Totals = null };
    public void Reset(Status status) => State = Usage.Missing(status);

    public abstract ProviderCardModel CreateCardModel(DateTimeOffset now, bool russian, bool demo);
    public abstract TaskbarEntry? CreateTaskbarEntry(DateTimeOffset now, bool russian, bool remaining, bool demo);
    public abstract string TaskbarDescription(bool russian);
    public abstract IEnumerable<ProviderAlert> Alerts(DateTimeOffset now, bool russian);
    // Values of this service that can be put into a taskbar slot.
    public virtual IEnumerable<(string Kind, string Name)> MeterKinds(bool russian) =>
        [("5h", russian ? "5 часов" : "5 hours"), ("week", russian ? "неделя" : "week")];
    public virtual Limit? MeterLimit(string kind, DateTimeOffset now) =>
        kind == "week" ? State.Visible(now).Weekly : State.Visible(now).Primary;

    public virtual string? OverviewSummary(bool russian, bool demo) => null;
    public virtual FrameworkElement? CreateAccountView(IProviderUiHost host) => null;
    public virtual void UpdateAccountView(bool russian, bool demo) { }
    public virtual void FocusAccountView() { }
    public virtual void ClearSensitiveInput() { }
    public virtual IEnumerable<string> EnvironmentSecrets => [];
}

internal sealed class ProviderRegistry
{
    public IReadOnlyList<UsageProvider> Providers { get; }

    public ProviderRegistry(IEnumerable<UsageProvider> providers) => Providers = providers.ToArray();

    public UsageProvider? Find(string id) => Providers.FirstOrDefault(p => p.Id == id);

    public async Task RefreshAsync(int days, bool demo, CancellationToken cancel,
        Action<UsageProvider> changed, Func<UsageProvider, bool>? accept = null)
    {
        var tasks = Providers.Select(async provider =>
        {
            Usage? next = null;
            bool failed = false;
            try
            {
                next = await provider.ReadAsync(days, demo, cancel);
            }
            catch (OperationCanceledException) when (cancel.IsCancellationRequested) { return; }
            catch (Exception) { failed = true; }
            if (cancel.IsCancellationRequested || !(accept?.Invoke(provider) ?? true)) return;
            if (next is Usage usage)
            {
                provider.Apply(usage, DateTimeOffset.Now);
                changed(provider);
            }
            else if (failed)
            {
                provider.Apply(Usage.Missing(Status.Failed), DateTimeOffset.Now);
                changed(provider);
            }
        });
        await Task.WhenAll(tasks);
    }

    public DateTimeOffset NextExpiry(DateTimeOffset now)
    {
        var dates = new List<DateTimeOffset>();
        foreach (var provider in Providers)
        {
            var visible = provider.State.Visible(now);
            if (visible.Primary?.Reset is DateTimeOffset primary) dates.Add(primary);
            if (visible.Weekly?.Reset is DateTimeOffset weekly) dates.Add(weekly);
            if (provider.State.Observed is DateTimeOffset observed) dates.Add(observed.AddHours(1));
        }
        return dates.Where(x => x > now).DefaultIfEmpty(DateTimeOffset.MaxValue).Min();
    }
}