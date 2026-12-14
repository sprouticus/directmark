//
//  FolderNode.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import Foundation

/// One row in a folder window's sidebar: a markdown file, or a folder that contains markdown files.
struct FolderNode: Identifiable, Hashable, Sendable {
  enum Kind: Hashable, Sendable {
    case folder
    case file
  }

  let url: URL
  let name: String
  let kind: Kind

  /// Folders first, then files, each sorted the way Finder sorts names. Always empty for files.
  let children: [Self]

  var id: URL {
    url
  }

  var isFolder: Bool {
    kind == .folder
  }
}
