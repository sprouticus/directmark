//
//  FolderHistoryTests.swift
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import XCTest
@testable import MarkEdit

final class FolderHistoryTests: XCTestCase {
  private let fileA = URL(filePath: "/notes/a.md")
  private let fileB = URL(filePath: "/notes/b.md")
  private let fileC = URL(filePath: "/notes/c.md")
  private let fileD = URL(filePath: "/notes/d.md")

  func testStartsEmpty() {
    let history = FolderHistory()
    XCTAssertNil(history.current)
    XCTAssertFalse(history.canGoBack)
    XCTAssertFalse(history.canGoForward)
    XCTAssertNil(history.backTarget())
    XCTAssertNil(history.forwardTarget())
  }

  func testOpeningFilesBuildsBackList() {
    var history = FolderHistory()
    history.record(fileA, move: .open)
    history.record(fileB, move: .open)
    history.record(fileC, move: .open)

    XCTAssertEqual(history.current, fileC)
    XCTAssertEqual(history.backList, [fileA, fileB])
    XCTAssertEqual(history.backTarget(), fileB)
    XCTAssertFalse(history.canGoForward)
  }

  func testBackThenForward() {
    var history = makeHistory([fileA, fileB, fileC])

    history.record(fileB, move: .back)
    XCTAssertEqual(history.current, fileB)
    XCTAssertEqual(history.backList, [fileA])
    XCTAssertEqual(history.forwardList, [fileC])

    history.record(fileA, move: .back)
    XCTAssertEqual(history.current, fileA)
    XCTAssertEqual(history.forwardList, [fileB, fileC])
    XCTAssertFalse(history.canGoBack)

    history.record(fileB, move: .forward)
    XCTAssertEqual(history.current, fileB)
    XCTAssertEqual(history.backList, [fileA])
    XCTAssertEqual(history.forwardList, [fileC])
    XCTAssertEqual(history.forwardTarget(), fileC)
  }

  func testOpeningAfterGoingBackClearsForward() {
    var history = makeHistory([fileA, fileB, fileC])
    history.record(fileB, move: .back)
    history.record(fileD, move: .open)

    XCTAssertEqual(history.backList, [fileA, fileB])
    XCTAssertFalse(history.canGoForward)
  }

  func testReopeningCurrentFileChangesNothing() {
    var history = makeHistory([fileA, fileB])
    let before = history
    history.record(fileB, move: .open)
    XCTAssertEqual(history, before)
  }

  func testRevisitingAFileAddsItAgain() {
    let history = makeHistory([fileA, fileB, fileA])
    XCTAssertEqual(history.backList, [fileA, fileB])
    XCTAssertEqual(history.backTarget(), fileB)
  }

  func testBackSkipsMissingFilesAndDropsThem() {
    var history = makeHistory([fileA, fileB, fileC])
    let target = history.backTarget { $0 != fileB }
    XCTAssertEqual(target, fileA)

    history.record(fileA, move: .back)
    XCTAssertEqual(history.backList, [])
    XCTAssertEqual(history.forwardList, [fileC])
  }

  func testForwardSkipsMissingFilesAndDropsThem() {
    var history = makeHistory([fileA, fileB, fileC])
    history.record(fileB, move: .back)
    history.record(fileA, move: .back)

    let target = history.forwardTarget { $0 != fileB }
    XCTAssertEqual(target, fileC)

    history.record(fileC, move: .forward)
    XCTAssertEqual(history.backList, [fileA])
    XCTAssertEqual(history.forwardList, [])
  }

  func testNoTargetWhenEveryEarlierFileIsMissing() {
    let history = makeHistory([fileA, fileB, fileC])
    XCTAssertNil(history.backTarget { _ in false })
  }

  func testBackToAFileNotInTheListActsLikeOpen() {
    var history = makeHistory([fileA, fileB])
    history.record(fileD, move: .back)
    XCTAssertEqual(history.current, fileD)
    XCTAssertEqual(history.backList, [fileA, fileB])
  }

  func testLimitDropsOldestFiles() {
    var history = FolderHistory(limit: 3)
    let files = (0..<10).map { URL(filePath: "/notes/\($0).md") }
    files.forEach { history.record($0, move: .open) }

    XCTAssertEqual(history.backList, Array(files[6..<9]))
    XCTAssertEqual(history.current, files[9])
  }

  func testRemoveForgetsAFileAndMergesRepeats() {
    var history = makeHistory([fileA, fileB, fileA, fileC])
    history.remove(fileB)
    XCTAssertEqual(history.backList, [fileA])
    XCTAssertEqual(history.current, fileC)
  }
}

// MARK: - Private

private extension FolderHistoryTests {
  func makeHistory(_ urls: [URL]) -> FolderHistory {
    var history = FolderHistory()
    urls.forEach { history.record($0, move: .open) }
    return history
  }
}
