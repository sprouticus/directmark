//
//  FolderWatcher.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import CoreServices
import Foundation

/**
 Tells a folder window when anything inside its folder changes on disk, from this app, Finder or anything else.

 Uses FSEvents, macOS's file-change notices. Changes are grouped over `latency` seconds, so a burst
 (such as copying in many files) causes one rescan rather than many. The folder itself being renamed
 or deleted is reported too.
 */
@MainActor
final class FolderWatcher {
  nonisolated static let defaultLatency: TimeInterval = 0.5

  private var stream: FSEventStreamRef?
  private let onChange: @MainActor () -> Void

  init(url: URL, latency: TimeInterval = defaultLatency, onChange: @escaping @MainActor () -> Void) {
    self.onChange = onChange

    var context = FSEventStreamContext(
      version: 0,
      info: Unmanaged.passUnretained(self).toOpaque(),
      retain: nil,
      release: nil,
      copyDescription: nil
    )

    let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
      guard let info else {
        return
      }

      // The stream delivers on the main queue, set below
      MainActor.assumeIsolated {
        Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue().onChange()
      }
    }

    guard let stream = FSEventStreamCreate(
      kCFAllocatorDefault,
      callback,
      &context,
      [Self.realPath(of: url)] as CFArray,
      FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
      latency,
      FSEventStreamCreateFlags(kFSEventStreamCreateFlagWatchRoot)
    ) else {
      return
    }

    self.stream = stream
    FSEventStreamSetDispatchQueue(stream, .main)
    FSEventStreamStart(stream)
  }

  /// Stops watching. Called when the window closes; safe to call twice.
  func stop() {
    guard let stream else {
      return
    }

    FSEventStreamStop(stream)
    FSEventStreamInvalidate(stream)
    FSEventStreamRelease(stream)
    self.stream = nil
  }

  /// The path with every symbolic link resolved, such as /private/var for /var, which FSEvents needs to match events.
  nonisolated static func realPath(of url: URL) -> String {
    let path = url.path(percentEncoded: false)
    guard let resolved = realpath(path, nil) else {
      return path
    }

    defer { free(resolved) }
    return String(cString: resolved)
  }

  isolated deinit {
    stop()
  }
}
