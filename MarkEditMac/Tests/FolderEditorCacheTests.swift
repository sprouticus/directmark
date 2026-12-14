//
//  FolderEditorCacheTests.swift
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import XCTest
@testable import MarkEdit

final class FolderEditorCacheTests: XCTestCase {
  private let files = (0..<8).map { URL(filePath: "/notes/\($0).md") }

  func testDefaultKeepsFiveFiles() {
    XCTAssertEqual(FolderEditorCache().capacity, 5)
  }

  func testNothingClosesUnderCapacity() {
    var cache = FolderEditorCache(capacity: 5)
    files.prefix(5).forEach { cache.use($0) }
    XCTAssertEqual(cache.filesToClose(keeping: []), [])
  }

  func testClosesLeastRecentlyUsedFirst() {
    var cache = FolderEditorCache(capacity: 5)
    files.prefix(7).forEach { cache.use($0) }
    XCTAssertEqual(cache.filesToClose(keeping: []), [files[0], files[1]])
  }

  func testUsingAFileAgainMakesItMostRecent() {
    var cache = FolderEditorCache(capacity: 3)
    [files[0], files[1], files[2], files[0], files[3]].forEach { cache.use($0) }

    XCTAssertEqual(cache.files, [files[1], files[2], files[0], files[3]])
    XCTAssertEqual(cache.filesToClose(keeping: []), [files[1]])
  }

  func testNeverClosesProtectedFiles() {
    var cache = FolderEditorCache(capacity: 2)
    files.prefix(4).forEach { cache.use($0) }

    // The oldest is still saving, so the next oldest goes instead
    XCTAssertEqual(cache.filesToClose(keeping: [files[0], files[3]]), [files[1], files[2]])
  }

  func testRemove() {
    var cache = FolderEditorCache(capacity: 2)
    files.prefix(3).forEach { cache.use($0) }
    cache.remove(files[0])

    XCTAssertFalse(cache.contains(files[0]))
    XCTAssertEqual(cache.filesToClose(keeping: []), [])
  }

  func testCapacityIsAtLeastOne() {
    XCTAssertEqual(FolderEditorCache(capacity: 0).capacity, 1)
  }
}
