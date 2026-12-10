using System.Drawing;
using System.Drawing.Imaging;

namespace SniperHAT.Windows.Services;

public static class ScreenCaptureService
{
    public static Bitmap CaptureRegion(Rectangle screenRect)
    {
        if (screenRect.Width < 4 || screenRect.Height < 4)
        {
            throw new ArgumentException("Selection is too small.");
        }

        var bitmap = new Bitmap(screenRect.Width, screenRect.Height, PixelFormat.Format32bppArgb);
        using var g = Graphics.FromImage(bitmap);
        g.CopyFromScreen(screenRect.Left, screenRect.Top, 0, 0, screenRect.Size, CopyPixelOperation.SourceCopy);
        return bitmap;
    }
}
