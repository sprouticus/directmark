//
//  FolderFilterTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import XCTest
@testable import MarkEdit

final class FolderFilterTests: XCTestCase {
  private let tree: [FolderNode] = [
    folder("Projects", [
      folder("Launch", [file("launch-plan.md"), file("budget.md")]),
      file("Résumé.md"),
    ]),
    folder("Plans", [file("notes.md")]),
    file("Plan.md"),
    file("todo.md"),
  ]

  func testEmptyOrBlankFilterKeepsEverything() {
    XCTAssertEqual(FolderFilter.apply("", to: tree), tree)
    XCTAssertEqual(FolderFilter.apply("   ", to: tree), tree)
    XCTAssertNil(FolderFilter.normalizedQuery(" \n"))
  }

  func testMatchesFileNamesIgnoringCaseAndAccents() {
    XCTAssertEqual(names(FolderFilter.apply("PLAN", to: tree)), ["Projects/Launch/launch-plan.md", "Plan.md"])
    XCTAssertEqual(names(FolderFilter.apply("resume", to: tree)), ["Projects/Résumé.md"])
  }

  func testFolderNamesDontMatchAndEmptyFoldersDrop() {
    // "Plans" is a folder name only; none of its files match
    XCTAssertEqual(names(FolderFilter.apply("plans", to: tree)), [])

    let filtered = FolderFilter.apply("budget", to: tree)
    XCTAssertEqual(filtered.map(\.name), ["Projects"])
    XCTAssertEqual(filtered.first?.children.map(\.name), ["Launch"])
  }

  func testTrimsTheFilterText() {
    XCTAssertEqual(names(FolderFilter.apply("  todo ", to: tree)), ["todo.md"])
  }

  func testFileCountCountsIntoFolders() {
    XCTAssertEqual(FolderFilter.fileCount(tree), 6)
    XCTAssertEqual(FolderFilter.fileCount(FolderFilter.apply("plan", to: tree)), 2)
  }
}

// MARK: - Private

private extension FolderFilterTests {
  func names(_ nodes: [FolderNode], prefix: String = "") -> [String] {
    nodes.flatMap { node in
      node.isFolder ? names(node.children, prefix: prefix + node.name + "/") : [prefix + node.name]
    }
  }
}

private func folder(_ name: String, _ children: [FolderNode]) -> FolderNode {
  FolderNode(url: URL(filePath: "/root/\(name)", directoryHint: .isDirectory), name: name, kind: .folder, children: children)
}

private func file(_ name: String) -> FolderNode {
  FolderNode(url: URL(filePath: "/root/\(name)"), name: name, kind: .file, children: [])
}
