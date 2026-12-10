using SniperHAT.Windows.Models;

namespace SniperHAT.Windows.Services;

public sealed record OcrWordBox(string Text, double X, double Y, double Width, double Height);

public static class TextFormatter
{
    public static string Format(IReadOnlyList<OcrWordBox> words, string fallbackRawText, bool ignoreLineBreaks, TableDetectionMode tableMode)
    {
        if (words.Count == 0)
        {
            return FormatPlain(fallbackRawText, ignoreLineBreaks);
        }

        var rows = GroupIntoRows(words);
        return tableMode switch
        {
            TableDetectionMode.TabSeparated => FormatTable(rows),
            TableDetectionMode.Automatic when LooksLikeTable(rows) => FormatTable(rows),
            _ => FormatProse(rows, ignoreLineBreaks)
        };
    }

    private static string FormatPlain(string text, bool ignoreLineBreaks)
    {
        var trimmed = (text ?? string.Empty).Trim();
        if (!ignoreLineBreaks || string.IsNullOrEmpty(trimmed)) return trimmed;

        var paragraphs = trimmed.Split(new[] { "\r\n\r\n", "\n\n" }, StringSplitOptions.RemoveEmptyEntries);
        var joined = paragraphs.Select(p =>
            string.Join(" ", p.Split(new[] { "\r\n", "\n" }, StringSplitOptions.RemoveEmptyEntries).Select(l => l.Trim())));
        return string.Join(Environment.NewLine + Environment.NewLine, joined).Trim();
    }

    private static List<List<OcrWordBox>> GroupIntoRows(IReadOnlyList<OcrWordBox> words)
    {
        var sorted = words.OrderBy(w => w.Y + w.Height * 0.5).ToList();
        var rows = new List<List<OcrWordBox>>();

        foreach (var word in sorted)
        {
            double midY = word.Y + word.Height * 0.5;
            if (rows.Count > 0)
            {
                var anchor = rows[^1][0];
                double anchorMidY = anchor.Y + anchor.Height * 0.5;
                double tolerance = Math.Max(Math.Min(anchor.Height, word.Height) * 0.55, 6.0);
                if (Math.Abs(anchorMidY - midY) <= tolerance)
                {
                    rows[^1].Add(word);
                    continue;
                }
            }
            rows.Add(new List<OcrWordBox> { word });
        }

        return rows.Select(r => r.OrderBy(w => w.X).ToList()).ToList();
    }

    private static string FormatProse(List<List<OcrWordBox>> rows, bool ignoreLineBreaks)
    {
        if (rows.Count == 0) return string.Empty;
        if (!ignoreLineBreaks)
        {
            return string.Join(Environment.NewLine, rows.Select(JoinRowWords)).Trim();
        }

        var sb = new System.Text.StringBuilder();
        for (int i = 0; i < rows.Count; i++)
        {
            var line = JoinRowWords(rows[i]);
            if (string.IsNullOrWhiteSpace(line)) continue;
            if (sb.Length == 0)
            {
                sb.Append(line);
                continue;
            }
            double prevBottom = rows[i - 1].Max(w => w.Y + w.Height);
            double currTop = rows[i].Min(w => w.Y);
            double avgH = rows[i].Average(w => w.Height);
            if (currTop - prevBottom > Math.Max(avgH * 0.85, 8.0))
            {
                sb.Append(Environment.NewLine).Append(Environment.NewLine).Append(line);
            }
            else
            {
                sb.Append(' ').Append(line);
            }
        }
        return sb.ToString().Trim();
    }

    private static string JoinRowWords(List<OcrWordBox> row)
    {
        return string.Join(" ", row.Select(w => w.Text.Trim()).Where(t => t.Length > 0));
    }

    private static string FormatTable(List<List<OcrWordBox>> rows)
    {
        var lines = new List<string>(rows.Count);
        foreach (var row in rows)
        {
            if (row.Count == 0) continue;
            var cells = new List<string>();
            var currentCell = row[0].Text;
            for (int i = 1; i < row.Count; i++)
            {
                double gap = row[i].X - (row[i - 1].X + row[i - 1].Width);
                double threshold = Math.Max(row[i - 1].Height * 1.1, 16.0);
                if (gap > threshold)
                {
                    cells.Add(currentCell);
                    currentCell = row[i].Text;
                }
                else
                {
                    currentCell += " " + row[i].Text;
                }
            }
            cells.Add(currentCell);
            lines.Add(string.Join("\t", cells));
        }
        return string.Join(Environment.NewLine, lines).Trim();
    }

    private static bool LooksLikeTable(List<List<OcrWordBox>> rows)
    {
        if (rows.Count < 2) return false;
        int multiColRows = 0;
        foreach (var row in rows)
        {
            if (row.Count < 2) continue;
            for (int i = 0; i < row.Count - 1; i++)
            {
                double gap = row[i + 1].X - (row[i].X + row[i].Width);
                double threshold = Math.Max(row[i].Height * 1.1, 16.0);
                if (gap > threshold)
                {
                    multiColRows++;
                    break;
                }
            }
        }
        return multiColRows >= 2;
    }
}
