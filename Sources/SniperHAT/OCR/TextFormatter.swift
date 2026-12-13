import CoreGraphics
import Foundation

struct FormattedOCRResult: Sendable {
    let text: String
    let layout: OCRContentLayout
    let uncertainBlockCount: Int
}

enum TextFormatter {
    static func format(
        result: OCRResult,
        ignoreLineBreaks: Bool,
        tableMode: TableDetectionMode
    ) -> String {
        formatWithLayout(result: result, ignoreLineBreaks: ignoreLineBreaks, tableMode: tableMode).text
    }

    static func formatWithLayout(
        result: OCRResult,
        ignoreLineBreaks: Bool,
        tableMode: TableDetectionMode
    ) -> FormattedOCRResult {
        let blocks = result.blocks
        let uncertainCount = blocks.filter { $0.confidence < 0.50 }.count

        guard !blocks.isEmpty else {
            return FormattedOCRResult(
                text: formatPlainString(result.rawText, ignoreLineBreaks: ignoreLineBreaks),
                layout: .prose,
                uncertainBlockCount: uncertainCount
            )
        }

        switch tableMode {
        case .off, .plainText:
            if let columnText = formatMultiColumnProseIfDetected(blocks: blocks, ignoreLineBreaks: ignoreLineBreaks) {
                return FormattedOCRResult(text: columnText, layout: .multiColumn, uncertainBlockCount: uncertainCount)
            }
            let layout: OCRContentLayout = looksLikeDiagramOrChart(blocks: blocks) ? .diagramOrChart : .prose
            return FormattedOCRResult(
                text: formatProse(blocks: blocks, ignoreLineBreaks: ignoreLineBreaks),
                layout: layout,
                uncertainBlockCount: uncertainCount
            )

        case .tabSeparated:
            return FormattedOCRResult(
                text: formatAsTable(blocks: blocks),
                layout: .table,
                uncertainBlockCount: uncertainCount
            )

        case .automatic:
            if looksLikeTable(blocks: blocks) {
                return FormattedOCRResult(
                    text: formatAsTable(blocks: blocks),
                    layout: .table,
                    uncertainBlockCount: uncertainCount
                )
            }
            if let columnText = formatMultiColumnProseIfDetected(blocks: blocks, ignoreLineBreaks: ignoreLineBreaks) {
                return FormattedOCRResult(text: columnText, layout: .multiColumn, uncertainBlockCount: uncertainCount)
            }
            if looksLikeDiagramOrChart(blocks: blocks) {
                return FormattedOCRResult(
                    text: formatDiagramLabels(blocks: blocks),
                    layout: .diagramOrChart,
                    uncertainBlockCount: uncertainCount
                )
            }
            return FormattedOCRResult(
                text: formatProse(blocks: blocks, ignoreLineBreaks: ignoreLineBreaks),
                layout: .prose,
                uncertainBlockCount: uncertainCount
            )
        }
    }

    static func formatPlainString(_ text: String, ignoreLineBreaks: Bool) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ignoreLineBreaks, !trimmed.isEmpty else { return trimmed }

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

    // MARK: - Row Grouping

    private static func groupIntoRows(_ blocks: [OCRTextBlock]) -> [[OCRTextBlock]] {
        let sorted = blocks.sorted { lhs, rhs in
            if lhs.boundingBox.midY != rhs.boundingBox.midY {
                return lhs.boundingBox.midY > rhs.boundingBox.midY
            }
            return lhs.boundingBox.minX < rhs.boundingBox.minX
        }
        var rows: [[OCRTextBlock]] = []

        for block in sorted {
            if let matchIndex = rows.lastIndex(where: { row in
                row.contains { anchor in
                    isSameVisualLine(anchor.boundingBox, block.boundingBox)
                }
            }) {
                rows[matchIndex].append(block)
            } else {
                rows.append([block])
            }
        }

        return rows
            .map { row in row.sorted { $0.boundingBox.minX < $1.boundingBox.minX } }
            .sorted { lhs, rhs in
                let lhsY = lhs.map(\.boundingBox.midY).reduce(0, +) / CGFloat(max(lhs.count, 1))
                let rhsY = rhs.map(\.boundingBox.midY).reduce(0, +) / CGFloat(max(rhs.count, 1))
                return lhsY > rhsY
            }
    }

