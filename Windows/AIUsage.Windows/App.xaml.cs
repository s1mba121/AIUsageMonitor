using Microsoft.Win32;
using Wpf.Ui.Appearance;

namespace AIUsage.Desktop;

public partial class App : Application
{
    private EventWaitHandle? activate;
    private RegisteredWaitHandle? listener;
    private MainWindow? main;
    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        bool smoke = e.Args.Contains("--smoke-test");
        bool demo = smoke || e.Args.Contains("--demo");
        bool fromBuild = e.Args.Contains("--from-build");
        bool background = !demo && e.Args.Contains("--background");
        if (PackagedApp.IsPackaged && PackagedApp.DataDirectory != null)
        {
            AppData.UseDirectory(PackagedApp.DataDirectory);
            if (!demo) AppData.MigrateFrom(AppData.LegacyDirectory, AppData.Directory);
        }
        if (!smoke)
        {
            activate = new EventWaitHandle(false, EventResetMode.AutoReset,
                demo ? @"Local\AIUsage.Demo.Show" : @"Local\AIUsage.Show", out bool created);
            if (!created)
            {
                if (fromBuild)
                {
                    bool ru = Options.Load(false).Russian;
                    MessageBox.Show(ru
                        ? "Уже запущена другая копия AI Usage. Выберите «Выйти» в трее, затем откройте новый AIUsage.exe."
                        : "AI Usage is already running. Choose Quit from the tray, then open the new AIUsage.exe.",
                        "AI Usage", MessageBoxButton.OK, MessageBoxImage.Information);
                }
                else if (!background) activate.Set();
                Shutdown();
                return;
            }
        }
        main = new MainWindow(demo, smoke);
        MainWindow = main;
        if (activate != null)
            listener = ThreadPool.RegisterWaitForSingleObject(activate,
                (_, _) => Dispatcher.InvokeAsync(main.Reveal), null, Timeout.Infinite, false);
        if (fromBuild) main.ShowAbout();
        if (!background) main.Show();
        main.StartMonitoring();
        SystemEvents.UserPreferenceChanged += PreferenceChanged;
        if (smoke)
        {
            main.UpdateLayout();
            main.VerifyViews();
            TaskbarSurface.VerifyDemo();
            Dispatcher.InvokeAsync(() => Shutdown());
        }
    }

    internal static void ApplyTheme(string? theme)
    {
        var light = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
            "AppsUseLightTheme", 1);
        if (theme != null) light = theme == "dark" ? 0 : 1;
        ApplicationThemeManager.Apply(light is 0 ? ApplicationTheme.Dark : ApplicationTheme.Light);
    }

    private void PreferenceChanged(object sender, UserPreferenceChangedEventArgs e)
    {
        if (e.Category != UserPreferenceCategory.General) return;
        Dispatcher.InvokeAsync(() =>
        {
            main?.ThemeChanged();
        });
    }

    protected override void OnExit(ExitEventArgs e)
    {
        SystemEvents.UserPreferenceChanged -= PreferenceChanged;
        main?.Dispose();
        listener?.Unregister(null);
        activate?.Dispose();
        base.OnExit(e);
    }
}