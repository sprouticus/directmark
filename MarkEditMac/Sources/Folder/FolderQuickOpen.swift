//
//  FolderQuickOpen.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import QuickSearchUI

/**
 Quick Open (⌘P) for a folder window: MarkEdit's Quick Search panel, listing the folder's files.

 It lists the files the sidebar already found, so it needs no scan of its own. With nothing typed,
 recently opened files come first. Choosing a file opens it in the folder window with the cursor in the editor.
 */
@MainActor
final class FolderQuickOpen {
  /// The most results shown at once; typing more narrows the list.
  static let resultLimit = 100

  private(set) var window: QuickSearchWindow?
  private var candidates: [FolderFuzzyMatcher.Candidate] = []
  private var shown: [FolderFuzzyMatcher.Result] = []
  private var openFile: ((URL) -> Void)?

  var isVisible: Bool {
    window?.isVisible == true
  }

  /// The names in the list right now, top first, for tests.
  var shownNames: [String] {
    shown.map(\.candidate.name)
  }

  /// The row ids in the list right now, top first, for tests.
  var shownIDs: [String] {
    shown.map { $0.candidate.url.path(percentEncoded: false) }
  }

  /// Shows the panel over `parent`. `recent` puts those files first, most recent first, before anything is typed.
  func present(session: FolderSession, recent: [URL], over parent: NSWindow, openFile: @escaping (URL) -> Void) {
    if let window, window.isVisible {
      window.makeKeyAndOrderFront(nil)
      window.focusInput()
      return
    }

    self.openFile = openFile
    candidates = Self.candidates(session: session, recent: recent)

    let screenFrame = (parent.screen ?? NSScreen.main)?.visibleFrame ?? parent.frame
    let window = QuickSearchWindow(
      effectViewType: AppDesign.modernEffectView,
      relativeTo: parent.frame,
      visibleFrame: screenFrame,
      placeholder: FolderStrings.quickOpenPlaceholder(session.folderName),
      accessibilityHelp: FolderStrings.quickOpenHelp,
      iconName: "doc.text.magnifyingglass",
      results: QuickSearchResultsConfiguration(
        onQueryChange: { [weak self] query in
          self?.search(query)
        },
        onActivate: { [weak self] id in
          self?.activate(id)
        },
        onDismiss: { [weak self] in
          self?.close()
        }
      )
    )

    self.window = window
    // The folder window's theme, which is MarkEdit's current theme, as Quick Search uses
    window.appearance = parent.appearance ?? AppTheme.current.resolvedAppearance
    search("")
    window.makeKeyAndOrderFront(nil)
    window.focusInput()
  }

  func search(_ query: String) {
    shown = Array(FolderFuzzyMatcher.rank(query, candidates: candidates).prefix(Self.resultLimit))
    let items = shown.map { result in
      QuickSearchItem(
        id: result.candidate.url.path(percentEncoded: false),
        title: result.candidate.name,
        subtitle: (result.candidate.relativePath as NSString).deletingLastPathComponent,
        iconName: "doc.text",
        highlightedRanges: result.nameRanges
      )
    }

    window?.updateResults(items, message: items.isEmpty ? FolderStrings.noMatchesTitle : nil, preserveSelection: false)
  }

  func activate(_ id: String) {
    guard let result = (shown.first { $0.candidate.url.path(percentEncoded: false) == id }) else {
      NSSound.beep()
      return
    }

    let openFile = self.openFile
    window?.orderOut(nil)
    close()
    openFile?(result.candidate.url)
  }

  func close() {
    window = nil
    openFile = nil
    candidates = []
    shown = []
  }
}

// MARK: - Private

private extension FolderQuickOpen {
  static func candidates(session: FolderSession, recent: [URL]) -> [FolderFuzzyMatcher.Candidate] {
    let rootPath = FolderPaths.comparablePath(session.rootURL)
    let all = session.allFiles.map { node in
      let path = FolderPaths.comparablePath(node.url)
      let relative = path.hasPrefix(rootPath + "/") ? String(path.dropFirst(rootPath.count + 1)) : node.name
      return FolderFuzzyMatcher.Candidate(url: node.url, name: node.name, relativePath: relative)
    }

    // Recent files first, newest first, then the rest in sidebar order
    let recentPaths = recent.map(FolderPaths.comparablePath)
    var rank: [String: Int] = [:]
    for (index, path) in recentPaths.enumerated() where rank[path] == nil {
      rank[path] = index
    }

    let recents = all.filter { rank[FolderPaths.comparablePath($0.url)] != nil }
      .sorted { rank[FolderPaths.comparablePath($0.url)] ?? 0 < rank[FolderPaths.comparablePath($1.url)] ?? 0 }

    return recents + all.filter { rank[FolderPaths.comparablePath($0.url)] == nil }
  }
}
