using System.Windows;
using System.Windows.Threading;

namespace SniperHAT.Windows.UI;

public partial class ToastWindow : Window
{
    private readonly DispatcherTimer _timer = new();

    public ToastWindow(string title, string? subtitle, double seconds = 2.0)
    {
        InitializeComponent();
        TitleBlock.Text = title;
        SubtitleBlock.Text = subtitle ?? string.Empty;
        SubtitleBlock.Visibility = string.IsNullOrWhiteSpace(subtitle) ? Visibility.Collapsed : Visibility.Visible;

        Loaded += (_, _) =>
        {
            var area = SystemParameters.WorkArea;
            Left = area.Left + (area.Width - ActualWidth) / 2;
            Top = area.Top + 28;
        };

        _timer.Interval = TimeSpan.FromSeconds(seconds);
        _timer.Tick += (_, _) =>
        {
            _timer.Stop();
            Close();
        };
        _timer.Start();
    }
}
