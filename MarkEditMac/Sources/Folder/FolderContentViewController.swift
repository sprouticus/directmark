//
//  FolderContentViewController.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/13/26.
//

import AppKit
import SwiftUI

/**
 The right side of a folder window: the open file's editor, or the empty state before a file is picked.

 While a file switch runs, a transparent cover sits on top. It takes every keystroke and click,
 so nothing typed lands in the file being left. The keystrokes go to the new file's editor once it shows.
 */
@MainActor
final class FolderContentViewController: NSViewController {
  private(set) var editor: EditorViewController?

  let placeholder = NSHostingView(rootView: FolderPlaceholderView())
  private let inputCover = FolderInputCover()

  /// The title-bar strip behind the toolbar while no file is open. An editor draws its own.
  let titlebarStrip = FolderSolidBackgroundView()

  /// Across the bottom: save state, words and lines, line and column, theme.
  let statusBar = FolderStatusBar()

  /// Where the editor or the empty state goes: everything above the status bar.
  private var editorFrame: CGRect {
    CGRect(x: 0, y: FolderStatusBar.height, width: view.bounds.width, height: max(0, view.bounds.height - FolderStatusBar.height))
  }

  var palette: FolderPalette = .current {
    didSet {
      applyPalette()
    }
  }

  var isBlockingInput: Bool {
    inputCover.superview != nil
  }

  /// Keystrokes held during the current switch, waiting for the new file's editor.
  var heldKeyCount: Int {
    inputCover.heldKeyCount
  }

  /// True when the keyboard focus is in the editor, including its find panel.
  var editorHasFocus: Bool {
    guard let editor, let responder = view.window?.firstResponder as? NSView else {
      return false
    }

    return responder.isDescendant(of: editor.view)
  }

  override func loadView() {
    let container = NSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
    container.addSubview(placeholder)

    statusBar.frame = CGRect(x: 0, y: 0, width: container.bounds.width, height: FolderStatusBar.height)
    statusBar.autoresizingMask = [.width, .maxYMargin]
    container.addSubview(statusBar)

    titlebarStrip.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(titlebarStrip)
    NSLayoutConstraint.activate([
      titlebarStrip.topAnchor.constraint(equalTo: container.topAnchor),
      titlebarStrip.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      titlebarStrip.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      titlebarStrip.bottomAnchor.constraint(equalTo: container.safeAreaLayoutGuide.topAnchor),
    ])

    // The empty state starts below the strip, so nothing in the editor background color sits under the title bar
    placeholder.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      placeholder.topAnchor.constraint(equalTo: titlebarStrip.bottomAnchor),
      placeholder.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      placeholder.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      placeholder.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -FolderStatusBar.height),
    ])

    view = container
    applyPalette()
  }

  private func applyPalette() {
    guard isViewLoaded else {
      return
    }

    placeholder.rootView = FolderPlaceholderView(palette: palette)
    titlebarStrip.color = palette.chromeColor
    statusBar.palette = palette
  }

  /// Puts `editor` on screen in place of the current one, or the empty state for nil.
  func show(_ editor: EditorViewController?) {
    guard editor !== self.editor else {
      return
    }

    if let previous = self.editor {
      previous.view.removeFromSuperview()
      previous.removeFromParent()
      previous.statusView.isHidden = !AppPreferences.Editor.showSelectionStatus // Its own again, outside folder windows
    }

    self.editor = editor
    placeholder.isHidden = editor != nil
    titlebarStrip.isHidden = editor != nil

    guard let editor else {
      return
    }

    addChild(editor)
    editor.view.frame = editorFrame
    editor.view.autoresizingMask = [.width, .height]
    editor.statusView.isHidden = true // The status bar shows the line and column

    if isBlockingInput {
      view.addSubview(editor.view, positioned: .below, relativeTo: inputCover)
    } else {
      view.addSubview(editor.view)
    }
  }

  /// Stops the editor on screen from taking clicks. With `takeFocus`, it also stops it taking keystrokes,
  /// which are held for later; without it, the keyboard focus stays where it is, such as in the sidebar.
  func beginBlockingInput(takeFocus: Bool) {
    if !isBlockingInput {
      inputCover.frame = view.bounds
      inputCover.autoresizingMask = [.width, .height]
      view.addSubview(inputCover)
    }

    if takeFocus && view.window?.firstResponder !== inputCover {
      view.window?.makeFirstResponder(inputCover)
    }
  }

  /// Removes the cover. With `focusEditor`, puts the cursor in the editor on screen and types the held keys there.
  func endBlockingInput(focusEditor: Bool) {
    guard isBlockingInput else {
      return
    }

    let heldEvents = inputCover.takeHeldEvents()
    let coverHadFocus = view.window?.firstResponder === inputCover
    inputCover.removeFromSuperview()

    guard let window = view.window, let editor else {
      return
    }

    guard focusEditor || coverHadFocus else {
      return
    }

    editor.refreshEditFocus()

    // Keys typed during the switch, in order, now that the new editor has focus
    for event in heldEvents {
      window.sendEvent(event)
    }
  }

  func focusEditor() {
    editor?.refreshEditFocus()
  }
}

/// A transparent view that swallows clicks and holds key presses while a file switch runs.
private final class FolderInputCover: NSView {
  private var heldEvents: [NSEvent] = []

  override var acceptsFirstResponder: Bool {
    true
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    // Inside the cover's own bounds, take the click so it can't reach the editor underneath
    frame.contains(point) ? self : nil
  }

  override func mouseDown(with event: NSEvent) {}

  override func rightMouseDown(with event: NSEvent) {}

  override func keyDown(with event: NSEvent) {
    heldEvents.append(event)
  }

  var heldKeyCount: Int {
    heldEvents.count
  }

  func takeHeldEvents() -> [NSEvent] {
    defer { heldEvents.removeAll() }
    return heldEvents
  }
}
