using System.Collections.Generic;
using System.Globalization;
using System.Net.Http;
using System.Text.Json;

namespace AIUsage.Desktop;

internal sealed class CursorProvider : UsageProvider
{
    private readonly HttpClient http;
    private readonly bool demo;
    private string? token;
    private bool fromEnvironment;
    private bool stored, storageFailed, rememberOnSuccess, russian;
    private IProviderUiHost? host;
    private TextBlock? helpText;
    private PasswordBox? tokenBox;
    private CheckBox? rememberBox;
    private Wpf.Ui.Controls.Button? connectButton;

    public CursorProvider(HttpClient http, bool demo)
    {
        this.http = http;
        this.demo = demo;
        if (demo) return;
        token = Environment.GetEnvironmentVariable("CURSOR_USAGE_TOKEN");
        fromEnvironment = !string.IsNullOrWhiteSpace(token);
        if (!fromEnvironment)
        {
            token = WindowsIntegration.ReadToken(out storageFailed);
            stored = token != null;
        }
    }

    public override string Id => "cursor";
    public override string Title => "Cursor";
    public override Geometry Icon => (Geometry)Application.Current.FindResource("CursorIcon");
    public override IEnumerable<string> EnvironmentSecrets { get { yield return "CURSOR_USAGE_TOKEN"; } }
    public override bool StorageFailed => storageFailed;
    public override string? StorageFailureMessage(bool russian) => storageFailed
        ? T(russian, "Could not access saved Cursor token", "Не удалось прочитать или сохранить токен Cursor")
        : null;

    private static string T(bool russian, string en, string ru) => russian ? ru : en;

    public override async Task<Usage?> ReadAsync(int days, bool demoMode, CancellationToken cancel)
    {
        if (demoMode)
        {
            var now = DateTimeOffset.Now;
            var totals = new Totals([new("Grok", days * 18400), new("Auto", days * 4300)], days * 8, days * 0.81);
            return new Usage(new Limits(new Limit(42.6, now.AddDays(3)), Plan: "Pro"), totals, Status.Demo);
        }
        if (string.IsNullOrWhiteSpace(token)) return Usage.Missing(Status.Disconnected);
        var key = token;
        Usage data;
        try { data = await new CursorClient(http).ReadAsync(key, days, cancel); }
        catch (OperationCanceledException) when (cancel.IsCancellationRequested) { throw; }
        catch (Exception ex) when (ex is HttpRequestException or FormatException or OperationCanceledException
            or ArgumentException or JsonException)
        { data = Usage.Missing(Status.Failed); }
        if (key != token) return null;
        if (rememberOnSuccess && data.Status == Status.Live)
        {
            stored = WindowsIntegration.StoreToken(key);
            storageFailed = !stored;
            rememberOnSuccess = false;
        }
        if (data.Status == Status.Unauthorized) rememberOnSuccess = false;
        return data;
    }

    public override ProviderCardModel CreateCardModel(DateTimeOffset now, bool russian, bool demoMode)
    {
        var culture = CultureInfo.GetCultureInfo(russian ? "ru-RU" : "en-US");
        var limits = State.Visible(now);
        var gauges = new List<ProviderGaugeModel>();
        if (limits.Primary is Limit first)
            gauges.Add(new(T(russian, "Quota", "Лимит"), first, ProviderPalette.Blue));
        var metrics = new List<ProviderMetricModel>();
        if (State.Totals is { Requests: long requestsCount, Cost: double estimate })
            metrics.Add(new(
                T(russian, "Requests", "Запросы") + "   " + requestsCount.ToString("N0", culture),
                T(russian, "Est. ", "≈ ") + "$" + estimate.ToString("N2", culture)));
        var state = State.Status switch
        {
            Status.Loading => T(russian, "Checking…", "Проверка…"),
            Status.Disconnected => T(russian, "Offline", "Не подключён"),
            Status.Unauthorized => T(russian, "Sign in", "Нужен вход"),
            Status.Failed => T(russian, "Unavailable", "Недоступно"),
            Status.Local => T(russian, "Local", "Локально"),
            Status.Demo => T(russian, "Demo", "Демо"),
            Status.Cached => T(russian, "Saved", "Из кэша"),
            _ => T(russian, "Connected", "Подключён")
        };
        var hint = State.Status switch
        {
            Status.Loading => "",
            Status.Disconnected => T(russian, "Add a Cursor access token to see usage and costs.",
                "Добавьте токен доступа Cursor, чтобы видеть расход и стоимость."),
            Status.Unauthorized => T(russian, "Cursor rejected the token. Disconnect and enter a new one.",
                "Cursor отклонил токен. Отключите аккаунт и введите новый."),
            Status.Failed => T(russian, "Could not load usage. Check your connection and retry.",
                "Не удалось получить расход. Проверьте сеть и обновите данные."),
            Status.Cached when limits.Empty => T(russian, "Offline. Limits expired.", "Нет связи. Лимиты устарели."),
            Status.Cached => T(russian, "Offline. Last update at ", "Нет связи. Последнее обновление в ")
                + State.Observed?.ToLocalTime().ToString("HH:mm"),
            _ when limits.Empty => T(russian, "Waiting for new limits.", "Ожидаем новые лимиты."),
            _ => ""
        };
        var showSetup = State.Status is Status.Disconnected or Status.Unauthorized;
        return new ProviderCardModel(Id, Title, Icon,
            limits.Plan ?? "", gauges, metrics, state, ProviderPalette.Signal(State.Status), hint, showSetup,
            T(russian, "Set up Cursor", "Настроить Cursor"), State.Totals, ProviderPalette.Teal);
    }

