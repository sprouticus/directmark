# Progress

Claude Code updates this file at the end of each session: tick finished items, note anything left open, and add a line to the log.

## Milestones

- [x] **1. Fork and build** — own bundle ID and name, update check off, app runs beside real MarkEdit
- [ ] **2. Read-only sidebar** — Open Folder, sidebar tree, files open in normal windows
- [ ] **3. Edit in one window** — document swap, save before switching, ⌘[ / ⌘] history
- [ ] **4. Find and manage files** — filter, ⌘P Quick Open, folder watching, right-click menu
- [ ] **5. Polish** — restoration, sidebar width, theme-colored chrome, Edit / Split / Preview

## Open issues

- **Some menu items still say "MarkEdit".** The app is named DirectMark everywhere macOS shows it: its file (`DirectMark.app`), Finder, Dock, app switcher and the bold app menu title. Items such as "About MarkEdit", "Hide MarkEdit" and "Quit MarkEdit" are fixed text in `Main.storyboard` and its translations. Changing them means editing upstream files. Owner to decide.
- **Flaky upstream UI tests.** In full runs of MarkEditMacTests, `ExtensionToolbarTests.testAppearanceOverridesAndRegisteredDefaults`, `ContextMenuTests.testContextMenuAPIHighlightsRequestedItem` and `ContextMenuTests.testContextMenuAwaitsJavaScriptItemState` sometimes fail. Each passes on its own, and the unchanged upstream code fails the same way. Rerun before treating a failure as real.

- **Milestone 2 waits for the owner's tryout.** Built and tested; not ticked until the owner has run the checklist.
- **Shortcut clashes for later milestones.** ⌘P (Quick Open, milestone 4) is MarkEdit's Print, and ⌃⌘S (Toggle Sidebar) is Format › Strikethrough. The sidebar has a toolbar button and no shortcut for now. Owner to decide before milestone 4.
- **Sidebar single click uses SwiftUI.** A tap on a row opens the file even when the row is already selected. If clicks feel unreliable in use, switch to `NSOutlineView` (the spec's fallback).
- **Global show/hide hotkey hides folder windows.** MarkEdit's optional hotkey (`mainWindowHotKey` in settings.json) treats folder windows as extra windows and hides them. Fix when the folder window hosts the editor (milestone 3).
- **Sidebar rows use the system size.** Row height follows System Settings › Appearance › Sidebar icon size, rather than the mockup's fixed 30 pt.
- **Test folders.** `~/Development/notes` (3 files) and `~/Development/directmark-testfolder` (600 files with spaces, emoji and accents in names, plus hidden items that shouldn't show). The test folder is generated and safe to delete.

## Log

| Date | Milestone | What changed |
| --- | --- | --- |
| 2026-12-13 | — | Spec, design and handoff package written. |
| 2026-12-13 | 1 | Display name "MarkEdit Folders" from `Local.xcconfig` (bundle ID `com.sprouticus.markedit-folders`, version 0.1.0). App update checks turned off in `AppUpdater.swift`, including Check for Updates…. App builds with Xcode 27.2; MarkEditMacTests pass apart from the flaky tests above. |
| 2026-12-13 | 1 | Renamed the app to DirectMark (`com.sprouticus.directmark`). The Dock had kept showing "MarkEdit" because macOS ignores an unlocalized `CFBundleDisplayName` and uses the file name, which was still `MarkEdit.app`. `APP_PRODUCT_NAME` in `Local.xcconfig` now names the app, display name and executable; the Swift module stays `MarkEdit`. Repo now lives at `~/Development/directmark`. |
| 2026-12-13 | 1 | `Local.xcconfig` is now tracked in git (its `.gitignore` line removed, marked `FOLDERS:`), so any Mac that clones the fork builds DirectMark with `com.sprouticus.directmark`. Deleted the stale build folder from the repo's old `~/Developer/directmark` location. |
| 2026-12-13 | 1 | Owner tried the app and signed off. Milestone 1 done. |
| 2026-12-13 | 2 | Added File › Open Folder… (⌥⇧⌘O; ⇧⌘O stays with Quick Search) and a folder window: a standard sidebar listing the folder's .md, .markdown and .mdown files, folders first then Finder order, collapsed at start; dot items, `node_modules` and folders without markdown are hidden; capped at 5,000 files. A single click opens the file in a normal window; arrows move the selection and Return opens. New code is in `MarkEditMac/Sources/Folder/`, plus one `FOLDERS:` line in `AppDelegate.swift`. Ten scanner tests added (600 files scan in about 0.2 s). App builds; all 77 MarkEditMacTests pass (one upstream Keychain test skips without signing). Decisions added to the spec. Waiting for the owner to try it. |
