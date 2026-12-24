using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Security.Cryptography;
using System.Windows.Input;
using System.Windows.Threading;
using IsGunlugu.Core;

namespace IsGunlugu;

/// <summary>Talks to GitHub and swaps the exe. The running exe cannot be overwritten but can be renamed, so the new one takes its name.</summary>
public static class UpdateService
{
    private const string ReleasesUrl = "https://api.github.com/repos/Antagonist1/is-gunlugu/releases?per_page=10";

    private static readonly HttpClient Http = Create();

    private static HttpClient Create()
    {
        ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
        var client = new HttpClient { Timeout = TimeSpan.FromMinutes(5) };
        client.DefaultRequestHeaders.UserAgent.ParseAdd("IsGunlugu");
        client.DefaultRequestHeaders.Accept.ParseAdd("application/vnd.github+json");
        return client;
    }

    /// <summary>The exe to replace; the screen check points it at a copy.</summary>
    public static string ExePath { get; set; } = StartupRegistration.ExePath;
    private static string OldPath => ExePath + ".eski";
    private static string NewPath => ExePath + ".yeni";

    public static async Task<UpdateInfo?> FindAsync(Version current)
    {
        var json = await Http.GetStringAsync(ReleasesUrl).ConfigureAwait(true);
        return UpdateCheck.Newest(json, current);
    }

    /// <summary>Downloads next to the exe and checks the hash; the exe itself is not touched yet.</summary>
    public static async Task DownloadAsync(UpdateInfo info)
    {
        var bytes = await Http.GetByteArrayAsync(info.DownloadUrl).ConfigureAwait(true);
        if (bytes.Length < 100_000 || bytes[0] != 'M' || bytes[1] != 'Z') throw new InvalidDataException("İndirilen dosya bir program değil.");

        if (info.Sha256 is not null)
        {
            using var sha = SHA256.Create();
            var hash = BitConverter.ToString(sha.ComputeHash(bytes)).Replace("-", "").ToLowerInvariant();
            if (hash != info.Sha256) throw new InvalidDataException("İndirilen dosya doğrulanamadı.");
        }
        File.WriteAllBytes(NewPath, bytes);
    }

    /// <summary>The downloaded exe takes the running one's name; the old one waits as .eski until the next start.</summary>
    public static void Swap()
    {
        if (File.Exists(OldPath)) File.Delete(OldPath);

        File.Move(ExePath, OldPath);
        try { File.Move(NewPath, ExePath); }
        catch
        {
            File.Move(OldPath, ExePath);
            throw;
        }
    }

    public static void StartNew()
    {
        using var me = Process.GetCurrentProcess();
        Process.Start(new ProcessStartInfo(ExePath, "--guncelleme=" + me.Id) { UseShellExecute = false });
    }

    /// <summary>At start: waits for the old copy to quit when this run is its replacement, then removes the leftovers.</summary>
    public static void AfterStart(IEnumerable<string> args)
    {
        var mark = args.FirstOrDefault(a => a.StartsWith("--guncelleme=", StringComparison.Ordinal));
        if (mark is not null && int.TryParse(mark.Substring("--guncelleme=".Length), out var pid))
        {
            try
            {
                using var old = Process.GetProcessById(pid);
                old.WaitForExit(10_000);
            }
            catch (ArgumentException) { }
        }
    }

    public static void CleanUp()
    {
        // Each on its own: one that cannot go yet must not keep the other.
        foreach (var path in new[] { OldPath, NewPath })
        {
            try { if (File.Exists(path)) File.Delete(path); }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { }
        }
    }
}

public sealed partial class MainViewModel
{
    private enum UpdateState { Idle, Checking, Found, Working, Ready }

    private UpdateState _updateState;
    private UpdateInfo? _update;
    private string _updateStatus = "";
    private string _updateFailure = "";
    private DispatcherTimer? _updateTimer;

    public ICommand CheckUpdateCommand => _checkUpdateCommand ??= new RelayCommand(() => _ = CheckForUpdate(manual: true));
    public ICommand InstallUpdateCommand => _installUpdateCommand ??= new RelayCommand(() => _ = InstallUpdate(restart: true));
    public ICommand RestartForUpdateCommand => _restartForUpdateCommand ??= new RelayCommand(() => UpdateRestart?.Invoke());
    public ICommand DismissUpdateCommand => _dismissUpdateCommand ??= new RelayCommand(() =>
    {
        _updateDismissed = _update?.Text;
        NotifyUpdate();
    });

    private ICommand? _checkUpdateCommand, _installUpdateCommand, _restartForUpdateCommand, _dismissUpdateCommand;
    private string? _updateDismissed;

    /// <summary>The window asks the app to quit and start the new exe.</summary>
    public event Action? UpdateRestart;

    public bool AutoUpdateOn
    {
        get => _settings.AutoUpdate;
        set
        {
            _settings.AutoUpdate = value;
            if (!_pathsFromCommandLine) _settings.Save();
            Notify();
            if (value && _updateState == UpdateState.Found) _ = InstallUpdate(restart: false);
        }
    }

