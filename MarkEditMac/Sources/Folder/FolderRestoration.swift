//
//  FolderRestoration.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import MarkEditKit

/**
 Brings folder windows back after quitting and reopening, through macOS window restoration.

 Restoration follows MarkEdit's Window Restoration setting, like every other window. A window whose
 folder is gone at launch isn't reopened; other windows are unaffected.
 */
extension FolderWindowController: NSWindowRestoration {
  static let windowIdentifier = NSUserInterfaceItemIdentifier("FolderWindow")
  private static let stateKey = "folderWindowState"

  static func restoreWindow(
    withIdentifier identifier: NSUserInterfaceItemIdentifier,
    state: NSCoder,
    completionHandler: @escaping (NSWindow?, (any Error)?) -> Void
  ) {
    MainActor.assumeIsolated {
      guard let data = state.decodeObject(of: NSData.self, forKey: stateKey) as Data?,
            let saved = FolderWindowState.decode(data),
            let controller = restore(saved) else {
        completionHandler(nil, CocoaError(.fileNoSuchFile))
        return
      }

      completionHandler(controller.window, nil)
    }
  }

  /// Opens a window for `saved` and brings back its files, or returns nil if its folder is gone.
  @discardableResult
  static func restore(_ saved: FolderWindowState) -> FolderWindowController? {
    guard let (folderURL, isSecurityScoped) = saved.resolveFolder() else {
      Logger.log(.info, "Not restoring the folder window for \(saved.folderPath): the folder is gone")
      return nil
    }

    if isSecurityScoped, !folderURL.startAccessingSecurityScopedResource() {
      Logger.log(.error, "No access to \(folderURL.path(percentEncoded: false)) when restoring its folder window")
    }

    if let existing = (openControllers.first { $0.session.rootURL == folderURL }) {
      if isSecurityScoped {
        folderURL.stopAccessingSecurityScopedResource()
      }

      return existing
    }

    let controller = make(folder: folderURL)
    controller.securityScopedURL = isSecurityScoped ? folderURL : nil
    controller.folderBookmark = FolderWindowState.makeBookmark(for: folderURL) ?? saved.folderBookmark
    controller.sidebarWidth = saved.sidebarWidth
    controller.isSidebarCollapsed = saved.isSidebarCollapsed
    controller.savedViewMode = saved.viewMode

    controller.restoreTask = Task {
      await controller.applyRestoredFiles(saved)
    }

    return controller
  }

  /// The window as it is now, for saving.
  var restorableState: FolderWindowState {
    let root = session.rootURL
    let relative: (URL) -> String? = { FolderWindowState.relativePath(of: $0, in: root) }
    let currentURL = host.current?.url

    return FolderWindowState(
      folderBookmark: folderBookmark,
      folderPath: root.path(percentEncoded: false),
      expandedFolders: session.expandedFolders.compactMap(relative).sorted(),
      currentFile: currentURL.flatMap(relative),
      backList: host.history.backList.compactMap(relative),
      forwardList: host.history.forwardList.compactMap(relative),
      scrollPosition: scrollAnchor?.url == currentURL ? scrollAnchor?.position : nil,
      selection: scrollAnchor?.url == currentURL ? scrollAnchor?.selection : nil,
      sidebarWidth: sidebarWidth,
      isSidebarCollapsed: isSidebarCollapsed,
      viewMode: savedViewMode
    )
  }

  /// Marks the window's saved state out of date, so macOS saves it again.
  func noteRestorableStateChanged() {
    window?.invalidateRestorableState()
  }

  func window(_ window: NSWindow, willEncodeRestorableState state: NSCoder) {
    if let data = restorableState.encoded() {
      state.encode(data as NSData, forKey: Self.stateKey)
    }
  }

  /// Makes the window restore as a folder window, not as the window of the document it shows.
  func configureRestoration() {
    window?.identifier = Self.windowIdentifier
    window?.isRestorable = true
    window?.restorationClass = Self.self
  }
}

