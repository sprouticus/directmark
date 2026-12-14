//
//  FolderSidebarWidthTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import XCTest
@testable import MarkEdit

/// The sidebar width new windows open with, and how a dragged width is remembered.
@MainActor
final class FolderSidebarWidthTests: XCTestCase {
  private var roots: [URL] = []
  private var controllers: [FolderWindowController] = []

  override func setUp() async throws {
    try await super.setUp()
    FolderPreferences.sidebarWidth = FolderPreferences.defaultSidebarWidth
  }

  override func tearDown() async throws {
    for controller in controllers {
      _ = await controller.host.closeAll()
      controller.window?.close()
    }

    roots.forEach { try? FileManager.default.removeItem(at: $0) }
    controllers = []
    roots = []
    FolderPreferences.sidebarWidth = FolderPreferences.defaultSidebarWidth
    try await super.tearDown()
  }

  func testWidthsAreKeptWithinLimits() {
    XCTAssertEqual(FolderPreferences.clampedSidebarWidth(100), 180)
    XCTAssertEqual(FolderPreferences.clampedSidebarWidth(900), 420)
    XCTAssertEqual(FolderPreferences.clampedSidebarWidth(300.4), 300)
    XCTAssertEqual(FolderPreferences.clampedSidebarWidth(.nan), 248)
    XCTAssertEqual(FolderPreferences.clampedSidebarWidth(-5), 248)
  }

  func testNewWindowsStartAtTheDefaultWidth() throws {
    let controller = try openWindow()
    XCTAssertEqual(controller.sidebarWidth, 248, accuracy: 1)
    XCTAssertFalse(controller.isSidebarCollapsed)
  }

  func testADraggedWidthBecomesTheDefaultForNewWindows() throws {
    let first = try openWindow()
    first.sidebarWidth = 320
    first.sidebarDidResize(byUser: true)
    XCTAssertEqual(FolderPreferences.sidebarWidth, 320)

    let second = try openWindow()
    XCTAssertEqual(second.sidebarWidth, 320, accuracy: 1)
  }

  func testWindowResizesDontChangeTheDefault() throws {
    let controller = try openWindow()
    controller.sidebarWidth = 360
    controller.sidebarDidResize(byUser: false)
    XCTAssertEqual(FolderPreferences.sidebarWidth, 248)
  }

  func testEachWindowKeepsItsOwnWidth() throws {
    let first = try openWindow()
    let second = try openWindow()
    first.sidebarWidth = 300
    second.sidebarWidth = 220
    XCTAssertEqual(first.sidebarWidth, 300, accuracy: 1)
    XCTAssertEqual(second.sidebarWidth, 220, accuracy: 1)
  }
}

// MARK: - Private

private extension FolderSidebarWidthTests {
  func openWindow() throws -> FolderWindowController {
    let root = try FolderTestSupport.makeFolder("FolderSidebarWidthTests", files: ["a.md"])
    roots.append(root)

    let controller = FolderWindowController.open(folder: root)
    controllers.append(controller)
    controller.window?.layoutIfNeeded()
    return controller
  }
}
