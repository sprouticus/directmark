//
//  FolderHistory.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import Foundation

/**
 Back and forward through the files a folder window has opened, like a browser's history.

 Opening a new file clears the forward list. Going back or forward skips files that no longer exist.
 Callers ask for a target first and record the move only once the file has opened, so a failed switch
 leaves the history as it was.
 */
struct FolderHistory: Equatable {
  enum Move: Equatable {
    case open
    case back
    case forward
  }

  /// Older files, oldest first.
  private(set) var backList: [URL] = []

  /// Newer files, the next one first.
  private(set) var forwardList: [URL] = []

  private(set) var current: URL?

  let limit: Int

  init(limit: Int = 100) {
    self.limit = limit
  }

  /// A history as it was saved, such as when a window is restored after relaunching.
  init(backList: [URL], current: URL?, forwardList: [URL], limit: Int = 100) {
    self.limit = limit
    self.backList = Self.removingRepeats(backList.filter { $0 != current })
    self.forwardList = Self.removingRepeats(forwardList.filter { $0 != current })
    self.current = current
    trim()
  }

  var canGoBack: Bool {
    !backList.isEmpty
  }

  var canGoForward: Bool {
    !forwardList.isEmpty
  }

  /// The file Back would open: the newest earlier file that still exists.
  func backTarget(exists: (URL) -> Bool = { _ in true }) -> URL? {
    backList.last { $0 != current && exists($0) }
  }

  /// The file Forward would open: the next newer file that still exists.
  func forwardTarget(exists: (URL) -> Bool = { _ in true }) -> URL? {
    forwardList.first { $0 != current && exists($0) }
  }

  /// Records that `url` is now open, reached by `move`.
  mutating func record(_ url: URL, move: Move) {
    guard url != current else {
      return
    }

    switch move {
    case .open:
      if let current {
        backList.append(current)
      }

      forwardList.removeAll()
    case .back:
      guard let index = backList.lastIndex(of: url) else {
        return record(url, move: .open)
      }

      // Files skipped on the way back (missing ones) are dropped
      if let current {
        forwardList.insert(current, at: 0)
      }

      backList.removeSubrange(index...)
    case .forward:
      guard let index = forwardList.firstIndex(of: url) else {
        return record(url, move: .open)
      }

      if let current {
        backList.append(current)
      }

      forwardList.removeSubrange(...index)
    }

    current = url
    trim()
  }

  /// Follows a rename: `oldURL`, or anything inside it if it's a folder, becomes the same place under `newURL`.
  mutating func replace(_ oldURL: URL, with newURL: URL) {
    let remap: (URL) -> URL = { FolderPaths.replacingPrefix(of: $0, from: oldURL, to: newURL).map(FolderPaths.normalized) ?? $0 }
    backList = Self.removingRepeats(backList.map(remap))
    forwardList = Self.removingRepeats(forwardList.map(remap))
    current = current.map(remap)
  }

  /// Forgets a file everywhere except as the current one, such as after it's deleted.
  mutating func remove(_ url: URL) {
    backList.removeAll { $0 == url }
    forwardList.removeAll { $0 == url }
    backList = Self.removingRepeats(backList)
    forwardList = Self.removingRepeats(forwardList)
  }
}

// MARK: - Private

private extension FolderHistory {
  mutating func trim() {
    let excess = backList.count + forwardList.count - limit
    if excess > 0 {
      backList.removeFirst(min(excess, backList.count))
    }

    let remaining = backList.count + forwardList.count - limit
    if remaining > 0 {
      forwardList.removeLast(remaining)
    }
  }

  static func removingRepeats(_ urls: [URL]) -> [URL] {
    urls.reduce(into: []) { result, url in
      if result.last != url {
        result.append(url)
      }
    }
  }
}
