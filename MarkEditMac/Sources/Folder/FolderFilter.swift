//
//  FolderFilter.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import Foundation

/**
 Narrows the sidebar tree to the files whose names contain the filter text.

 Matching ignores case and accents. A folder stays only if something inside it matches,
 so the tree keeps its shape around the matches. Folder names themselves don't match.
 */
enum FolderFilter {
  /// The filter text as it's matched: trimmed, or nil when there's nothing to filter by.
  static func normalizedQuery(_ text: String) -> String? {
    let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return query.isEmpty ? nil : query
  }

  static func matches(_ name: String, query: String) -> Bool {
    name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
  }

  /// The nodes left after filtering, in their original order. With no query, the nodes unchanged.
  static func apply(_ query: String, to nodes: [FolderNode]) -> [FolderNode] {
    guard let query = normalizedQuery(query) else {
      return nodes
    }

    return filtered(nodes, query: query)
  }

  /// The number of files in `nodes`, counting into folders.
  static func fileCount(_ nodes: [FolderNode]) -> Int {
    nodes.reduce(into: 0) { count, node in
      count += node.isFolder ? fileCount(node.children) : 1
    }
  }
}

// MARK: - Private

private extension FolderFilter {
  static func filtered(_ nodes: [FolderNode], query: String) -> [FolderNode] {
    nodes.compactMap { node in
      if node.isFolder {
        let children = filtered(node.children, query: query)
        return children.isEmpty ? nil : FolderNode(url: node.url, name: node.name, kind: .folder, children: children)
      }

      return matches(node.name, query: query) ? node : nil
    }
  }
}
