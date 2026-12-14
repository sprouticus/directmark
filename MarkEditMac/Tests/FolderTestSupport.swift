//
//  FolderTestSupport.swift
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import AppKit
import XCTest
@testable import MarkEdit

/// Helpers shared by folder window tests that drive real editors.
@MainActor
enum FolderTestSupport {
  /// Makes a folder of files in the temporary folder, with symbolic links resolved so paths compare cleanly.
  static func makeFolder(_ name: String, files: [String]) throws -> URL {
    let folder = FileManager.default.temporaryDirectory
      .appending(path: "\(name)-\(UUID().uuidString)")
      .resolvingSymlinksInPath()

    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for path in files {
      let url = folder.appending(path: path)
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data("# \(path)\n".utf8).write(to: url)
    }

    return folder
  }

  /// Types at the end of the file, like real typing.
  static func type(_ text: String, into editor: EditorViewController) async throws {
    let literal = try XCTUnwrap(String(data: try JSONEncoder().encode(text), encoding: .utf8))
    _ = try await editor.webView.evaluateJavaScript("""
      (() => {
        const end = window.editor.state.doc.length;
        const text = \(literal);
        window.editor.dispatch({
          changes: { from: end, insert: text },
          selection: { anchor: end + text.length },
          userEvent: 'input.type',
        });
        return true;
      })()
      """)
  }

  static func text(of editor: EditorViewController) async throws -> String {
    let value = try await editor.webView.evaluateJavaScript("window.editor.state.doc.toString()")
    return try XCTUnwrap(value as? String)
  }

  static func undo(in editor: EditorViewController) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      editor.bridge.history.undo { result in
        continuation.resume(with: result.mapError { $0 as Error })
      }
    }
  }

  /// Waits up to `timeout` for `condition`, checking every 20 ms. Returns whether it came true.
  @discardableResult
  static func wait(timeout: Duration = .seconds(3), until condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
      guard ContinuousClock.now < deadline else {
        return false
      }

      try? await Task.sleep(for: .milliseconds(20))
    }

    return true
  }
}
