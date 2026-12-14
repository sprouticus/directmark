//
//  FolderWatcherTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import XCTest
@testable import MarkEdit

/// The FSEvents watcher on its own: it reports changes, grouped, and stops when asked.
@MainActor
final class FolderWatcherTests: XCTestCase {
  private var root: URL?

  override func setUp() async throws {
    try await super.setUp()
    root = try FolderTestSupport.makeFolder("FolderWatcherTests", files: ["a.md"])
  }

  override func tearDown() async throws {
    if let root {
      try? FileManager.default.removeItem(at: root)
    }

    root = nil
    try await super.tearDown()
  }

  func testReportsANewFileOnceForABurstOfChanges() async throws {
    let root = try XCTUnwrap(root)
    var calls = 0
    let watcher = FolderWatcher(url: root) {
      calls += 1
    }

    defer { watcher.stop() }
    try await Task.sleep(for: .milliseconds(100))

    for index in 0..<10 {
      try Data("x".utf8).write(to: root.appending(path: "burst \(index).md"))
    }

    let reported = await FolderTestSupport.wait(timeout: .seconds(2)) { calls > 0 }
    XCTAssertTrue(reported, "Real path: \(FolderWatcher.realPath(of: root))")

    try await Task.sleep(for: .milliseconds(700))
    XCTAssertLessThanOrEqual(calls, 2, "Ten quick changes are grouped")
  }

  func testStopsReportingAfterStop() async throws {
    let root = try XCTUnwrap(root)
    var calls = 0
    let watcher = FolderWatcher(url: root) {
      calls += 1
    }

    watcher.stop()
    try Data("x".utf8).write(to: root.appending(path: "later.md"))
    try await Task.sleep(for: .milliseconds(900))
    XCTAssertEqual(calls, 0)
  }
}
