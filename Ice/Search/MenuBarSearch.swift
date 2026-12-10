//
//  MenuBarSearch.swift
//  Ice
//
//  Filtering and ranking for the Quick Search popup.
//

import Foundation

/// Filters and ranks menu bar items for a Quick Search query.
enum MenuBarSearch {
    /// Filters `items` by `query` and orders matches by relevance while preserving Ice's order
    /// for ties. An empty or whitespace-only query returns `items` unchanged.
    static func filter(
        _ items: [SearchableMenuBarItem],
        query: String,
        displayName: (MenuBarItem) -> String
    ) -> [SearchableMenuBarItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return items
        }
        let needle = trimmed.lowercased()
        let scored: [(index: Int, score: Int, item: SearchableMenuBarItem)] = items.enumerated().compactMap { index, entry in
            guard let score = bestScore(for: entry.item, needle: needle, displayName: displayName) else {
                return nil
            }
            return (index, score, entry)
        }
        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score {
                    return lhs.score < rhs.score
                }
                return lhs.index < rhs.index
            }
            .map(\.item)
    }

    private static func bestScore(
        for item: MenuBarItem,
        needle: String,
        displayName: (MenuBarItem) -> String
    ) -> Int? {
        let localized = displayName(item).lowercased()
        let raw = item.name.lowercased()
        var candidates = [matchScore(haystack: localized, needle: needle, baseOffset: 0)]
        if !raw.isEmpty, raw != localized {
            candidates.append(matchScore(haystack: raw, needle: needle, baseOffset: 1))
        }
        if let bundle = item.bundleIdentifier?.lowercased(), bundle.contains(needle) {
            candidates.append(400 + bundle.count)
        }
        return candidates.compactMap { $0 }.min()
    }

    /// Lower score is a better match:
    /// - 0..99: exact or prefix match
    /// - 100..199: word-boundary or substring match
    /// - 200..399: fuzzy subsequence match (penalized by spread / non-word-start)
    private static func matchScore(haystack: String, needle: String, baseOffset: Int) -> Int? {
        guard !haystack.isEmpty else {
            return nil
        }
        if haystack == needle {
            return baseOffset
        }
        if haystack.hasPrefix(needle) {
            return 10 + baseOffset
        }
        if let range = haystack.range(of: needle) {
            let offset = haystack.distance(from: haystack.startIndex, to: range.lowerBound)
            let isWordBoundary = offset > 0 && isSeparator(haystack[haystack.index(before: range.lowerBound)])
            return (isWordBoundary ? 100 : 120) + min(offset, 70) + baseOffset
        }
        if let fuzzyPenalty = fuzzyScore(haystack: haystack, needle: needle) {
            return 200 + min(fuzzyPenalty, 190) + baseOffset
        }
        return nil
    }

    private static func fuzzyScore(haystack: String, needle: String) -> Int? {
        var searchStart = haystack.startIndex
        var firstMatch: String.Index?
        var lastMatch: String.Index?
        var nonBoundaryMatches = 0

        for char in needle {
            guard let found = haystack[searchStart...].firstIndex(of: char) else {
                return nil
            }
            if firstMatch == nil {
                firstMatch = found
            }
            let isStart = found == haystack.startIndex || isSeparator(haystack[haystack.index(before: found)])
            if !isStart {
                nonBoundaryMatches += 1
            }
            lastMatch = found
            searchStart = haystack.index(after: found)
        }

        guard let firstMatch, let lastMatch else {
            return nil
        }
        let span = haystack.distance(from: firstMatch, to: lastMatch)
        return span + nonBoundaryMatches * 4
    }

    private static func isSeparator(_ ch: Character) -> Bool {
        ch.isWhitespace || ch == "-" || ch == "_" || ch == "."
    }
}
