//
//  FolderSession.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import Foundation
import Observation

/// The state of one folder window: which folder, its file tree, open folders and the selected row.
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

  func node(for url: URL) -> FolderNode? {
    guard case .loaded(let result) = state else {
      return nil
    }

    return Self.find(url, in: result.root.children)
  }
}

// MARK: - Private

private extension FolderSession {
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
