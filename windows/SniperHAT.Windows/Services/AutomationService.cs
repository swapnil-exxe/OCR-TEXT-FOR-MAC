using System.Diagnostics;
using System.Text.RegularExpressions;
using Microsoft.Win32;
using SniperHAT.Windows.Models;

namespace SniperHAT.Windows.Services;

public static class AutomationService
{
    private static readonly Regex UrlRegex = new(@"https?://[^\s<>""']+", RegexOptions.Compiled | RegexOptions.IgnoreCase);

    public static void RunPostCapture(string text, AppSettings settings)
    {
        if (settings.OpenUrlsInText)
        {
            var match = UrlRegex.Match(text);
            if (match.Success)
            {
                OpenUrlSafe(match.Value);
            }
        }

        if (!string.IsNullOrWhiteSpace(settings.UrlSchemeTemplate) &&
            settings.UrlSchemeTemplate.Contains("{text}", StringComparison.Ordinal))
        {
            var encoded = Uri.EscapeDataString(text);
            var target = settings.UrlSchemeTemplate.Replace("{text}", encoded, StringComparison.Ordinal);
            OpenUrlSafe(target);
        }
    }

    private static void OpenUrlSafe(string url)
    {
        try
        {
            Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
        }
        catch
        {
            // Ignore invalid/unregistered URI schemes
        }
    }

    public static void SetStartWithWindows(bool enabled)
    {
        const string runKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        using var key = Registry.CurrentUser.OpenSubKey(runKey, writable: true);
        if (key == null) return;

        if (enabled)
        {
            var exePath = Environment.ProcessPath;
            if (!string.IsNullOrEmpty(exePath))
            {
                key.SetValue("SniperHAT", $"\"{exePath}\"");
            }
        }
        else
        {
            key.DeleteValue("SniperHAT", throwOnMissingValue: false);
        }
    }
}
