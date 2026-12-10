using System.Drawing;
using System.IO;
using System.Media;
using System.Windows;
using System.Windows.Forms;
using SniperHAT.Windows.Models;
using SniperHAT.Windows.Services;
using SniperHAT.Windows.UI;

namespace SniperHAT.Windows;

public partial class App : System.Windows.Application
{
    private NotifyIcon? _trayIcon;
    private readonly HotKeyService _hotKeyService = new();
    private readonly WindowsOcrService _ocrService = new();
    private readonly WatchModeService _watchService = new();
    private bool _isCapturing;
    private SettingsWindow? _settingsWindow;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        SetupTrayIcon();
        _hotKeyService.Start(() => Dispatcher.Invoke(() => _ = StartCaptureAsync(multiRegion: false)));
    }

    protected override void OnExit(ExitEventArgs e)
    {
        _watchService.Stop();
        _hotKeyService.Dispose();
        _trayIcon?.Dispose();
        base.OnExit(e);
    }

    private void SetupTrayIcon()
    {
        Icon? icon = null;
        var iconUri = new Uri("pack://application:,,,/Assets/AppIcon.ico");
        var streamInfo = GetResourceStream(iconUri);
        if (streamInfo != null)
        {
            icon = new Icon(streamInfo.Stream);
        }

        _trayIcon = new NotifyIcon
        {
            Icon = icon ?? SystemIcons.Application,
            Visible = true,
            Text = "SniperHAT — Screen & Clipboard OCR"
        };

        var menu = new ContextMenuStrip();
        menu.Items.Add("Capture Text (Ctrl+Shift+S)", null, (_, _) => _ = StartCaptureAsync(false));
        menu.Items.Add("Capture Multiple Regions", null, (_, _) => _ = StartCaptureAsync(true));
        menu.Items.Add("Capture from Clipboard", null, (_, _) => _ = CaptureClipboardAsync());

        var watchItem = new ToolStripMenuItem("Start Watch Mode");
        watchItem.Click += (_, _) =>
        {
            if (_watchService.IsActive)
            {
                _watchService.Stop();
                watchItem.Text = "Start Watch Mode";
                ShowToast("Watch Mode Stopped", "Clipboard monitoring is off.");
            }
            else
            {
                _watchService.Start(bmp => _ = ProcessBitmapAsync(bmp, "Watch Mode"));
                watchItem.Text = "Stop Watch Mode";
                ShowToast("Watch Mode Active", "Monitoring clipboard for images.");
            }
        };
        menu.Items.Add(watchItem);
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Settings…", null, (_, _) => ShowSettings());
        menu.Items.Add("Quit SniperHAT", null, (_, _) => Shutdown());

        _trayIcon.ContextMenuStrip = menu;
        _trayIcon.DoubleClick += (_, _) => _ = StartCaptureAsync(false);
    }

    private async Task StartCaptureAsync(bool multiRegion)
    {
        if (_isCapturing) return;
        _isCapturing = true;
        try
        {
            using var overlay = new SelectionOverlayForm(multiRegion);
            if (overlay.ShowDialog() != DialogResult.OK || overlay.SelectedScreenRegions.Count == 0)
            {
                return;
            }

            var results = new List<string>();
            foreach (var rect in overlay.SelectedScreenRegions)
            {
                using var bmp = ScreenCaptureService.CaptureRegion(rect);
                var (raw, words) = await _ocrService.RecognizeAsync(bmp, AppSettings.Current.LanguageTag);
                var formatted = TextFormatter.Format(
                    words,
                    raw,
                    AppSettings.Current.IgnoreLineBreaks,
                    AppSettings.Current.TableMode);
                if (!string.IsNullOrWhiteSpace(formatted))
                {
                    results.Add(formatted);
                }
            }

            var combined = string.Join(Environment.NewLine + Environment.NewLine, results);
            if (string.IsNullOrWhiteSpace(combined))
            {
                ShowToast("No Text Found", "Try selecting a clearer region.");
                return;
            }

            DeliverText(combined, multiRegion ? "Multi-Region" : "Screen");
        }
        catch (Exception ex)
        {
            ShowToast("Capture Error", ex.Message);
        }
        finally
        {
            _isCapturing = false;
        }
    }

    private async Task CaptureClipboardAsync()
    {
        try
        {
            if (!System.Windows.Forms.Clipboard.ContainsImage())
            {
                ShowToast("No Image on Clipboard", "Copy an image first.");
                return;
            }
            using var img = System.Windows.Forms.Clipboard.GetImage();
            if (img == null) return;
            using var bmp = new Bitmap(img);
            await ProcessBitmapAsync(new Bitmap(bmp), "Clipboard");
        }
        catch (Exception ex)
        {
            ShowToast("Clipboard OCR Error", ex.Message);
        }
    }

    private async Task ProcessBitmapAsync(Bitmap bmp, string source)
    {
        using (bmp)
        {
            var (raw, words) = await _ocrService.RecognizeAsync(bmp, AppSettings.Current.LanguageTag);
            var formatted = TextFormatter.Format(
                words,
                raw,
                AppSettings.Current.IgnoreLineBreaks,
                AppSettings.Current.TableMode);
            if (string.IsNullOrWhiteSpace(formatted))
            {
                ShowToast("No Text Found", "No readable text detected.");
                return;
            }
            DeliverText(formatted, source);
        }
    }

    private void DeliverText(string text, string source)
    {
        System.Windows.Clipboard.SetText(text);
        if (AppSettings.Current.PlaySounds)
        {
            SystemSounds.Asterisk.Play();
        }
        HistoryService.Shared.Record(text, source);
        ShowToast("Text copied", text.ReplaceLineEndings(" "));
        AutomationService.RunPostCapture(text, AppSettings.Current);
    }

    private void ShowSettings()
    {
        if (_settingsWindow == null || !_settingsWindow.IsLoaded)
        {
            _settingsWindow = new SettingsWindow();
        }
        _settingsWindow.Show();
        _settingsWindow.Activate();
    }

    private void ShowToast(string title, string? subtitle)
    {
        new ToastWindow(title, subtitle).Show();
    }
}
