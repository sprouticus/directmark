//
//  FolderFuzzyMatcherTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import XCTest
@testable import MarkEdit

final class FolderFuzzyMatcherTests: XCTestCase {
  func testLettersMustAppearInOrder() {
    XCTAssertNotNil(FolderFuzzyMatcher.match("mtng", in: "meeting.md"))
    XCTAssertNil(FolderFuzzyMatcher.match("gtm", in: "meeting.md"))
    XCTAssertNil(FolderFuzzyMatcher.match("meetings", in: "meeting.md"))
  }

  func testIgnoresCaseAccentsAndSpaces() {
    XCTAssertNotNil(FolderFuzzyMatcher.match("RESUME", in: "Résumé.md"))
    XCTAssertNotNil(FolderFuzzyMatcher.match("launch plan", in: "launch-plan.md"))
  }

  func testHighlightsMatchedLettersInRuns() throws {
    let match = try XCTUnwrap(FolderFuzzyMatcher.match("plan", in: "launch-plan.md"))
    XCTAssertEqual(match.ranges, [NSRange(location: 7, length: 4)], "One run, at the start of the word")

    let emoji = try XCTUnwrap(FolderFuzzyMatcher.match("n", in: "🚀 notes.md"))
    XCTAssertEqual(emoji.ranges, [NSRange(location: 3, length: 1)], "Ranges count UTF-16 units, as AppKit does")
  }

  func testWordStartsAndRunsRankHigher() {
    let ranked = FolderFuzzyMatcher.rank("mn", candidates: [
      candidate("lemon.md"),
      candidate("meeting-notes.md"),
    ])

    XCTAssertEqual(ranked.map(\.candidate.name), ["meeting-notes.md", "lemon.md"])
  }

  func testNameMatchesRankAboveFolderMatches() {
    let ranked = FolderFuzzyMatcher.rank("plan", candidates: [
      candidate("budget.md", in: "plans"),
      candidate("plan.md", in: "archive"),
    ])

    XCTAssertEqual(ranked.map(\.candidate.name), ["plan.md", "budget.md"])
    XCTAssertTrue(ranked[1].nameRanges.isEmpty, "Nothing to highlight in a name that didn't match")
  }

  func testEmptyQueryKeepsTheGivenOrder() {
    let candidates = [candidate("z.md"), candidate("a.md"), candidate("m.md")]
    XCTAssertEqual(FolderFuzzyMatcher.rank(" ", candidates: candidates).map(\.candidate.name), ["z.md", "a.md", "m.md"])
  }
}

// MARK: - Private

private extension FolderFuzzyMatcherTests {
  func candidate(_ name: String, in folder: String? = nil) -> FolderFuzzyMatcher.Candidate {
    let relative = folder.map { "\($0)/\(name)" } ?? name
    return FolderFuzzyMatcher.Candidate(url: URL(filePath: "/root/\(relative)"), name: name, relativePath: relative)
  }
}