    private static func isSameVisualLine(_ a: CGRect, _ b: CGRect) -> Bool {
        let minHeight = min(a.height, b.height)
        guard minHeight > 0 else { return false }

        let verticalOverlap = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        let hasStrongVerticalOverlap = verticalOverlap >= minHeight * 0.45

        let minWidth = min(a.width, b.width)
        let horizontalOverlap = min(a.maxX, b.maxX) - max(a.minX, b.minX)
        let isHorizontallySeparate = minWidth <= 0 || horizontalOverlap < minWidth * 0.25

        return hasStrongVerticalOverlap && isHorizontallySeparate
    }

    // MARK: - Prose & Lists

    private static func formatProse(blocks: [OCRTextBlock], ignoreLineBreaks: Bool) -> String {
        let rows = groupIntoRows(blocks)
        guard !rows.isEmpty else { return "" }

        if !ignoreLineBreaks {
            return rows
                .map { row in row.map(\.text).joined(separator: " ") }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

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
            } else if startsWithListMarker(lineText) {
                output += "\n" + lineText
            } else {
                output += " " + lineText
            }
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func startsWithListMarker(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let bulletPrefixes = ["• ", "- ", "* ", "◦ ", "▪ ", "– ", "— "]
        if bulletPrefixes.contains(where: { trimmed.hasPrefix($0) }) {
            return true
        }
        // Match numbered/lettered markers like "1. ", "12) ", "(1) "
        if trimmed.range(of: #"^(\(?\d{1,3}[\.\)]|[A-Za-z][\.\)])\s+"#, options: .regularExpression) != nil {
            return true
        }
        return false
    }

    // MARK: - Multi-Column Detection

    private static func formatMultiColumnProseIfDetected(
        blocks: [OCRTextBlock],
        ignoreLineBreaks: Bool
    ) -> String? {
        guard blocks.count >= 4 else { return nil }

        // Find a clean vertical gutter (no block spans across x = splitX)
        let candidateSplits = stride(from: CGFloat(0.25), through: CGFloat(0.75), by: CGFloat(0.02))
        var bestSplit: CGFloat?
        var bestGutterWidth: CGFloat = 0

        for splitX in candidateSplits {
            let crossing = blocks.contains { $0.boundingBox.minX < splitX && $0.boundingBox.maxX > splitX }
            if crossing { continue }

            let leftBlocks = blocks.filter { $0.boundingBox.maxX <= splitX }
            let rightBlocks = blocks.filter { $0.boundingBox.minX >= splitX }
            guard leftBlocks.count >= 2, rightBlocks.count >= 2 else { continue }

            let leftMaxX = leftBlocks.map(\.boundingBox.maxX).max() ?? 0
            let rightMinX = rightBlocks.map(\.boundingBox.minX).min() ?? 1
            let gutter = rightMinX - leftMaxX
            if gutter >= 0.045 && gutter > bestGutterWidth {
                bestGutterWidth = gutter
                bestSplit = splitX
            }
        }

        guard let splitX = bestSplit else { return nil }

        let leftBlocks = blocks.filter { $0.boundingBox.maxX <= splitX }
        let rightBlocks = blocks.filter { $0.boundingBox.minX >= splitX }

        let leftRows = groupIntoRows(leftBlocks)
        let rightRows = groupIntoRows(rightBlocks)

        // Distinguish multi-column prose from a 2-column table/index:
        // Prose columns have multiple words per line on average.
        let leftAvgWords = averageWordsPerRow(leftRows)
        let rightAvgWords = averageWordsPerRow(rightRows)
        guard leftAvgWords >= 2.3 && rightAvgWords >= 2.3 else { return nil }

        let leftText = formatProse(blocks: leftBlocks, ignoreLineBreaks: ignoreLineBreaks)
        let rightText = formatProse(blocks: rightBlocks, ignoreLineBreaks: ignoreLineBreaks)
        guard !leftText.isEmpty && !rightText.isEmpty else { return nil }

        return leftText + "\n\n" + rightText
    }

    private static func averageWordsPerRow(_ rows: [[OCRTextBlock]]) -> Double {
        guard !rows.isEmpty else { return 0 }
        let totalWords = rows.reduce(0) { acc, row in
            let line = row.map(\.text).joined(separator: " ")
            return acc + line.split(whereSeparator: \.isWhitespace).count
        }
        return Double(totalWords) / Double(rows.count)
    }

    // MARK: - Table Detection & Blank-Cell Alignment

    private static func formatAsTable(blocks: [OCRTextBlock]) -> String {
        let rows = groupIntoRows(blocks)
        guard !rows.isEmpty else { return "" }

        let anchors = clusterColumnAnchors(rows: rows)
        guard anchors.count >= 2 else {
            return rows
                .map { row in row.map(\.text).joined(separator: "\t") }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var outputLines: [String] = []
        outputLines.reserveCapacity(rows.count)

        for row in rows {
            var cells = Array(repeating: "", count: anchors.count)
            for block in row {
                let colIndex = nearestColumnIndex(for: block.boundingBox.minX, anchors: anchors)
                if cells[colIndex].isEmpty {
                    cells[colIndex] = block.text
                } else {
                    cells[colIndex] += " " + block.text
                }
            }
            // Trim trailing empty cells only if the entire tail is empty
            while cells.last?.isEmpty == true && cells.count > 1 {
                cells.removeLast()
            }
            outputLines.append(cells.joined(separator: "\t"))
        }

        return outputLines
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func clusterColumnAnchors(rows: [[OCRTextBlock]]) -> [CGFloat] {
        let allMinXs = rows.flatMap { $0.map(\.boundingBox.minX) }.sorted()
        guard !allMinXs.isEmpty else { return [] }

        var clusters: [[CGFloat]] = []
        let clusterThreshold: CGFloat = 0.045

        for x in allMinXs {
            if let last = clusters.indices.last,
               let mean = average(clusters[last]),
               abs(x - mean) <= clusterThreshold {
                clusters[last].append(x)
            } else {
                clusters.append([x])
            }
        }

        return clusters.compactMap { average($0) }
    }

    private static func nearestColumnIndex(for minX: CGFloat, anchors: [CGFloat]) -> Int {
        var bestIdx = 0
        var bestDist = abs(minX - anchors[0])
        for i in 1..<anchors.count {
            let dist = abs(minX - anchors[i])
            if dist < bestDist {
                bestDist = dist
                bestIdx = i
            }
        }
        return bestIdx
    }

    private static func average(_ values: [CGFloat]) -> CGFloat? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / CGFloat(values.count)
    }

    private static func looksLikeTable(blocks: [OCRTextBlock]) -> Bool {
        let rows = groupIntoRows(blocks)
        guard rows.count >= 2 else { return false }

        let multiCellRows = rows.filter { row in
            guard row.count >= 2 else { return false }
            for i in 0..<(row.count - 1) {
                let gap = row[i + 1].boundingBox.minX - row[i].boundingBox.maxX
                if gap > 0.025 {
                    return true
                }
            }
            return false
        }

        guard multiCellRows.count >= 2 else { return false }

        // If this is 2-column long prose (e.g. a magazine article), let multi-column prose handle it
        let anchors = clusterColumnAnchors(rows: rows)
        if anchors.count == 2 {
            let avgWords = averageWordsPerRow(rows)
            if avgWords >= 6.0 {
                return false
            }
        }
        return true
    }

    // MARK: - Diagrams & Charts

    private static func looksLikeDiagramOrChart(blocks: [OCRTextBlock]) -> Bool {
        guard blocks.count >= 4 else { return false }

        let shortLabelCount = blocks.filter { block in
            let words = block.text.split(whereSeparator: \.isWhitespace).count
            return words <= 3
        }.count
        let shortRatio = Double(shortLabelCount) / Double(blocks.count)

        let rows = groupIntoRows(blocks)
        let singleBlockRows = rows.filter { $0.count == 1 }.count
        let scatteredX = Set(blocks.map { Int(round($0.boundingBox.minX * 10)) }).count

        // Diagrams/charts typically have mostly short labels scattered across >= 4 X-positions
        // without forming a regular multi-cell table grid.
        return shortRatio >= 0.70 && scatteredX >= 4 && singleBlockRows >= rows.count / 2
    }

    private static func formatDiagramLabels(blocks: [OCRTextBlock]) -> String {
        let rows = groupIntoRows(blocks)
        return rows
            .map { row in row.map(\.text).joined(separator: "  ") }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
