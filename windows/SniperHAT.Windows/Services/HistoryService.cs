using System.IO;
using System.Text.Json;
using SniperHAT.Windows.Models;

namespace SniperHAT.Windows.Services;

public sealed record HistoryEntry(Guid Id, string Text, DateTime Timestamp, string Source);

public sealed class HistoryService
{
    private static readonly string HistoryPath = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
        "SniperHAT",
        "history.json");

    public static HistoryService Shared { get; } = new();

    public List<HistoryEntry> Items { get; private set; } = new();

    private HistoryService()
    {
        if (AppSettings.Current.HistoryEnabled)
        {
            Load();
        }
    }

    public void Record(string text, string source)
    {
        if (!AppSettings.Current.HistoryEnabled) return;
        var trimmed = text.Trim();
        if (string.IsNullOrEmpty(trimmed)) return;
        if (Items.Count > 0 && Items[0].Text == trimmed) return;

        Items.Insert(0, new HistoryEntry(Guid.NewGuid(), trimmed, DateTime.Now, source));
        if (Items.Count > 200)
        {
            Items = Items.Take(200).ToList();
        }
        Save();
    }

    public void ClearAll()
    {
        Items.Clear();
        if (File.Exists(HistoryPath))
        {
            File.Delete(HistoryPath);
        }
    }

    public void SetEnabled(bool enabled)
    {
        if (enabled) Load();
        else ClearAll();
    }

    private void Load()
    {
        try
        {
            if (File.Exists(HistoryPath))
            {
                var json = File.ReadAllText(HistoryPath);
                Items = JsonSerializer.Deserialize<List<HistoryEntry>>(json) ?? new();
            }
        }
        catch
        {
            Items = new();
        }
    }

    private void Save()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(HistoryPath)!);
        var json = JsonSerializer.Serialize(Items, new JsonSerializerOptions { WriteIndented = true });
        File.WriteAllText(HistoryPath, json);
    }
}