// MARK: - Scroll Position

extension FolderWindowController {
  /// Reads where the open file is scrolled to and where its cursor is, so both can come back.
  /// Asks the editor's page directly, with no change to the editor.
  func captureScrollPosition() async {
    guard let entry = host.current, entry.editor.hasFinishedLoading else {
      return
    }

    let script = """
      (() => {
        const view = window.editor;
        if (!view) { return null; }
        const top = view.scrollDOM.getBoundingClientRect().top - view.documentTop;
        // 1 point below the top edge, so a line that starts exactly at the edge counts as the first one
        const selection = view.state.selection.main;
        return [view.lineBlockAtHeight(Math.max(0, top) + 1).from, selection.anchor, selection.head];
      })()
      """

    guard let values = try? await entry.editor.webView.evaluateJavaScript(script) as? [Int], values.count == 3 else {
      return
    }

    let anchor = FolderScrollAnchor(
      url: entry.url,
      position: values[0],
      selection: FolderSelection(anchor: values[1], head: values[2])
    )
    if anchor != scrollAnchor {
      scrollAnchor = anchor
      noteRestorableStateChanged()
    }
  }

  /// Scrolls the open file so the line starting at `position` is at the top.
  /// With `selection`, the cursor goes back there first, without scrolling to it: a cursor that was off screen stays off screen.
  func scroll(to position: Int, selection: FolderSelection? = nil) async {
    guard let editor = host.current?.editor else {
      return
    }

    // Line heights are estimates until CodeMirror measures them, so a jump can land a few lines off.
    // Measure and correct until the line is at the top. This runs at once, even in a window that isn't drawing.
    let script = """
      (() => {
        const view = window.editor;
        if (!view) { return false; }
        const position = Math.min(\(position), view.state.doc.length);
        const selection = \(selection.map { "[\($0.anchor), \($0.head)]" } ?? "null");
        if (selection) {
          const length = view.state.doc.length;
          view.dispatch({ selection: { anchor: Math.min(selection[0], length), head: Math.min(selection[1], length) } });
        }
        for (let pass = 0; pass < 4; pass++) {
          if (typeof view.measure === 'function') { view.measure(); }
          const top = view.scrollDOM.getBoundingClientRect().top - view.documentTop;
          const offset = view.lineBlockAt(position).top - top;
          if (Math.abs(offset) < 1) { break; }
          view.scrollDOM.scrollTop += offset;
        }
        return true;
      })()
      """

    _ = try? await editor.webView.evaluateJavaScript(script)
  }

  /// Checks the scroll position and view mode every 2 seconds while the window is the active one.
  func startScrollTracking() {
    scrollTimer?.invalidate()
    scrollTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      Task { @MainActor in
        await self?.captureScrollPosition()
        self?.captureViewMode(from: self?.currentEditor)
      }
    }
  }

  func stopScrollTracking() {
    scrollTimer?.invalidate()
    scrollTimer = nil
  }
}

// MARK: - Private

private extension FolderWindowController {
  func applyRestoredFiles(_ saved: FolderWindowState) async {
    await session.reload()
    let resolved = saved.resolved(in: session.rootURL)

    for folder in resolved.expandedFolders where session.node(for: folder)?.isFolder == true {
      session.setExpanded(folder, true)
    }

    if let file = resolved.currentFile {
      openFile(file, focusEditor: window?.isKeyWindow == true)
      await host.waitUntilIdle()
    }

    host.restoreHistory(resolved.history)

    if let position = saved.scrollPosition, let current = host.current, current.url == resolved.currentFile {
      await current.editor.waitUntilEditorReset()
      await scroll(to: position, selection: saved.selection)
      scrollAnchor = FolderScrollAnchor(url: current.url, position: position, selection: saved.selection)
    }

    noteRestorableStateChanged()
  }
}

/// Where a file was scrolled to, and where its cursor was.
struct FolderScrollAnchor: Equatable {
  let url: URL
  let position: Int
  var selection: FolderSelection?
}
