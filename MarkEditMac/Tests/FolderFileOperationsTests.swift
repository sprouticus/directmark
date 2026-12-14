//
//  FolderFileOperationsTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import XCTest
@testable import MarkEdit

/// Making, renaming and trashing items on disk, without a window.
final class FolderFileOperationsTests: XCTestCase {
  private var root: URL?

  override func setUpWithError() throws {
    try super.setUpWithError()
    let folder = FileManager.default.temporaryDirectory
      .appending(path: "FolderFileOperationsTests-\(UUID().uuidString)")
      .resolvingSymlinksInPath()

    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    root = folder
  }

  override func tearDownWithError() throws {
    if let root {
      try? FileManager.default.removeItem(at: root)
    }

    root = nil
    try super.tearDownWithError()
  }

  func testNewFilesAndFoldersGetTheNextFreeName() throws {
    let root = try XCTUnwrap(root)
    XCTAssertEqual(try FolderFileOperations.createFile(in: root, pathExtension: "md").lastPathComponent, "Untitled.md")
    XCTAssertEqual(try FolderFileOperations.createFile(in: root, pathExtension: "md").lastPathComponent, "Untitled 2.md")
    XCTAssertEqual(try FolderFileOperations.createFolder(in: root).lastPathComponent, "untitled folder")
    XCTAssertEqual(try FolderFileOperations.createFolder(in: root).lastPathComponent, "untitled folder 2")

    let data = try Data(contentsOf: root.appending(path: "Untitled.md"))
    XCTAssertTrue(data.isEmpty)
  }

  func testRenameChecks() {
    let file = URL(filePath: "/notes/plan.md")
    let check = { FolderFileOperations.checkRename(of: file, isFolder: false, to: $0) }

    XCTAssertEqual(check(""), .unchanged)
    XCTAssertEqual(check("  "), .unchanged)
    XCTAssertEqual(check("plan.md"), .unchanged)
    XCTAssertEqual(check("plan"), .unchanged, "No extension typed keeps the old one, which is the same name")
    XCTAssertEqual(check("launch"), .ready("launch.md"))
    XCTAssertEqual(check(" launch.markdown "), .ready("launch.markdown"))
    XCTAssertEqual(check("Plan.MD"), .ready("Plan.MD"))
    XCTAssertEqual(check("a/b"), .invalid(FolderStrings.renameInvalidCharacters))
    XCTAssertEqual(check("a:b"), .invalid(FolderStrings.renameInvalidCharacters))
    XCTAssertEqual(check(".hidden"), .invalid(FolderStrings.renameHiddenName))
    XCTAssertEqual(
      check("plan.txt"),
      .confirmExtension(typedName: "plan.txt", keptName: "plan.md", newExtension: "txt", oldExtension: "md")
    )

    let folder = URL(filePath: "/notes/drafts", directoryHint: .isDirectory)
    XCTAssertEqual(FolderFileOperations.checkRename(of: folder, isFolder: true, to: "final.v2"), .ready("final.v2"))
  }

  func testMoveRefusesToReplaceButAllowsACaseChange() async throws {
    let root = try XCTUnwrap(root)
    let first = root.appending(path: "first.md")
    let second = root.appending(path: "second.md")
    try Data("1".utf8).write(to: first)
    try Data("2".utf8).write(to: second)

    do {
      try await FolderFileOperations.move(first, to: second)
      XCTFail("Moving onto an existing file must fail")
    } catch {
      XCTAssertEqual((error as? CocoaError)?.code, .fileWriteFileExists)
    }

    XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "2", "Nothing was replaced")

    let upper = root.appending(path: "First.md")
    try await FolderFileOperations.move(first, to: upper)
    let names = try FileManager.default.contentsOfDirectory(atPath: root.path(percentEncoded: false))
    XCTAssertTrue(names.contains("First.md"))
    XCTAssertFalse(names.contains("first.md"))
  }

  func testTrashAndItemCount() async throws {
    let root = try XCTUnwrap(root)
    let folder = root.appending(path: "box", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder.appending(path: "inner"), withIntermediateDirectories: true)
    for name in ["a.md", "b.png", ".hidden", "inner/c.pdf"] {
      try Data().write(to: folder.appending(path: name))
    }

    XCTAssertEqual(FolderFileOperations.itemCount(in: folder), 5, "a.md, b.png, .hidden, inner and inner/c.pdf")

    let empty = root.appending(path: "empty", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: false)
    XCTAssertEqual(FolderFileOperations.itemCount(in: empty), 0)

    let trashed = try await FolderFileOperations.trash(folder)
    XCTAssertFalse(FolderPaths.fileExists(folder))
    let inTrash = try XCTUnwrap(trashed)
    XCTAssertTrue(FolderPaths.fileExists(inTrash))
    try FileManager.default.removeItem(at: inTrash)
  }

  func testTrashFolderWording() {
    XCTAssertNil(FolderStrings.trashFolderMessage(total: 0, hidden: 0))
    XCTAssertEqual(FolderStrings.trashFolderMessage(total: 1, hidden: 0), "It contains 1 item.")
    XCTAssertEqual(
      FolderStrings.trashFolderMessage(total: 12, hidden: 3),
      "It contains 12 items, including 3 that aren’t shown in the sidebar."
    )
    XCTAssertEqual(
      FolderStrings.trashFolderMessage(total: 2, hidden: 1),
      "It contains 2 items, including 1 that isn’t shown in the sidebar."
    )
  }
}