    public override TaskbarEntry? CreateTaskbarEntry(DateTimeOffset now, bool russian, bool remaining, bool demoMode)
    {
        var limits = State.Visible(now);
        var text = TaskbarReadout.Percent(limits.Primary, "F1", russian, remaining);
        return new TaskbarEntry(Id, text, $"Cursor {text}", limits.Primary?.Used);
    }

    public override IEnumerable<(string Kind, string Name)> MeterKinds(bool russian) =>
        [("quota", russian ? "лимит" : "quota")];

    public override string TaskbarDescription(bool russian) => "Cursor";

    public override IEnumerable<ProviderAlert> Alerts(DateTimeOffset now, bool russian)
    {
        yield return new ProviderAlert("cursor.primary", "Cursor", State.Visible(now).Primary);
    }

    public override string? OverviewSummary(bool russian, bool demoMode) =>
        State.Status == Status.Live ? "Cursor" : null;

    public override FrameworkElement? CreateAccountView(IProviderUiHost uiHost)
    {
        host = uiHost;
        var card = new Border
        {
            Style = (Style)Application.Current.FindResource("Card"),
            Margin = new Thickness(6, 8, 6, 4)
        };
        var panel = new StackPanel();
        var header = new StackPanel { Orientation = Orientation.Horizontal };
        var logo = new System.Windows.Shapes.Path
        {
            Data = Icon,
            Width = 18,
            Height = 18,
            Stretch = Stretch.Uniform,
            Margin = new Thickness(0, 0, 8, 0)
        };
        logo.SetResourceReference(System.Windows.Shapes.Shape.FillProperty, "TextFillColorPrimaryBrush");
        header.Children.Add(logo);
        header.Children.Add(new TextBlock
        {
            Text = Title,
            FontWeight = FontWeights.SemiBold,
            FontSize = 16
        });
        panel.Children.Add(header);
        panel.Children.Add(helpText = new TextBlock
        {
            Style = (Style)Application.Current.FindResource("Muted"),
            Margin = new Thickness(0, 6, 0, 10)
        });
        panel.Children.Add(tokenBox = new PasswordBox { MaxLength = 16384 });
        panel.Children.Add(rememberBox = new CheckBox { Margin = new Thickness(0, 6, 0, 0) });
        connectButton = new Wpf.Ui.Controls.Button { Margin = new Thickness(0, 8, 0, 0) };
        connectButton.Click += ConnectClick;
        panel.Children.Add(connectButton);
        card.Child = panel;
        return card;
    }

    public override void UpdateAccountView(bool russian, bool demoMode)
    {
        this.russian = russian;
        if (helpText == null || tokenBox == null || rememberBox == null || connectButton == null) return;
        bool connected = !string.IsNullOrWhiteSpace(token);
        if (demoMode)
        {
            tokenBox.Visibility = rememberBox.Visibility = connectButton.Visibility = Visibility.Collapsed;
            helpText.Text = T(russian, "Account connections are disabled in demo mode.", "В деморежиме подключение аккаунтов отключено.");
            return;
        }
        helpText.Text = fromEnvironment
            ? T(russian, "Using CURSOR_USAGE_TOKEN. Disconnecting lasts until restart.",
                "Задан CURSOR_USAGE_TOKEN. Отключение действует до перезапуска.")
            : stored ? T(russian, "Saved for your Windows account. Disconnect to remove the token.",
                "Токен сохранён для вашей учётной записи Windows. Отключите Cursor, чтобы удалить его.")
            : connected ? T(russian, "Token in use for this session.", "Токен действует в этом сеансе.")
            : T(russian, "Enter a Cursor access token, not your password. AI Usage sends it only to api2.cursor.sh.",
                "Введите токен доступа Cursor. Пароль не подходит. Токен отправляется только на api2.cursor.sh.");
        tokenBox.Visibility = rememberBox.Visibility = connected ? Visibility.Collapsed : Visibility.Visible;
        connectButton.Visibility = Visibility.Visible;
        connectButton.Content = connected ? T(russian, "Disconnect", "Отключить") : T(russian, "Connect", "Подключить");
        rememberBox.Content = T(russian, "Remember on this PC", "Запомнить на этом компьютере");
        System.Windows.Automation.AutomationProperties.SetName(tokenBox, T(russian, "Cursor access token", "Токен доступа Cursor"));
    }

    private void ConnectClick(object sender, RoutedEventArgs e)
    {
        if (demo || host == null || tokenBox == null || rememberBox == null || connectButton == null) return;
        if (string.IsNullOrWhiteSpace(token) && string.IsNullOrWhiteSpace(tokenBox.Password))
        {
            tokenBox.Focus();
            return;
        }
        if (stored && !WindowsIntegration.StoreToken(null))
        {
            MessageBox.Show(T(russian, "Could not delete the saved token.", "Не удалось удалить токен."), "AI Usage");
            return;
        }
        rememberOnSuccess = string.IsNullOrWhiteSpace(token) && rememberBox.IsChecked == true;
        rememberBox.IsChecked = false;
        stored = storageFailed = fromEnvironment = false;
        token = string.IsNullOrWhiteSpace(token) ? tokenBox.Password.Trim() : null;
        tokenBox.Clear();
        Reset(token == null ? Status.Disconnected : Status.Loading);
        UpdateAccountView(russian, false);
        host.ProviderChanged(Id);
        host.ShowOverview();
        host.RefreshRequested();
    }

    public override void FocusAccountView()
    {
        if (tokenBox?.IsVisible == true) tokenBox.Focus();
        else connectButton?.Focus();
    }

    public override void ClearSensitiveInput() => tokenBox?.Clear();
}