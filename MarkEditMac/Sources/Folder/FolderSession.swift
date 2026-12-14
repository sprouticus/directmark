//
//  FolderSession.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import Foundation
import Observation

/// The state of one folder window: which folder, its file tree, open folders, the selected row and the open file.
@MainActor
@Observable
final class FolderSession {
  enum State {
    case loading
    case loaded(FolderScanResult)
    case failed(String)
  }

  let rootURL: URL
  private(set) var state: State = .loading

  /// Goes up each time the file tree changes, so the sidebar knows to reload.
  private(set) var treeGeneration = 0

  /// The text in the sidebar's filter field.
  var filterText = ""

  /// Folders made in this window. They stay listed while they have no markdown files.
  private(set) var createdFolders: Set<URL> = []

  /// Folders whose contents are showing. Every folder starts collapsed.
  var expandedFolders: Set<URL> = []

  /// The highlighted row, a file or a folder.
  var selection: URL?

  /// The file showing in the editor.
  private(set) var currentFile: URL?

  /// The row the sidebar should scroll to, set when a file opens without a click, such as Back.
  private(set) var revealedFile: URL?

  var folderName: String {
    FileManager.default.displayName(atPath: rootURL.path(percentEncoded: false))
  }

  /// True while a filter narrows the tree.
  var isFiltering: Bool {
    FolderFilter.normalizedQuery(filterText) != nil
  }

  /// Every file in the tree, in sidebar order, for Quick Open.
  var allFiles: [FolderNode] {
    guard case .loaded(let result) = state else {
      return []
    }

    return Self.files(in: result.root.children)
  }

  private var scanTask: Task<Void, Never>?
  private var needsScan = false

  init(rootURL: URL) {
    self.rootURL = rootURL
  }

  /**
   Scans the folder on a background thread, then updates `state`. Returns once the tree is up to date.

   Scans run one at a time; asking during a scan runs one more scan after it, however many times it's asked.
   A scan that finds the same tree as before changes nothing, so saving a file doesn't redraw the sidebar.
   */
  func reload() async {
    needsScan = true
    if let scanTask {
      await scanTask.value
      return
    }

    let task = Task {
      await runScans()
    }

    scanTask = task
    await task.value
  }

  private func runScans() async {
    while needsScan {
      needsScan = false
      let rootURL = self.rootURL
      let keptFolders = createdFolders
      let task = Task.detached(priority: .userInitiated) {
        try FolderScanner.scan(rootURL, keptFolders: keptFolders)
      }

      let newState: State
      do {
        newState = .loaded(try await task.value)
      } catch {
        newState = .failed(error.localizedDescription)
      }

      if case .loaded(let old) = state, case .loaded(let new) = newState,
         old.root == new.root, old.isTruncated == new.isTruncated {
        continue
      }

      state = newState
      treeGeneration += 1

      // Forget made folders that no longer exist
      createdFolders = createdFolders.filter(FolderPaths.fileExists)
    }

    scanTask = nil
  }

  /// Keeps a folder made in this window listed while it's empty.
  func keepFolder(_ url: URL) {
    createdFolders.insert(FolderPaths.normalized(url))
  }

  /**
   Updates every stored location after a file or folder moved from `oldURL` to `newURL`,
   so open folders, the highlight and kept folders follow a rename.
   */
  func noteMove(from oldURL: URL, to newURL: URL) {
    let remap: (URL) -> URL = { FolderPaths.replacingPrefix(of: $0, from: oldURL, to: newURL) ?? $0 }
    expandedFolders = Set(expandedFolders.map { Self.folderKey(remap($0)) })
    createdFolders = Set(createdFolders.map(remap))
    selection = selection.map(remap)
  }

  func isExpanded(_ folderURL: URL) -> Bool {
    expandedFolders.contains(Self.folderKey(folderURL))
  }

  func setExpanded(_ folderURL: URL, _ expanded: Bool) {
    if expanded {
      expandedFolders.insert(Self.folderKey(folderURL))
    } else {
      expandedFolders.remove(Self.folderKey(folderURL))
    }
  }

  func toggleExpanded(_ folderURL: URL) {
    setExpanded(folderURL, !isExpanded(folderURL))
  }

  /// Records the file in the editor and highlights its row, opening its folders and scrolling to it.
  func showCurrentFile(_ fileURL: URL?) {
    guard let fileURL else {
      currentFile = nil
      return
    }

    // Use the tree's own URL for the file, so comparisons with sidebar rows match exactly
    let nodes = treePath(to: fileURL)
    let url = nodes?.last?.url ?? fileURL
    currentFile = url

    for folder in nodes?.dropLast() ?? [] where !isExpanded(folder.url) {
      setExpanded(folder.url, true)
    }

    if selection != url {
      selection = url
      revealedFile = url
    }
  }

  /// Puts the highlight back on the file in the editor, such as after a switch that didn't happen.
  func restoreSelection() {
    selection = currentFile
  }

  /// The folders between the root and `url`, outermost first, as the sidebar tree names them.
  func ancestorFolders(of url: URL) -> [URL] {
    treePath(to: url)?.dropLast().map(\.url) ?? []
  }

  /// The tree's nodes from the top level down to the one for `url`, if it's listed.
  func treePath(to url: URL) -> [FolderNode]? {
    guard case .loaded(let result) = state else {
      return nil
    }

    return Self.path(to: Self.comparablePath(url), in: result.root.children)
  }

  /// The file's location for the window's subtitle: the folder name, then any subfolders, like Notes/projects.
  func locationDescription(of url: URL) -> String {
    let rootPath = Self.comparablePath(rootURL)
    let folderPath = Self.comparablePath(url.deletingLastPathComponent())
    guard folderPath.hasPrefix(rootPath + "/") else {
      return folderName
    }

    return folderName + folderPath.dropFirst(rootPath.count)
  }

  func node(for url: URL) -> FolderNode? {
    guard case .loaded(let result) = state else {
      return nil
    }

    return Self.find(url, in: result.root.children)
  }
}

// MARK: - Private

private extension FolderSession {
  static func comparablePath(_ url: URL) -> String {
    FolderPaths.comparablePath(url)
  }

  /// One spelling per folder, with or without a trailing slash, for the set of open folders.
  static func folderKey(_ url: URL) -> URL {
    URL(filePath: comparablePath(url), directoryHint: .isDirectory)
  }

  /// The nodes from the top level down to the one at `path`, if it's in the tree.
  static func path(to path: String, in nodes: [FolderNode]) -> [FolderNode]? {
    for node in nodes {
      let nodePath = comparablePath(node.url)
      if nodePath == path {
        return [node]
      }

      if node.isFolder, path.hasPrefix(nodePath + "/"), let rest = self.path(to: path, in: node.children) {
        return [node] + rest
      }
    }

    return nil
  }

  static func files(in nodes: [FolderNode]) -> [FolderNode] {
    nodes.flatMap { $0.isFolder ? files(in: $0.children) : [$0] }
  }

  static func find(_ url: URL, in nodes: [FolderNode]) -> FolderNode? {
    for node in nodes {
      if node.url == url {
        return node
      }

      if node.isFolder, let match = find(url, in: node.children) {
        return match
      }
    }

    return nil
  }
}
