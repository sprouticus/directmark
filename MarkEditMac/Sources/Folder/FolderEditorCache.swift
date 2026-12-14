//
//  FolderEditorCache.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import Foundation

/**
 Decides which files a folder window keeps open with their own editor.

 The most recently used files keep their editors, so undo, cursor and scroll stay with each file.
 Past the capacity, the least recently used files are closed, never the one on screen or one still saving.
 */
struct FolderEditorCache: Equatable {
  static let defaultCapacity = 5

  let capacity: Int

  /// Open files, least recently used first.
  private(set) var files: [URL] = []

  init(capacity: Int = Self.defaultCapacity) {
    self.capacity = max(1, capacity)
  }

  /// Marks `url` as the most recently used file.
  mutating func use(_ url: URL) {
    files.removeAll { $0 == url }
    files.append(url)
  }

  /// Follows a rename: `oldURL`, or anything inside it if it's a folder, becomes the same place under `newURL`.
  mutating func replace(_ oldURL: URL, with newURL: URL) {
    files = files.map { FolderPaths.replacingPrefix(of: $0, from: oldURL, to: newURL).map(FolderPaths.normalized) ?? $0 }
  }

  mutating func remove(_ url: URL) {
    files.removeAll { $0 == url }
  }

  func contains(_ url: URL) -> Bool {
    files.contains(url)
  }

  /// The files to close to get back to capacity, least recently used first.
  func filesToClose(keeping protected: Set<URL>) -> [URL] {
    let excess = files.count - capacity
    guard excess > 0 else {
      return []
    }

    return Array(files.filter { !protected.contains($0) }.prefix(excess))
  }
}
