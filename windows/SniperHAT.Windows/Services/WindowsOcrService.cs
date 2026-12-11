using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using Windows.Globalization;
using Windows.Graphics.Imaging;
using Windows.Media.Ocr;

namespace SniperHAT.Windows.Services;

public sealed class WindowsOcrService
{
    public static IReadOnlyList<string> AvailableLanguages() =>
        OcrEngine.AvailableRecognizerLanguages.Select(l => l.LanguageTag).ToList();

    public async Task<(string RawText, List<OcrWordBox> Words)> RecognizeAsync(Bitmap bitmap, string languageTag)
    {
        OcrEngine? engine = null;
        if (!string.IsNullOrWhiteSpace(languageTag))
        {
            var lang = new Language(languageTag);
            if (OcrEngine.IsLanguageSupported(lang))
            {
                engine = OcrEngine.TryCreateFromLanguage(lang);
            }
        }
        engine ??= OcrEngine.TryCreateFromUserProfileLanguages();
        if (engine == null)
        {
            throw new InvalidOperationException("No Windows OCR language pack is available on this PC.");
        }

        OcrResult result = await RecognizeBitmapAsync(engine, bitmap);
        var words = ExtractWords(result);

        // Fallback: pad + 2x high-quality bicubic upscale for small, tight, or low-resolution captures
        if (words.Count == 0)
        {
            using var enhanced = CreatePaddedUpscaledBitmap(bitmap);
            OcrResult fallbackResult = await RecognizeBitmapAsync(engine, enhanced);
            var fallbackWords = ExtractWords(fallbackResult);
            if (fallbackWords.Count > 0)
            {
                return (fallbackResult.Text ?? string.Empty, fallbackWords);
            }
        }

        return (result.Text ?? string.Empty, words);
    }

    private static async Task<OcrResult> RecognizeBitmapAsync(OcrEngine engine, Bitmap bitmap)
    {
        using var ms = new MemoryStream();
        bitmap.Save(ms, ImageFormat.Png);
        ms.Position = 0;

        var decoder = await BitmapDecoder.CreateAsync(ms.AsRandomAccessStream());
        using SoftwareBitmap softwareBitmap = await decoder.GetSoftwareBitmapAsync(
            BitmapPixelFormat.Bgra8,
            BitmapAlphaMode.Premultiplied);

        return await engine.RecognizeAsync(softwareBitmap);
    }

    private static List<OcrWordBox> ExtractWords(OcrResult result)
    {
        var words = new List<OcrWordBox>();
        foreach (var line in result.Lines)
        {
            foreach (var word in line.Words)
            {
                var r = word.BoundingRect;
                words.Add(new OcrWordBox(word.Text, r.X, r.Y, r.Width, r.Height));
            }
        }
        return words;
    }

    private static Bitmap CreatePaddedUpscaledBitmap(Bitmap source)
    {
        int scale = (source.Width < 900 && source.Height < 600) ? 2 : 1;
        const int padding = 32;
        int targetW = source.Width * scale + padding * 2;
        int targetH = source.Height * scale + padding * 2;

        var dest = new Bitmap(targetW, targetH, PixelFormat.Format32bppArgb);
        using var g = Graphics.FromImage(dest);
        g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
        g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.HighQuality;
        g.Clear(Color.Black);
        g.DrawImage(source, new Rectangle(padding, padding, source.Width * scale, source.Height * scale));
        return dest;
    }
}
