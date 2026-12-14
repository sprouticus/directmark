//
//  FolderFuzzyMatcher.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import Foundation

/**
 Quick Open's matching: the typed letters must appear in order in a file's name or path, not necessarily together.

 Matches in the file name rank above matches only in its folders. Letters at the start of words
 and runs of letters next to each other rank higher, so "mn" finds "meeting-notes.md" before "lemon.md".
 Case and accents are ignored, and so are spaces in what's typed.
 */
enum FolderFuzzyMatcher {
  struct Match: Equatable {
    let score: Int

    /// Where the matched letters are in the text, in UTF-16 units, for highlighting.
    let ranges: [NSRange]
  }

  struct Candidate: Equatable {
    let url: URL
    let name: String

    /// The path inside the folder, such as "projects/launch/plan.md".
    let relativePath: String
  }

  struct Result: Equatable {
    let candidate: Candidate

    /// Matched letters in the name, empty when only the path matched.
    let nameRanges: [NSRange]
    let score: Int
  }

  /// Bonus for a match in the file name rather than only in its folders.
  static let nameBonus = 1_000

  static func match(_ query: String, in text: String) -> Match? {
    let needle = Array(fold(query.filter { !$0.isWhitespace }))
    guard !needle.isEmpty else {
      return Match(score: 0, ranges: [])
    }

    let characters = units(of: text)
    guard characters.count >= needle.count else {
      return nil
    }

    // Try each place the first letter appears and keep the best
    var best: Match?
    for start in characters.indices where characters[start].folded == needle[0] {
      if let match = match(needle, in: characters, from: start), match.score > (best?.score ?? .min) {
        best = match
      }
    }

    return best
  }

  /// Ranks `candidates` for `query`, best first. With an empty query, keeps their order.
  static func rank(_ query: String, candidates: [Candidate]) -> [Result] {
    let results: [Result] = candidates.compactMap { candidate in
      if let match = match(query, in: candidate.name) {
        return Result(candidate: candidate, nameRanges: match.ranges, score: match.score + nameBonus)
      }

      if let match = match(query, in: candidate.relativePath) {
        return Result(candidate: candidate, nameRanges: [], score: match.score)
      }

      return nil
    }

    guard !query.allSatisfy(\.isWhitespace) else {
      return results
    }

    return results.sorted { lhs, rhs in
      if lhs.score != rhs.score {
        return lhs.score > rhs.score
      }

      if lhs.candidate.relativePath.count != rhs.candidate.relativePath.count {
        return lhs.candidate.relativePath.count < rhs.candidate.relativePath.count
      }

      return lhs.candidate.relativePath.localizedStandardCompare(rhs.candidate.relativePath) == .orderedAscending
    }
  }
}

// MARK: - Private

private extension FolderFuzzyMatcher {
  struct Unit {
    let folded: Character
    let range: NSRange
    let isWordStart: Bool
  }

  static func fold(_ text: String) -> String {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
  }

  /// The text's characters, folded, with where each one is and whether it starts a word.
  static func units(of text: String) -> [Unit] {
    var units: [Unit] = []
    var offset = 0
    var previous: Character?

    for character in text {
      let length = String(character).utf16.count
      let isWordStart = previous.map { !$0.isLetter && !$0.isNumber || ($0.isLowercase && character.isUppercase) } ?? true
      let folded = fold(String(character)).first ?? character
      units.append(Unit(folded: folded, range: NSRange(location: offset, length: length), isWordStart: isWordStart))
      offset += length
      previous = character
    }

    return units
  }

  /// Matches `needle` in order from `start`, taking each next letter as early as it appears.
  static func match(_ needle: [Character], in units: [Unit], from start: Int) -> Match? {
    var score = 0
    var ranges: [NSRange] = []
    var index = start
    var last: Int?

    for letter in needle {
      while index < units.count, units[index].folded != letter {
        index += 1
      }

      guard index < units.count else {
        return nil
      }

      let unit = units[index]
      score += 1
      if unit.isWordStart {
        score += 8
      }

      if let last {
        score += last == index - 1 ? 5 : -min(index - last - 1, 5)
      } else {
        score -= min(index, 10) // Earlier is better
      }

      if let previous = ranges.last, NSMaxRange(previous) == unit.range.location {
        ranges[ranges.count - 1] = NSRange(location: previous.location, length: previous.length + unit.range.length)
      } else {
        ranges.append(unit.range)
      }

      last = index
      index += 1
    }

    return Match(score: score, ranges: ranges)
  }
}
