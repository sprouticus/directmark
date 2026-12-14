//
//  FolderStatus.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import NaturalLanguage
import MarkEditKit

/**
 Keeps the folder window's status bar in step with the file on screen.

 Saved or Edited follows the document's "Edited" mark. Words and lines are counted again half a second after typing stops,
 the way MarkEdit's Statistics counts them: words in the text with Markdown's markup taken out, by Apple's language tokenizer.
 The line and column come from the editor as the cursor moves.
 */
extension FolderWindowController {
  /// How long typing must pause before words are counted again.
  nonisolated static let wordCountDelay: Duration = .milliseconds(500)

  var statusBar: FolderStatusBar {
    contentController.statusBar
  }

  /// Fills the bar for the file now on screen, or empties it with no file open.
  func updateStatusBar() {
    statusBar.onGotoLine = { [weak self] in
      self?.currentEditor?.showGotoLineWindow(nil)
    }

    guard let entry = host.current else {
      statusBar.showFileItems(false)
      return
    }

    statusBar.showFileItems(true)
    statusBar.update(isEdited: entry.document.isDocumentEdited)
    updateLineColumnLabel()
    countWords(after: .zero)
  }

  /// Shows the line and column the editor on screen last reported, if MarkEdit's "Show selection status" setting is on.
  func updateLineColumnLabel() {
    let info = currentEditor.flatMap { lineColumns.object(forKey: $0)?.info }
    statusBar.update(lineColumn: AppPreferences.Editor.showSelectionStatus ? info : nil)
  }

  /// Counts the words and lines of the file on screen after `delay`, replacing a count already waiting.
  func countWords(after delay: Duration = wordCountDelay) {
    wordCountTask?.cancel()
    guard let editor = currentEditor else {
      return
    }

    wordCountTask = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled, let content = try? await editor.bridge.core.getReadableContentPair() else {
        return
      }

      let counts = await Task.detached(priority: .utility) {
        (Self.countWords(in: content.fullText.trimmedText), Self.countLines(in: content.fullText.sourceText))
      }.value

      guard !Task.isCancelled, let self, self.currentEditor === editor else {
        return
      }

      self.statusBar.update(words: counts.0, lines: counts.1)
    }
  }

  /// Words as MarkEdit's Statistics counts them.
  nonisolated static func countWords(in text: String) -> Int {
    let tokenizer = NLTokenizer(unit: .word)
    tokenizer.string = text
    return tokenizer.tokens(for: text.startIndex..<text.endIndex).count
  }

  /// Lines as the editor numbers them: an empty file has one, and a final line break starts another.
  nonisolated static func countLines(in text: String) -> Int {
    text.reduce(1) { $1.isNewline ? $0 + 1 : $0 }
  }

  /// The editor changed its text or moved its cursor. Updates the folder window it's in.
  static func editorDidUpdate(_ editor: EditorViewController, contentEdited: Bool, lineColumn: LineColumnInfo?) {
    guard let controller = (openControllers.first { $0.host.editors.contains { $0 === editor } }) else {
      return
    }

    if let lineColumn {
      controller.lineColumns.setObject(FolderLineColumn(lineColumn), forKey: editor)
    }

    guard controller.currentEditor === editor else {
      return
    }

    if let lineColumn, AppPreferences.Editor.showSelectionStatus {
      controller.statusBar.update(lineColumn: lineColumn)
    }

    if contentEdited {
      controller.countWords()
    }
  }

  /// A document gained or lost its unsaved changes. Updates the folder window showing it.
  static func documentEditedDidChange(_ document: NSDocument) {
    for controller in openControllers where controller.host.current?.document === document {
      controller.statusBar.update(isEdited: document.isDocumentEdited)
    }
  }

  /// MarkEdit's "Show selection status" setting changed: the label shows in the folder status bar, never over the editor.
  static func selectionStatusDidChange() {
    openControllers.forEach { $0.updateLineColumnLabel() }
  }
}

/// The last line and column an editor reported, kept per editor so a switch back shows it at once.
final class FolderLineColumn {
  let info: LineColumnInfo

  init(_ info: LineColumnInfo) {
    self.info = info
  }
}
