//
//  FolderWindowStateFolderTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import XCTest
@testable import MarkEdit

/// Finding the saved folder again on disk.
final class FolderWindowStateFolderTests: XCTestCase {
  private var parent: URL?

  override func setUpWithError() throws {
    try super.setUpWithError()
    let parent = FileManager.default.temporaryDirectory
      .appending(path: "FolderWindowStateFolderTests-\(UUID().uuidString)")
      .resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
    self.parent = parent
  }

  override func tearDownWithError() throws {
    if let parent {
      try? FileManager.default.removeItem(at: parent)
    }

    parent = nil
    try super.tearDownWithError()
  }

  func testAFolderRenamedWhileClosedIsFoundThroughItsBookmark() throws {
    let parent = try XCTUnwrap(parent)
    let folder = parent.appending(path: "Notes")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let state = FolderWindowState(folderBookmark: FolderWindowState.makeBookmark(for: folder), folderPath: folder.path(percentEncoded: false))

    let renamed = parent.appending(path: "Renamed Notes")
    try FileManager.default.moveItem(at: folder, to: renamed)

    let resolved = try XCTUnwrap(state.resolveFolder())
    XCTAssertEqual(FolderPaths.comparablePath(resolved.url), FolderPaths.comparablePath(renamed))
  }

  func testAFolderThatIsGoneResolvesToNothing() throws {
    let parent = try XCTUnwrap(parent)
    let folder = parent.appending(path: "Gone")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let state = FolderWindowState(folderBookmark: FolderWindowState.makeBookmark(for: folder), folderPath: folder.path(percentEncoded: false))

    try FileManager.default.removeItem(at: folder)
    XCTAssertNil(state.resolveFolder())
  }

  func testWithoutABookmarkTheSavedPathIsUsed() throws {
    let parent = try XCTUnwrap(parent)
    let state = FolderWindowState(folderPath: parent.path(percentEncoded: false))
    XCTAssertEqual(state.resolveFolder().map { FolderPaths.comparablePath($0.url) }, FolderPaths.comparablePath(parent))
  }

  func testHomeFolderCheck() {
    XCTAssertTrue(FolderWindowState.isOutsideHomeFolder(URL(filePath: "/Volumes/Backup/Notes")))
    XCTAssertTrue(FolderWindowState.isOutsideHomeFolder(URL(filePath: "/tmp/Notes")))
    XCTAssertFalse(FolderWindowState.isOutsideHomeFolder(URL(filePath: NSHomeDirectoryForUser(NSUserName()) ?? "/Users").appending(path: "Notes")))
  }
}
