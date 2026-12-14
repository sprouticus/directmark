//
//  FolderPreferences.swift
//  MarkEditMac
//
//  Created by Lesley Yarbrough on 12/14/26.
//

import Foundation

/// Settings that folder windows share, stored with MarkEdit's own preferences.
enum FolderPreferences {
  static let defaultSidebarWidth: Double = 248
  static let minimumSidebarWidth: Double = 180
  static let maximumSidebarWidth: Double = 420

  @Storage(key: "folder.sidebar-width", defaultValue: defaultSidebarWidth)
  private static var storedSidebarWidth: Double

  /// The sidebar width new folder windows open with: the last width dragged in any folder window.
  static var sidebarWidth: Double {
    get {
      clampedSidebarWidth(storedSidebarWidth)
    }
    set {
      storedSidebarWidth = clampedSidebarWidth(newValue)
    }
  }

  /// `width` kept within the sidebar's limits; the default for anything that isn't a usable number.
  static func clampedSidebarWidth(_ width: Double) -> Double {
    guard width.isFinite, width > 0 else {
      return defaultSidebarWidth
    }

    return min(max(width.rounded(), minimumSidebarWidth), maximumSidebarWidth)
  }
}

extension FolderPreferences {
  /// Extension toolbar items folder windows have already placed once. A user who removes one keeps it removed.
  /// Kept apart from single-file windows, which place them in their own toolbar.
  @Storage(key: "folder.introduced-toolbar-item-ids", defaultValue: [])
  static var introducedToolbarItemIDs: Set<String>
}
