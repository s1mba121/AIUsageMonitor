using System.ComponentModel;
using System.Diagnostics;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Windows.Threading;

namespace AIUsage.Desktop;

public partial class MainWindow
{
    private DispatcherTimer? updateTimer;
    private HttpClient? updates;
    private WindowsRelease? available;
    private bool checking, installing;

    private void StartUpdates()
    {
        // Store builds are updated by Microsoft Store and never use the standalone installer updater.
        if (demo || PackagedApp.IsPackaged || !File.Exists(Path.Combine(AppContext.BaseDirectory, "unins000.exe"))) return;
        try
        {
            if (Directory.Exists(AppData.UpdatesDirectory))
                foreach (var old in Directory.EnumerateFiles(AppData.UpdatesDirectory, "Setup-*.exe"))
                    if (File.GetLastWriteTimeUtc(old) < DateTime.UtcNow.AddDays(-1)) File.Delete(old);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { }
        updates = new HttpClient { Timeout = TimeSpan.FromSeconds(30) };
        updateTimer = new DispatcherTimer { Interval = TimeSpan.FromHours(6) };
        updateTimer.Tick += async (_, _) => await CheckUpdates();
        updateTimer.Start();
        _ = CheckUpdates();
    }

    private async Task CheckUpdates()
    {
        var service = updates;
        if (checking || installing || disposed || service == null) return;
        checking = true;
        try
        {
            var current = Version.Parse(typeof(App).Assembly.GetName().Version!.ToString(3));
            var arch = RuntimeInformation.ProcessArchitecture == Architecture.Arm64 ? "arm64" : "x64";
            var release = await WindowsRelease.CheckAsync(service, current, arch, lifetime.Token);
            if (disposed || installing) return;
            bool notify = release != null && release.Version != available?.Version;
            available = release;
            LocalizeUpdate();
            if (notify && !IsVisible)
                tray.ShowBalloonTip(5000, "AI Usage", UpdateLabel.Text, System.Windows.Forms.ToolTipIcon.Info);
        }
        catch (Exception ex) when (ex is HttpRequestException or OperationCanceledException or
            System.Text.Json.JsonException or InvalidDataException or IOException) { }
        finally { checking = false; }
    }

    private void LocalizeUpdate()
    {
        UpdateBanner.Visibility = available == null ? Visibility.Collapsed : Visibility.Visible;
        UpdateLabel.Text = T("AI Usage update available · ", "Доступно обновление AI Usage · ") + available?.Version;
        InstallUpdate.Content = installing ? T("Downloading…", "Загрузка…") : T("Update and restart", "Обновить и перезапустить");
    }

    private async Task InstallAsync()
    {
        var service = updates;
        if (installing || available == null || service == null) return;
        installing = true;
        InstallUpdate.IsEnabled = false;
        LocalizeUpdate();
        var file = Path.Combine(AppData.UpdatesDirectory, $"Setup-{Guid.NewGuid():N}.exe");
        try
        {
            Directory.CreateDirectory(AppData.UpdatesDirectory);
            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(lifetime.Token);
            timeout.CancelAfter(TimeSpan.FromMinutes(10));
            await available.DownloadAsync(service, file, timeout.Token);
            if (disposed) return;
            var launch = new ProcessStartInfo(file, "/SILENT /NORESTART /RESTARTAPP=1") { UseShellExecute = false };
            foreach (var provider in registry.Providers)
                foreach (var name in provider.EnvironmentSecrets) launch.Environment.Remove(name);
            using var setup = Process.Start(launch) ?? throw new IOException();
            Application.Current.Shutdown();
        }
        catch (Exception ex) when (ex is IOException or InvalidDataException or UnauthorizedAccessException or
            OperationCanceledException or Win32Exception or HttpRequestException)
        {
            try { File.Delete(file); }
            catch (Exception error) when (error is IOException or UnauthorizedAccessException) { }
            if (disposed) return;
            installing = false;
            InstallUpdate.IsEnabled = true;
            LocalizeUpdate();
            UpdateLabel.Text = T("Update failed. Try again.", "Не удалось обновить. Повторите попытку.");
        }
    }
}
