using System.IO;
using System.Text.Json;

namespace SniperHAT.Windows.Models;

public enum TableDetectionMode
{
    Automatic,
    TabSeparated,
    PlainText,
    Off
}

public enum WatchModeBehavior
{
    AskFirst,
    CopyAutomatically
}

public sealed class AppSettings
{
    private static readonly string SettingsDir = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
        "SniperHAT");
    private static readonly string SettingsPath = Path.Combine(SettingsDir, "settings.json");

    public static AppSettings Current { get; } = Load();

    public bool IgnoreLineBreaks { get; set; } = false;
    public TableDetectionMode TableMode { get; set; } = TableDetectionMode.Automatic;
    public string LanguageTag { get; set; } = "en-US";
    public bool PlaySounds { get; set; } = true;
    public bool HistoryEnabled { get; set; } = false;
    public WatchModeBehavior WatchBehavior { get; set; } = WatchModeBehavior.AskFirst;
    public bool OpenUrlsInText { get; set; } = false;
    public string UrlSchemeTemplate { get; set; } = string.Empty;
    public bool StartWithWindows { get; set; } = false;

    public void Save()
    {
        Directory.CreateDirectory(SettingsDir);
        var json = JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true });
        File.WriteAllText(SettingsPath, json);
    }

    private static AppSettings Load()
    {
        try
        {
            if (File.Exists(SettingsPath))
            {
                var json = File.ReadAllText(SettingsPath);
                return JsonSerializer.Deserialize<AppSettings>(json) ?? new AppSettings();
            }
        }
        catch
        {
            // Fall back to defaults on corrupted settings
        }
        return new AppSettings();
    }
}
