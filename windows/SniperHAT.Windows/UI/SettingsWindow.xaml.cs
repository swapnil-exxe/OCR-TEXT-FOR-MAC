using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using SniperHAT.Windows.Models;
using SniperHAT.Windows.Services;

namespace SniperHAT.Windows.UI;

public partial class SettingsWindow : Window
{
    private bool _loading = true;

    public SettingsWindow()
    {
        InitializeComponent();
        LoadValues();
    }

    private void LoadValues()
    {
        _loading = true;
        var s = AppSettings.Current;
        StartWithWindowsCheck.IsChecked = s.StartWithWindows;
        PlaySoundsCheck.IsChecked = s.PlaySounds;
        IgnoreLineBreaksCheck.IsChecked = s.IgnoreLineBreaks;
        OpenUrlsCheck.IsChecked = s.OpenUrlsInText;
        UrlSchemeBox.Text = s.UrlSchemeTemplate;
        HistoryEnabledCheck.IsChecked = s.HistoryEnabled;

        TableModeBox.ItemsSource = Enum.GetValues<TableDetectionMode>();
        TableModeBox.SelectedItem = s.TableMode;

        var langs = WindowsOcrService.AvailableLanguages();
        LanguageBox.ItemsSource = langs;
        LanguageBox.SelectedItem = langs.Contains(s.LanguageTag) ? s.LanguageTag : langs.FirstOrDefault();

        WatchBehaviorBox.ItemsSource = Enum.GetValues<WatchModeBehavior>();
        WatchBehaviorBox.SelectedItem = s.WatchBehavior;

        RefreshHistoryList();
        _loading = false;
    }

    private void OnSettingChanged(object sender, RoutedEventArgs e)
    {
        if (_loading) return;
        var s = AppSettings.Current;
        s.StartWithWindows = StartWithWindowsCheck.IsChecked == true;
        s.PlaySounds = PlaySoundsCheck.IsChecked == true;
        s.IgnoreLineBreaks = IgnoreLineBreaksCheck.IsChecked == true;
        s.OpenUrlsInText = OpenUrlsCheck.IsChecked == true;
        s.UrlSchemeTemplate = UrlSchemeBox.Text ?? string.Empty;
        if (TableModeBox.SelectedItem is TableDetectionMode tm) s.TableMode = tm;
        if (LanguageBox.SelectedItem is string lang) s.LanguageTag = lang;
        if (WatchBehaviorBox.SelectedItem is WatchModeBehavior wb) s.WatchBehavior = wb;
        s.Save();
        AutomationService.SetStartWithWindows(s.StartWithWindows);
    }

    private void OnHistoryToggleChanged(object sender, RoutedEventArgs e)
    {
        if (_loading) return;
        bool enabled = HistoryEnabledCheck.IsChecked == true;
        AppSettings.Current.HistoryEnabled = enabled;
        AppSettings.Current.Save();
        HistoryService.Shared.SetEnabled(enabled);
        RefreshHistoryList();
    }

    private void OnClearHistory(object sender, RoutedEventArgs e)
    {
        HistoryService.Shared.ClearAll();
        RefreshHistoryList();
    }

    private void OnHistoryDoubleClick(object sender, MouseButtonEventArgs e)
    {
        if (HistoryList.SelectedItem is HistoryEntry entry)
        {
            System.Windows.Clipboard.SetText(entry.Text);
            new ToastWindow("Text copied", entry.Text).Show();
        }
    }

    private void RefreshHistoryList()
    {
        HistoryList.ItemsSource = null;
        HistoryList.ItemsSource = HistoryService.Shared.Items.Select(i => i.Text).ToList();
    }

    private void OnOpenRepo(object sender, RoutedEventArgs e)
    {
        Process.Start(new ProcessStartInfo("https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC") { UseShellExecute = true });
    }
}
