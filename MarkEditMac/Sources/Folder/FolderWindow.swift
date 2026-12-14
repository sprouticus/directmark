//
//  FolderWindow.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import AppKit

/// The window of a folder window controller, its own class so the rest of the app can tell it apart.
final class FolderWindow: NSWindow {}

extension NSWindow {
  /// MarkEdit editor windows and folder windows, as opposed to Settings, About and panels.
  var isDocumentWindow: Bool {
    self is EditorWindow || self is FolderWindow
  }
}
