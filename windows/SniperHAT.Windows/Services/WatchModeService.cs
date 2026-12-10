using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Security.Cryptography;
using System.Windows.Threading;

namespace SniperHAT.Windows.Services;

public sealed class WatchModeService
{
    private readonly DispatcherTimer _timer;
    private string? _lastHash;
    private Action<Bitmap>? _onImageDetected;

    public bool IsActive => _timer.IsEnabled;

    public WatchModeService()
    {
        _timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(800) };
        _timer.Tick += (_, _) => PollClipboard();
    }

    public void Start(Action<Bitmap> onImageDetected)
    {
        _onImageDetected = onImageDetected;
        _timer.Start();
    }

    public void Stop()
    {
        _timer.Stop();
        _onImageDetected = null;
    }

    private void PollClipboard()
    {
        try
        {
            if (!System.Windows.Forms.Clipboard.ContainsImage()) return;
            using var img = System.Windows.Forms.Clipboard.GetImage();
            if (img == null) return;

            using var bmp = new Bitmap(img);
            using var ms = new MemoryStream();
            bmp.Save(ms, ImageFormat.Png);
            var hash = Convert.ToHexString(SHA256.HashData(ms.ToArray()));
            if (hash == _lastHash) return;

            _lastHash = hash;
            _onImageDetected?.Invoke(new Bitmap(bmp));
        }
        catch
        {
            // Clipboard may be momentarily locked by another process
        }
    }
}
