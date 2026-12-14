//
//  FolderScannerTests.swift
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import XCTest
@testable import MarkEdit

final class FolderScannerTests: XCTestCase {
  private var root: URL?

  override func setUpWithError() throws {
    try super.setUpWithError()
    let folder = FileManager.default.temporaryDirectory.appending(path: "FolderScannerTests-\(UUID().uuidString)")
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

  func testListsOnlyMarkdownExtensionsInAnyCase() throws {
    try makeFiles([
      "a.md", "b.markdown", "c.mdown", "README.MD", "Notes.Markdown",
      "plain.txt", "image.png", "script.js", "noextension", "md",
    ])

    let result = try scan()
    XCTAssertEqual(names(result.root), ["a.md", "b.markdown", "c.mdown", "Notes.Markdown", "README.MD"])
    XCTAssertEqual(result.fileCount, 5)
    XCTAssertFalse(result.isTruncated)
  }

  func testFoldersComeFirstThenFilesInFinderOrder() throws {
    try makeFiles([
      "zeta.md", "Alpha.md", "note 10.md", "note 2.md",
      "beta/one.md", "Apple/two.md", "folder 10/x.md", "folder 2/y.md",
    ])

    let result = try scan()
    XCTAssertEqual(names(result.root), [
      "Apple", "beta", "folder 2", "folder 10",
      "Alpha.md", "note 2.md", "note 10.md", "zeta.md",
    ])

    XCTAssertTrue(result.root.children.prefix(4).allSatisfy { $0.isFolder })
    XCTAssertTrue(result.root.children.suffix(4).allSatisfy { !$0.isFolder })
  }

  func testEmojiAndAccentedNamesAreListedAndSorted() throws {
    try makeFiles([
      "zèbre.md", "Écrire.md", "eau.md", "école.md", "🎉 Party.md", "apple.md",
      "Ünïcode notes.md", "1 first.md", "🌱 Garden.md",
      "Café ☕️/menu.md", "Ärger/a.md", "🗂 Archive/old.md",
    ])

    let result = try scan()

    // Finder's order: emoji before numbers before letters; accents sort with their base letter
    XCTAssertEqual(names(result.root), [
      "🗂 Archive", "Ärger", "Café ☕️",
      "🌱 Garden.md", "🎉 Party.md", "1 first.md", "apple.md", "eau.md",
      "école.md", "Écrire.md", "Ünïcode notes.md", "zèbre.md",
    ])

    // Names survive unchanged, and their URLs point at the real files
    let party = try XCTUnwrap(result.root.children.first { $0.name == "🎉 Party.md" })
    XCTAssertTrue(FileManager.default.fileExists(atPath: party.url.path(percentEncoded: false)))

    let cafe = try XCTUnwrap(result.root.children.first { $0.name == "Café ☕️" })
    XCTAssertEqual(names(cafe), ["menu.md"])
  }

  func testHidesDotFoldersDotFilesAndNodeModulesAtAnyDepth() throws {
    try makeFiles([
      "visible.md",
      ".hidden/secret.md",
      ".draft.md",
      "node_modules/package/README.md",
      "docs/guide.md",
      "docs/.git/notes.md",
      "docs/node_modules/lib/README.md",
      "docs/deep/Node_Modules/x.md",
    ])

    let result = try scan()
    XCTAssertEqual(names(result.root), ["docs", "visible.md"])

    let docs = try XCTUnwrap(result.root.children.first)
    XCTAssertEqual(names(docs), ["guide.md"])
    XCTAssertEqual(result.fileCount, 2)
  }

  func testHidesFoldersWithoutMarkdownFiles() throws {
    try makeFiles([
      "notes/today.md",
      "assets/logo.png",
      "assets/icons/small.png",
      "mixed/empty/nothing.txt",
      "mixed/kept.md",
    ])

    try FileManager.default.createDirectory(at: url("empty"), withIntermediateDirectories: true)

    let result = try scan()
    XCTAssertEqual(names(result.root), ["mixed", "notes"])

    let mixed = try XCTUnwrap(result.root.children.first)
    XCTAssertEqual(names(mixed), ["kept.md"])
  }

  func testStopsAtFileLimitAndKeepsTheTopOfTheList() throws {
    try makeFiles(["a/1.md", "a/2.md", "b/3.md", "top 1.md", "top 2.md"])

    let result = try scan(fileLimit: 3)
    XCTAssertTrue(result.isTruncated)
    XCTAssertEqual(result.fileCount, 3)
    XCTAssertEqual(names(result.root), ["a", "b"])
    XCTAssertEqual(names(result.root.children[0]), ["1.md", "2.md"])
    XCTAssertEqual(names(result.root.children[1]), ["3.md"])
  }

  func testExactlyAtFileLimitIsNotTruncated() throws {
    try makeFiles(["1.md", "2.md", "3.md"])

    let result = try scan(fileLimit: 3)
    XCTAssertFalse(result.isTruncated)
    XCTAssertEqual(result.fileCount, 3)
  }

  func testDoesNotFollowSymbolicLinksToFolders() throws {
    try makeFiles(["real/note.md"])

    // A link back to the root would loop forever if followed
    let fileManager = FileManager.default
    try fileManager.createSymbolicLink(at: url("real/loop"), withDestinationURL: try XCTUnwrap(root))
    try fileManager.createSymbolicLink(at: url("linked"), withDestinationURL: url("real"))

    let result = try scan()
    XCTAssertEqual(names(result.root), ["real"])
    XCTAssertEqual(names(result.root.children[0]), ["note.md"])
    XCTAssertEqual(result.fileCount, 1)
  }

  func testThrowsWhenTheFolderCannotBeRead() {
    let missing = FileManager.default.temporaryDirectory.appending(path: "missing-\(UUID().uuidString)")
    XCTAssertThrowsError(try FolderScanner.scan(missing))
  }

  func testScansSixHundredFilesInUnderOneSecond() throws {
    var paths: [String] = []
    for folder in 0..<20 {
      for sub in 0..<3 {
        for file in 0..<10 {
          paths.append("Folder \(folder)/Sub \(sub)/Note \(file).md")
        }
      }
    }

    try makeFiles(paths + ["Folder 0/readme.txt", "Folder 1/image.png"])
    XCTAssertEqual(paths.count, 600)

    let start = Date()
    let result = try scan()
    let elapsed = Date().timeIntervalSince(start)

    XCTAssertEqual(result.fileCount, 600)
    XCTAssertFalse(result.isTruncated)
    XCTAssertLessThan(elapsed, 1.0, "Scanning 600 files took \(elapsed) s")
  }
}

// MARK: - Private

private extension FolderScannerTests {
  func url(_ relativePath: String) -> URL {
    guard let root else {
      fatalError("setUp must create the root folder")
    }

    return root.appending(path: relativePath)
  }

  func makeFiles(_ relativePaths: [String]) throws {
    for path in relativePaths {
      let file = url(path)
      try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try "# \(file.lastPathComponent)\n".write(to: file, atomically: true, encoding: .utf8)
    }
  }

  func scan(fileLimit: Int = FolderScanner.defaultFileLimit) throws -> FolderScanResult {
    try FolderScanner.scan(try XCTUnwrap(root), fileLimit: fileLimit)
  }

  func names(_ node: FolderNode) -> [String] {
    node.children.map { $0.name }
  }
}
