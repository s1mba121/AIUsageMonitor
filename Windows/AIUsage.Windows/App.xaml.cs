using Microsoft.Win32;
using Wpf.Ui.Appearance;

namespace AIUsage.Desktop;

public partial class App : Application
{
    private Mutex? mutex;
    private MainWindow? main;
    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        bool smoke = e.Args.Contains("--smoke-test");
        bool demo = smoke || e.Args.Contains("--demo");
        mutex = new Mutex(true, demo ? @"Local\AIUsage.Demo" : @"Local\AIUsage", out bool created);
        if (!created)
        {
            MessageBox.Show(System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "ru"
                ? "AI Usage уже работает. Нажмите значок в трее." : "AI Usage is running. Click the tray icon.", "AI Usage");
            Shutdown();
            return;
        }
        var light = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
            "AppsUseLightTheme", 1);
        ApplicationThemeManager.Apply(light is 0 ? ApplicationTheme.Dark : ApplicationTheme.Light);
        main = new MainWindow(demo, smoke);
        MainWindow = main;
        main.Show();
        if (smoke)
        {
            main.UpdateLayout();
            TaskbarSurface.VerifyDemo();
            Dispatcher.InvokeAsync(() => Shutdown());
        }
    }

    protected override void OnExit(ExitEventArgs e)
    {
        main?.Dispose();
        mutex?.Dispose();
        base.OnExit(e);
    }
}
