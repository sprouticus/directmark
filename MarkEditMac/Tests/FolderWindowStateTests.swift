//
//  FolderWindowStateTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import XCTest
@testable import MarkEdit

/// The saved state of a folder window, turned back into files that exist.
final class FolderWindowStateTests: XCTestCase {
  private let root = URL(filePath: "/Users/test/Notes", directoryHint: .isDirectory)

  func testPathsAreStoredRelativeToTheFolder() {
    XCTAssertEqual(FolderWindowState.relativePath(of: root.appending(path: "projects/plan.md"), in: root), "projects/plan.md")
    XCTAssertNil(FolderWindowState.relativePath(of: root, in: root))
    XCTAssertNil(FolderWindowState.relativePath(of: URL(filePath: "/Users/test/Other/a.md"), in: root))
    XCTAssertNil(FolderWindowState.relativePath(of: URL(filePath: "/Users/test/NotesExtra/a.md"), in: root))
  }

  func testPathsThatLeaveTheFolderAreRefused() {
    XCTAssertEqual(FolderWindowState.url(for: "a/b.md", in: root)?.path(percentEncoded: false), "/Users/test/Notes/a/b.md")
    XCTAssertNil(FolderWindowState.url(for: "../secret.md", in: root))
    XCTAssertNil(FolderWindowState.url(for: "a/../../b.md", in: root))
    XCTAssertNil(FolderWindowState.url(for: "/etc/hosts", in: root))
    XCTAssertNil(FolderWindowState.url(for: "", in: root))
  }

  func testMissingFilesAndFoldersAreDropped() {
    var state = FolderWindowState(folderPath: root.path(percentEncoded: false))
    state.expandedFolders = ["projects", "gone"]
    state.currentFile = "projects/plan.md"
    state.backList = ["a.md", "deleted.md", "b.md"]
    state.forwardList = ["deleted.md", "c.md"]

    let existing = Set(["projects", "projects/plan.md", "a.md", "b.md", "c.md"].map { root.appending(path: $0).path(percentEncoded: false) })
    let resolved = state.resolved(in: root) { existing.contains($0.path(percentEncoded: false)) }

    XCTAssertEqual(resolved.expandedFolders.map(\.lastPathComponent), ["projects"])
    XCTAssertEqual(resolved.currentFile?.lastPathComponent, "plan.md")
    XCTAssertEqual(resolved.history.backList.map(\.lastPathComponent), ["a.md", "b.md"])
    XCTAssertEqual(resolved.history.forwardList.map(\.lastPathComponent), ["c.md"])
    XCTAssertEqual(resolved.history.current?.lastPathComponent, "plan.md")
  }

  func testAMissingOpenFileLeavesNoFileOpenButKeepsHistory() {
    var state = FolderWindowState(folderPath: root.path(percentEncoded: false))
    state.currentFile = "deleted.md"
    state.backList = ["a.md"]

    let resolved = state.resolved(in: root) { $0.lastPathComponent == "a.md" }
    XCTAssertNil(resolved.currentFile)
    XCTAssertEqual(resolved.history.backTarget()?.lastPathComponent, "a.md")
  }

  func testStateSurvivesEncoding() throws {
    var state = FolderWindowState(folderBookmark: Data([1, 2, 3]), folderPath: "/Users/test/Notes")
    state.expandedFolders = ["a", "a/b"]
    state.currentFile = "a/b/c.md"
    state.backList = ["x.md"]
    state.forwardList = ["y.md"]
    state.scrollPosition = 1_234
    state.selection = FolderSelection(anchor: 40, head: 52)
    state.sidebarWidth = 310
    state.isSidebarCollapsed = true
    state.viewMode = "Side-by-Side"

    let data = try XCTUnwrap(state.encoded())
    XCTAssertEqual(FolderWindowState.decode(data), state)
  }

  func testStateFromANewerVersionIsIgnored() throws {
    var state = FolderWindowState(folderPath: "/tmp")
    state.version = FolderWindowState.currentVersion + 1
    XCTAssertNil(FolderWindowState.decode(try XCTUnwrap(state.encoded())))
    XCTAssertNil(FolderWindowState.decode(Data("not json".utf8)))
  }

  func testRestoredHistoryKeepsItsOrder() {
    let urls = ["a", "b", "c", "d"].map { root.appending(path: "\($0).md") }
    let history = FolderHistory(backList: [urls[0], urls[1]], current: urls[2], forwardList: [urls[3]])
    XCTAssertEqual(history.backTarget(), urls[1])
    XCTAssertEqual(history.forwardTarget(), urls[3])
    XCTAssertEqual(history.current, urls[2])
  }
}
