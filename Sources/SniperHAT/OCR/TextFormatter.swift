import CoreGraphics
import Foundation

enum TextFormatter {
    static func format(
        result: OCRResult,
        ignoreLineBreaks: Bool,
        tableMode: TableDetectionMode
    ) -> String {
        let blocks = result.blocks
        guard !blocks.isEmpty else {
            return formatPlainString(result.rawText, ignoreLineBreaks: ignoreLineBreaks)
        }

        switch tableMode {
        case .off, .plainText:
            return formatProse(blocks: blocks, ignoreLineBreaks: ignoreLineBreaks)
        case .tabSeparated:
            return formatAsTable(blocks: blocks)
        case .automatic:
            if looksLikeTable(blocks: blocks) {
                return formatAsTable(blocks: blocks)
            }
            return formatProse(blocks: blocks, ignoreLineBreaks: ignoreLineBreaks)
        }
    }

    static func formatPlainString(_ text: String, ignoreLineBreaks: Bool) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ignoreLineBreaks, !trimmed.isEmpty else { return trimmed }

        // Preserve double-newline paragraph breaks while joining single line breaks
        let paragraphs = trimmed.components(separatedBy: "\n\n")
        let joinedParagraphs = paragraphs.map { paragraph in
            paragraph
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        }
        return joinedParagraphs
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    // MARK: - Private

    private static func groupIntoRows(_ blocks: [OCRTextBlock]) -> [[OCRTextBlock]] {
        let sorted = blocks.sorted { $0.boundingBox.midY > $1.boundingBox.midY }
        var rows: [[OCRTextBlock]] = []

        for block in sorted {
            if let lastRowIndex = rows.indices.last,
               let anchor = rows[lastRowIndex].first {
                let tolerance = max(min(anchor.boundingBox.height, block.boundingBox.height) * 0.55, 0.01)
                if abs(anchor.boundingBox.midY - block.boundingBox.midY) <= tolerance {
                    rows[lastRowIndex].append(block)
                    continue
                }
            }
            rows.append([block])
        }

        return rows.map { row in
            row.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
        }
    }

    private static func formatProse(blocks: [OCRTextBlock], ignoreLineBreaks: Bool) -> String {
        let rows = groupIntoRows(blocks)
        guard !rows.isEmpty else { return "" }

        if !ignoreLineBreaks {
            return rows
                .map { row in row.map(\.text).joined(separator: " ") }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // When ignoring line breaks, keep paragraph breaks if vertical gap between rows is noticeably larger than line height
        var output = ""
        for (index, row) in rows.enumerated() {
            let lineText = row.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            guard !lineText.isEmpty else { continue }

            if index == 0 {
                output = lineText
                continue
            }

            let prevRow = rows[index - 1]
            let prevMinY = prevRow.map(\.boundingBox.minY).min() ?? 0
            let currMaxY = row.map(\.boundingBox.maxY).max() ?? 0
            let avgHeight = row.map(\.boundingBox.height).reduce(0, +) / CGFloat(max(row.count, 1))
            let verticalGap = prevMinY - currMaxY

            if verticalGap > max(avgHeight * 0.85, 0.025) {
                output += "\n\n" + lineText
            } else {
                output += " " + lineText
            }
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func formatAsTable(blocks: [OCRTextBlock]) -> String {
        let rows = groupIntoRows(blocks)
        return rows
            .map { row in row.map(\.text).joined(separator: "\t") }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func looksLikeTable(blocks: [OCRTextBlock]) -> Bool {
        let rows = groupIntoRows(blocks)
        guard rows.count >= 2 else { return false }
        let multiCellRows = rows.filter { row in
            guard row.count >= 2 else { return false }
            // Check horizontal gaps between adjacent cells in the row
            for i in 0..<(row.count - 1) {
                let gap = row[i + 1].boundingBox.minX - row[i].boundingBox.maxX
                if gap > 0.025 {
                    return true
                }
            }
            return false
        }
        return multiCellRows.count >= 2
    }
}