    public bool ShowUpdateBanner => _update is not null && _update.Text != _updateDismissed && _updateState is UpdateState.Found or UpdateState.Working or UpdateState.Ready;

    public string UpdateBannerTitle => _updateState switch
    {
        UpdateState.Working => $"{_update?.Text} indiriliyor",
        UpdateState.Ready => $"{_update?.Text} kuruldu",
        _ => $"Yeni sürüm: {_update?.Text}",
    };

    public string UpdateBannerNote => _updateState switch
    {
        UpdateState.Working => "Bitince yeniden açılacak.",
        UpdateState.Ready => "Yeniden başlatınca geçerli olur.",
        _ => _updateFailure.Length > 0 ? _updateFailure : "Güncelleyince program kendiliğinden yeniden açılır.",
    };

    public string UpdateButtonText => _updateState == UpdateState.Ready ? "Yeniden başlat" : "Güncelle";
    public bool CanUpdateNow => _updateState is UpdateState.Found or UpdateState.Ready;
    public ICommand UpdateButtonCommand => _updateState == UpdateState.Ready ? RestartForUpdateCommand : InstallUpdateCommand;

    /// <summary>Settings › Yardım › Güncellemeler, the line under the name.</summary>
    public string UpdateStatusText => _updateState switch
    {
        UpdateState.Checking => "Denetleniyor…",
        UpdateState.Found => $"{_update?.Text} sürümü çıktı.",
        UpdateState.Working => $"{_update?.Text} indiriliyor…",
        UpdateState.Ready => $"{_update?.Text} kuruldu, yeniden başlatınca geçerli olur.",
        _ => _updateStatus.Length > 0 ? _updateStatus : "Yeni sürüm GitHub'dan denetlenir.",
    };

    public bool IsUpdateBusy => _updateState is UpdateState.Checking or UpdateState.Working;

    private void NotifyUpdate()
    {
        foreach (var name in new[]
        {
            nameof(ShowUpdateBanner), nameof(UpdateBannerTitle), nameof(UpdateBannerNote), nameof(UpdateButtonText), nameof(UpdateButtonCommand),
            nameof(CanUpdateNow), nameof(UpdateStatusText), nameof(IsUpdateBusy),
        }) Notify(name);
    }

    /// <summary>After start: a first look soon, then every hour while the window or tray icon is there.</summary>
    public void StartUpdateChecks()
    {
        if (_pathsFromCommandLine || _updateTimer is not null) return;

        UpdateService.CleanUp();
        _updateTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(8) };
        _updateTimer.Tick += (_, _) =>
        {
            _updateTimer.Interval = TimeSpan.FromHours(1);
            _ = CheckForUpdate(manual: false);
        };
        _updateTimer.Start();
    }

    private async Task CheckForUpdate(bool manual)
    {
        if (_updateState is UpdateState.Checking or UpdateState.Working or UpdateState.Ready) return;

        var wasFound = _updateState == UpdateState.Found;
        if (manual)
        {
            _updateState = UpdateState.Checking;
            NotifyUpdate();
        }
        try
        {
            var current = typeof(MainViewModel).Assembly.GetName().Version;
            var found = await UpdateService.FindAsync(current).ConfigureAwait(true);
            _update = found;
            _updateFailure = "";
            _updateStatus = found is null ? $"Güncelsin: {AppVersion} en yeni sürüm." : "";
            _updateState = found is null ? UpdateState.Idle : UpdateState.Found;
            if (manual) _updateDismissed = null;
            NotifyUpdate();
            if (found is not null && AutoUpdateOn) await InstallUpdate(restart: false).ConfigureAwait(true);
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or System.Runtime.Serialization.SerializationException or IOException)
        {
            // The hourly look stays quiet when there is no connection; only a button press says so.
            _updateState = wasFound ? UpdateState.Found : UpdateState.Idle;
            if (manual) _updateStatus = "Denetlenemedi: bağlantı kurulamadı.";
            NotifyUpdate();
        }
    }

    private async Task InstallUpdate(bool restart)
    {
        if (_update is null || _updateState is UpdateState.Working or UpdateState.Ready) return;

        _updateState = UpdateState.Working;
        _updateFailure = "";
        NotifyUpdate();
        try
        {
            await UpdateService.DownloadAsync(_update).ConfigureAwait(true);
            UpdateService.Swap();
            _updateState = UpdateState.Ready;
            NotifyUpdate();
            if (restart) UpdateRestart?.Invoke();
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or IOException or UnauthorizedAccessException or InvalidDataException)
        {
            _updateState = UpdateState.Found;
            _updateFailure = ex is UnauthorizedAccessException ? "Program klasörüne yazılamadı; yeni sürümü GitHub'dan elle indir." : "Güncelleme başarısız: " + ex.Message;
            NotifyUpdate();
        }
    }
}
