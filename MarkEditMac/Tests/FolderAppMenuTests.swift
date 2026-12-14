//
//  FolderAppMenuTests.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import XCTest
@testable import MarkEdit

/// About, Hide and Quit carry the fork's name in every language; MarkEdit Help keeps MarkEdit's.
@MainActor
final class FolderAppMenuTests: XCTestCase {
  func testAboutHideAndQuitAreRenamedInEveryLanguage() {
    let titles = [
      ["About MarkEdit", "Hide MarkEdit", "Hide Others", "Quit MarkEdit"],
      ["关于 MarkEdit", "隐藏 MarkEdit", "隐藏其他", "退出 MarkEdit"],
      ["關於 MarkEdit", "隱藏 MarkEdit", "隱藏其他", "結束 MarkEdit"],
    ]

    let expected = [
      ["About DirectMark", "Hide DirectMark", "Hide Others", "Quit DirectMark"],
      ["关于 DirectMark", "隐藏 DirectMark", "隐藏其他", "退出 DirectMark"],
      ["關於 DirectMark", "隱藏 DirectMark", "隱藏其他", "結束 DirectMark"],
    ]

    for (language, expected) in zip(titles, expected) {
      let menu = appMenu(titles: language)
      AppDelegate.renameAppMenuItems(in: menu, to: "DirectMark")
      XCTAssertEqual(menu.items.map(\.title), expected)
    }
  }

  func testOtherItemsKeepMarkEditsName() {
    let menu = appMenu(titles: ["About MarkEdit", "Hide MarkEdit", "Hide Others", "Quit MarkEdit"])
    menu.addItem(NSMenuItem(title: "MarkEdit Help", action: #selector(NSApplication.showHelp(_:)), keyEquivalent: "?"))
    AppDelegate.renameAppMenuItems(in: menu, to: "DirectMark")
    XCTAssertEqual(menu.items.last?.title, "MarkEdit Help")
  }

  func testTheRealAppMenuUsesTheAppsName() throws {
    NSApp.appDelegate?.installFolderMenuItems()
    let appMenu = try XCTUnwrap(NSApp.mainMenu?.items.first?.submenu)
    let quit = try XCTUnwrap(appMenu.items.first { $0.action == #selector(NSApplication.terminate(_:)) })
    XCTAssertTrue(quit.title.hasSuffix(AppDelegate.appName), quit.title)
  }
}

// MARK: - Private

private extension FolderAppMenuTests {
  /// About, Hide, Hide Others and Quit, with the storyboard's actions.
  func appMenu(titles: [String]) -> NSMenu {
    let actions = [
      #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
      #selector(NSApplication.hide(_:)),
      #selector(NSApplication.hideOtherApplications(_:)),
      #selector(NSApplication.terminate(_:)),
    ]

    let menu = NSMenu()
    for (title, action) in zip(titles, actions) {
      menu.addItem(NSMenuItem(title: title, action: action, keyEquivalent: ""))
    }

    return menu
  }
}
