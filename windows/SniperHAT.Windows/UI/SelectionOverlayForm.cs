using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace SniperHAT.Windows.UI;

public sealed class SelectionOverlayForm : Form
{
    private readonly bool _multiRegion;
    private readonly List<Rectangle> _regions = new();
    private Point? _dragStart;
    private Rectangle? _currentRect;
    private Rectangle _virtualBounds;

    public IReadOnlyList<Rectangle> SelectedScreenRegions => _regions;

    public SelectionOverlayForm(bool multiRegion)
    {
        _multiRegion = multiRegion;
        _virtualBounds = SystemInformation.VirtualScreen;

        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        Bounds = _virtualBounds;
        TopMost = true;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        Cursor = Cursors.Cross;
        BackColor = Color.Black;
        Opacity = 0.35;
        KeyPreview = true;
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        if (e.KeyCode == Keys.Escape)
        {
            _regions.Clear();
            DialogResult = DialogResult.Cancel;
            Close();
            return;
        }
        if (_multiRegion && e.KeyCode == Keys.Enter && _regions.Count > 0)
        {
            DialogResult = DialogResult.OK;
            Close();
            return;
        }
        if (_multiRegion && (e.KeyCode == Keys.Back || (e.Control && e.KeyCode == Keys.Z)) && _regions.Count > 0)
        {
            _regions.RemoveAt(_regions.Count - 1);
            Invalidate();
            return;
        }
        base.OnKeyDown(e);
    }

    protected override void OnMouseDown(MouseEventArgs e)
    {
        if (e.Button != MouseButtons.Left) return;
        _dragStart = e.Location;
        _currentRect = new Rectangle(e.Location, Size.Empty);
        Invalidate();
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        if (_dragStart is not Point start) return;
        _currentRect = new Rectangle(
            Math.Min(start.X, e.X),
            Math.Min(start.Y, e.Y),
            Math.Abs(e.X - start.X),
            Math.Abs(e.Y - start.Y));
        Invalidate();
    }

    protected override void OnMouseUp(MouseEventArgs e)
    {
        if (_dragStart == null || _currentRect is not Rectangle rect) return;
        _dragStart = null;
        _currentRect = null;

        if (rect.Width < 4 || rect.Height < 4)
        {
            Invalidate();
            return;
        }

        var screenRect = new Rectangle(
            rect.X + _virtualBounds.Left,
            rect.Y + _virtualBounds.Top,
            rect.Width,
            rect.Height);

        _regions.Add(screenRect);
        if (!_multiRegion)
        {
            DialogResult = DialogResult.OK;
            Close();
        }
        else
        {
            Invalidate();
        }
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;

        using var accentPen = new Pen(Color.FromArgb(255, 56, 198, 248), 2f);
        using var font = new Font("Segoe UI", 9.5f, FontStyle.Bold);

        for (int i = 0; i < _regions.Count; i++)
        {
            var r = new Rectangle(
                _regions[i].X - _virtualBounds.Left,
                _regions[i].Y - _virtualBounds.Top,
                _regions[i].Width,
                _regions[i].Height);
            using var fill = new SolidBrush(Color.FromArgb(45, 56, 198, 248));
            g.FillRectangle(fill, r);
            g.DrawRectangle(accentPen, r);
            g.DrawString($"{i + 1}", font, Brushes.White, r.X + 6, r.Y + 4);
        }

        if (_currentRect is Rectangle active && active.Width > 2 && active.Height > 2)
        {
            using var fill = new SolidBrush(Color.FromArgb(40, 255, 255, 255));
            g.FillRectangle(fill, active);
            g.DrawRectangle(accentPen, active);
            var label = $"{active.Width} × {active.Height}";
            g.DrawString(label, font, Brushes.White, active.X, Math.Max(4, active.Y - 22));
        }

        if (_multiRegion)
        {
            var hint = _regions.Count == 0
                ? "Drag to select regions • Enter to finish • Esc to cancel"
                : $"{_regions.Count} region(s) selected • Enter to copy • Backspace to undo • Esc to cancel";
            g.DrawString(hint, font, Brushes.White, 24, 24);
        }
    }
}
