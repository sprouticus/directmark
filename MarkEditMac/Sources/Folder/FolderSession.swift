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

  init(rootURL: URL) {
    self.rootURL = rootURL
  }

  /// Scans the folder on a background thread, then updates `state`.
  func reload() async {
    let rootURL = self.rootURL
    let task = Task.detached(priority: .userInitiated) {
      try FolderScanner.scan(rootURL)
    }

    do {
      state = .loaded(try await task.value)
    } catch {
      state = .failed(error.localizedDescription)
    }
  }

  func isExpanded(_ folderURL: URL) -> Bool {
    expandedFolders.contains(folderURL)
  }

  func setExpanded(_ folderURL: URL, _ expanded: Bool) {
    if expanded {
      expandedFolders.insert(folderURL)
    } else {
      expandedFolders.remove(folderURL)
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

    for folder in nodes?.dropLast() ?? [] {
      expandedFolders.insert(folder.url)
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
    let path = FolderPaths.normalized(url).path(percentEncoded: false)
    return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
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
