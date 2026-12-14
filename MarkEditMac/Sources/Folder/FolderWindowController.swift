//
//  FolderWindowController.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import AppKit
import MarkEditKit
import SwiftUI

/**
 A window for one folder: a sidebar listing its markdown files, and (from milestone 3) the editor.

 For now, clicking a file opens it in a normal editor window.
 */
@MainActor
final class FolderWindowController: NSWindowController {
  let session: FolderSession

  /// Folder windows aren't owned by a document, so this list keeps them alive while open.
  private static var openControllers: [FolderWindowController] = []

  private enum Layout {
    static let windowSize = CGSize(width: 1100, height: 720)
    static let minimumWindowSize = CGSize(width: 600, height: 400)
    static let sidebarWidth: Double = 248
    static let minimumSidebarWidth: Double = 180
    static let maximumSidebarWidth: Double = 420
  }

  private static let toolbarIdentifier = NSToolbar.Identifier("FolderWindowToolbar")

  /// Shows the Open dialog for choosing a folder, then opens it.
  static func chooseFolder() async {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.allowsMultipleSelection = false
    panel.prompt = FolderStrings.openPanelPrompt

    guard await panel.begin() == .OK, let url = panel.url else {
      return
    }

    open(folder: url)
  }

  /// Brings the folder's window forward if it's already open, otherwise opens a new one.
  static func open(folder url: URL) {
    let folderURL = url.standardizedFileURL.resolvingSymlinksInPath()
    if let existing = (openControllers.first { $0.session.rootURL == folderURL }) {
      existing.showWindow(nil)
      return
    }

    let controller = FolderWindowController(session: FolderSession(rootURL: folderURL))
    openControllers.append(controller)
    controller.showWindow(nil)

    Task {
      await controller.session.reload()
    }
  }

  init(session: FolderSession) {
    self.session = session

    let window = NSWindow(
      contentRect: CGRect(origin: .zero, size: Layout.windowSize),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered,
      defer: false
    )

    window.title = session.folderName
    window.representedURL = session.rootURL // Folder icon in the title bar; ⌘-click shows the path
    window.minSize = Layout.minimumWindowSize
    window.tabbingMode = .disallowed // Keep file windows from joining as tabs
    window.isRestorable = false // Window restoration is milestone 5
    window.isReleasedWhenClosed = false
    window.toolbarStyle = .unified

    super.init(window: window)

    window.delegate = self
    window.contentViewController = makeSplitViewController()
    window.setContentSize(Layout.windowSize)
    window.center()

    let toolbar = NSToolbar(identifier: Self.toolbarIdentifier)
    toolbar.delegate = self
    toolbar.displayMode = .iconOnly
    toolbar.allowsUserCustomization = false
    window.toolbar = toolbar
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func openFile(_ url: URL) {
    NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { [weak self] _, _, error in
      guard let error else {
        return
      }

      if (error as? CocoaError)?.code == .userCancelled {
        return
      }

      Logger.log(.error, "Folder window failed to open \(url.lastPathComponent): \(error.localizedDescription)")
      if let window = self?.window {
        window.presentError(error, modalFor: window, delegate: nil, didPresent: nil, contextInfo: nil)
      } else {
        NSApp.presentError(error)
      }
    }
  }
}

// MARK: - NSWindowDelegate

extension FolderWindowController: NSWindowDelegate {
  func windowWillClose(_ notification: Notification) {
    Self.openControllers.removeAll { $0 === self }
  }
}

// MARK: - NSToolbarDelegate

extension FolderWindowController: NSToolbarDelegate {
  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.toggleSidebar, .sidebarTrackingSeparator]
  }

  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    toolbarDefaultItemIdentifiers(toolbar)
  }

  func toolbar(
    _ toolbar: NSToolbar,
    itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    // The system supplies the sidebar button and the separator that tracks the sidebar's width
    nil
  }
}

// MARK: - Private

private extension FolderWindowController {
  func makeSplitViewController() -> NSSplitViewController {
    let sidebarView = FolderSidebarView(session: session) { [weak self] url in
      self?.openFile(url)
    }

    let sidebarController = NSHostingController(rootView: sidebarView)
    sidebarController.sizingOptions = []
    sidebarController.view.frame.size.width = Layout.sidebarWidth

    let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarController)
    sidebarItem.minimumThickness = Layout.minimumSidebarWidth
    sidebarItem.maximumThickness = Layout.maximumSidebarWidth
    sidebarItem.canCollapse = true

    let contentController = NSHostingController(rootView: FolderPlaceholderView())
    contentController.sizingOptions = []

    let contentItem = NSSplitViewItem(viewController: contentController)
    contentItem.minimumThickness = 300

    let splitController = NSSplitViewController()
    splitController.splitView.autosaveName = nil // A remembered width is milestone 5
    splitController.addSplitViewItem(sidebarItem)
    splitController.addSplitViewItem(contentItem)
    splitController.view.frame.size = Layout.windowSize

    return splitController
  }
}
