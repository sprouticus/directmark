//
//  FolderViewMode.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import MarkEditKit

/**
 The Markdown View Modes extension's mode (Markdown Source, Side-by-Side, Overlay, Mixed), remembered by each folder window
 and put back on every file it shows.

 The extension keeps one mode for the whole app and applies it in each editor as it loads a file,
 so on its own a mode picked in one window would spread to files opened in another.
 The window works through the extension's own view-mode button: it reads which segment is on, and runs a segment's action
 to change the mode. It remembers the segment by its icon name, which is the same in every language.
 Without the extension, there is no button and nothing happens.
 */
extension FolderWindowController {
  /// The id the extension registers its view-mode button under.
  static let viewModeItemID = "markedit-preview.view-mode"

  /// The view-mode button as `editor` registered it, if the extension is installed.
  static func viewModeSpec(in editor: EditorViewController) -> WebToolbarItem? {
    editor.userDefinedToolbarItems.first {
      $0.id == viewModeItemID && $0.type == .segmented && $0.segments?.isEmpty == false
    }
  }

  /// The mode `editor` shows now, by its segment's icon name, or nil if the extension isn't there.
  static func viewMode(in editor: EditorViewController) async -> String? {
    guard editor.hasFinishedLoading, let segments = viewModeSpec(in: editor)?.segments,
          let states = try? await editor.bridge.api.getMenuItemStates(ids: segments.map(\.stateGetterID)),
          states.count == segments.count,
          let index = (states.firstIndex { $0.isSelected == true }) else {
      return nil
    }

    return segments[index].icon
  }

  /// Remembers the mode `editor` shows, if it's one of this window's editors.
  /// Runs before leaving a file, while the window is in front, and as it goes to the background.
  /// Only an editor the window has already put its mode on counts: a file just loaded shows the extension's app-wide mode.
  func captureViewMode(from editor: EditorViewController?) {
    guard let editor, editor === viewModeEditor, (host.editors.contains { $0 === editor }) else {
      return
    }

    let previous = viewModeCapture
    viewModeCapture = Task {
      await previous?.value
      guard let mode = await Self.viewMode(in: editor), mode != savedViewMode else {
        return
      }

      savedViewMode = mode
      noteRestorableStateChanged()
    }
  }

  /// Puts the window's mode on the file on screen, if it shows another one.
  /// A window with no mode yet takes the one the file shows.
  func applyViewMode() async {
    guard let editor = currentEditor else {
      return
    }

    // Read the mode of the file being left first, and let the extension set its own mode as the editor loads the file
    await viewModeCapture?.value
    await editor.waitUntilEditorReset()

    guard editor === currentEditor, let spec = Self.viewModeSpec(in: editor),
          let current = await Self.viewMode(in: editor), editor === currentEditor else {
      return // No extension, or it hasn't registered its button yet
    }

    guard let mode = savedViewMode, mode != current, let segment = (spec.segments?.first { $0.icon == mode }) else {
      viewModeEditor = editor
      captureViewMode(from: editor)
      return
    }

    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      editor.bridge.api.handleMainMenuAction(id: segment.actionID) { result in
        if case let .failure(error) = result {
          Logger.log(.error, "Folder window couldn't set the view mode: \(error)")
        }

        continuation.resume()
      }
    }

    viewModeEditor = editor
    // The button shows the mode it reads back
    editor.invalidateToolbarItem(spec.id)
  }
}
