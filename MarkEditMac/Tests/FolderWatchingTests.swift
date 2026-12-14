//
//  FolderWatchingTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import XCTest
@testable import MarkEdit

/// Changes made on disk by other apps: new files show up, and held files follow renames, moves and deletes.
@MainActor
final class FolderWatchingTests: XCTestCase {
  private var root: URL?
  private var outside: URL?
  private var controller: FolderWindowController?

  override func setUp() async throws {
    try await super.setUp()

    let folder = try FolderTestSupport.makeFolder("FolderWatchingTests", files: ["a.md", "b.md", "sub/c.md"])
    root = folder
    outside = try FolderTestSupport.makeFolder("FolderWatchingOutside", files: [])

    let controller = FolderWindowController.open(folder: folder)
    self.controller = controller
    await controller.session.reload()
    controller.window?.makeKeyAndOrderFront(nil)
  }

  override func tearDown() async throws {
    if let controller {
      _ = await controller.host.closeAll()
      controller.window?.close()
    }

    for folder in [root, outside].compactMap({ $0 }) {
      try? FileManager.default.removeItem(at: folder)
    }

    controller = nil
    root = nil
    outside = nil
    try await super.tearDown()
  }

  func testAFileMadeOnDiskAppearsWithinASecond() async throws {
    let controller = try XCTUnwrap(controller)
    let newFile = try url("sub/new note.md")

    // Let the watcher settle, so the timing below measures only the new file
    try await Task.sleep(for: .milliseconds(200))
    let start = ContinuousClock.now
    try Data("hello".utf8).write(to: newFile)

    let appeared = await FolderTestSupport.wait { controller.session.node(for: newFile) != nil }
    let elapsed = start.duration(to: .now)
    XCTAssertTrue(appeared)
    XCTAssertLessThan(elapsed, .seconds(1), "Appeared after \(elapsed)")
  }

  func testTheOpenFileRenamedElsewhereStaysOpenWithItsUndo() async throws {
    let controller = try XCTUnwrap(controller)
    try await switchTo(try url("a.md"))
    let editor = try XCTUnwrap(controller.currentEditor)
    try await FolderTestSupport.type(" typed", into: editor)

    // Finder renames with file coordination, as this does
    let renamed = try url("sub/renamed.md")
    try await FolderFileOperations.move(try url("a.md"), to: renamed)

    let followed = await FolderTestSupport.wait { controller.host.current?.url == FolderPaths.normalized(renamed) }
    XCTAssertTrue(followed)
    XCTAssertIdentical(controller.currentEditor, editor, "Same editor, so undo and cursor stay")
    XCTAssertEqual(controller.window?.title, "renamed.md")
    XCTAssertEqual(controller.window?.subtitle, "\(controller.session.folderName)/sub")
    XCTAssertEqual(controller.host.openFiles, [FolderPaths.normalized(renamed)])

    try await FolderTestSupport.undo(in: editor)
    let text = try await FolderTestSupport.text(of: editor)
    XCTAssertFalse(text.contains(" typed"), "Undo still works after the rename")
  }

  func testTheOpenFileRenamedWithoutCoordinationStillFollows() async throws {
    let controller = try XCTUnwrap(controller)
    try await switchTo(try url("a.md"))
    let editor = try XCTUnwrap(controller.currentEditor)

    // Like mv in Terminal, which doesn't tell open documents
    let renamed = try url("plain-rename.md")
    try FileManager.default.moveItem(at: try url("a.md"), to: renamed)

    let followed = await FolderTestSupport.wait { controller.host.current?.url == FolderPaths.normalized(renamed) }
    XCTAssertTrue(followed, "Current: \(controller.host.current?.url.lastPathComponent ?? "none"), subtitle: \(controller.window?.subtitle ?? "")")
    XCTAssertIdentical(controller.currentEditor, editor)
  }

  func testAFileOffScreenMovedOutOfTheFolderCloses() async throws {
    let controller = try XCTUnwrap(controller)
    try await switchTo(try url("a.md"))
    try await switchTo(try url("b.md"))
    XCTAssertEqual(controller.host.openFiles.count, 2)

    let moved = try XCTUnwrap(outside).appending(path: "a.md")
    try await FolderFileOperations.move(try url("a.md"), to: moved)

    let fileB = FolderPaths.normalized(try url("b.md"))
    let closed = await FolderTestSupport.wait { controller.host.openFiles == [fileB] }
    XCTAssertTrue(closed, "Open files: \(controller.host.openFiles)")
    XCTAssertNil(controller.host.history.backTarget(), "Back no longer offers the moved file")
  }

  func testTheFileOnScreenMovedOutStaysUntilTheWindowSwitchesAway() async throws {
    let controller = try XCTUnwrap(controller)
    try await switchTo(try url("a.md"))

    let outside = try XCTUnwrap(outside)
    let moved = outside.appending(path: "a.md")
    try await FolderFileOperations.move(try url("a.md"), to: moved)

    let followed = await FolderTestSupport.wait { controller.host.current?.url == FolderPaths.normalized(moved) }
    XCTAssertTrue(followed, "Still on screen, at its new location")
    XCTAssertEqual(controller.window?.subtitle, "Moved to \(outside.lastPathComponent)")

    try await switchTo(try url("b.md"))
    XCTAssertFalse(controller.host.openFiles.contains(FolderPaths.normalized(moved)), "Closed once off screen")
  }

  func testTheFileOnScreenDeletedKeepsItsText() async throws {
    let controller = try XCTUnwrap(controller)
    try await switchTo(try url("a.md"))
    let editor = try XCTUnwrap(controller.currentEditor)

    try FileManager.default.removeItem(at: try url("a.md"))
    let noticed = await FolderTestSupport.wait { controller.window?.subtitle == FolderStrings.deletedSubtitle }
    XCTAssertTrue(noticed, "Subtitle: \(controller.window?.subtitle ?? "")")
    XCTAssertIdentical(controller.currentEditor, editor)

    let text = try await FolderTestSupport.text(of: editor)
    XCTAssertTrue(text.contains("# a.md"))
  }
}

// MARK: - Private

private extension FolderWatchingTests {
  func url(_ path: String) throws -> URL {
    try XCTUnwrap(root).appending(path: path)
  }

  func switchTo(_ url: URL) async throws {
    let controller = try XCTUnwrap(controller)
    controller.openFile(url, focusEditor: false)
    await controller.host.waitUntilIdle()
    XCTAssertEqual(controller.host.current?.url, FolderPaths.normalized(url))
  }
}
