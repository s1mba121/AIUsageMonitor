using System.ComponentModel;
using System.Diagnostics;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Windows.Threading;

namespace AIUsage.Desktop;

public partial class MainWindow
{
    private readonly DispatcherTimer updateTimer = new() { Interval = TimeSpan.FromHours(6) };
    private readonly HttpClient updates = new() { Timeout = TimeSpan.FromSeconds(30) };
    private WindowsRelease? available;
    private bool checking, installing;
    private string UpdateDirectory => Path.Combine(Environment.GetFolderPath(
        Environment.SpecialFolder.LocalApplicationData), "AI Usage", "Updates");

    private void StartUpdates()
    {
        if (demo || !File.Exists(Path.Combine(AppContext.BaseDirectory, "unins000.exe"))) return;
        try
        {
            if (Directory.Exists(UpdateDirectory))
                foreach (var old in Directory.EnumerateFiles(UpdateDirectory, "Setup-*.exe"))
                    if (File.GetLastWriteTimeUtc(old) < DateTime.UtcNow.AddDays(-1)) File.Delete(old);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { }
        updateTimer.Tick += async (_, _) => await CheckUpdates();
        updateTimer.Start();
        _ = CheckUpdates();
    }

    private async Task CheckUpdates()
    {
        if (checking || installing || disposed) return;
        checking = true;
        try
        {
            var current = Version.Parse(typeof(App).Assembly.GetName().Version!.ToString(3));
            var arch = RuntimeInformation.ProcessArchitecture == Architecture.Arm64 ? "arm64" : "x64";
            var release = await WindowsRelease.CheckAsync(updates, current, arch, lifetime.Token);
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
        if (installing || available == null) return;
        installing = true;
        InstallUpdate.IsEnabled = false;
        LocalizeUpdate();
        var file = Path.Combine(UpdateDirectory, $"Setup-{Guid.NewGuid():N}.exe");
        try
        {
            Directory.CreateDirectory(UpdateDirectory);
            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(lifetime.Token);
            timeout.CancelAfter(TimeSpan.FromMinutes(10));
            await available.DownloadAsync(updates, file, timeout.Token);
            if (disposed) return;
            var launch = new ProcessStartInfo(file, "/SILENT /NORESTART /RESTARTAPP=1") { UseShellExecute = false };
            launch.Environment.Remove("CURSOR_USAGE_TOKEN");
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
