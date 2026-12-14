# Progress

Claude Code updates this file at the end of each session: tick finished items, note anything left open, and add a line to the log.

## Milestones

- [x] **1. Fork and build** — own bundle ID and name, update check off, app runs beside real MarkEdit
- [x] **2. Read-only sidebar** — Open Folder, sidebar tree, files open in normal windows
- [x] **3. Edit in one window** — document swap, save before switching, ⌃⌘[ / ⌃⌘] history
- [ ] **4. Find and manage files** — filter, ⌘P Quick Open, folder watching, right-click menu
- [ ] **5. Polish** — restoration, sidebar width, theme-colored chrome, Edit / Split / Preview

## Open issues

- **Some menu items still say "MarkEdit".** The app is named DirectMark everywhere macOS shows it: its file (`DirectMark.app`), Finder, Dock, app switcher and the bold app menu title. Items such as "About MarkEdit", "Hide MarkEdit" and "Quit MarkEdit" are fixed text in `Main.storyboard` and its translations. Changing them means editing upstream files. Owner to decide.
- **Flaky upstream UI tests.** In full runs of MarkEditMacTests, `ExtensionToolbarTests.testAppearanceOverridesAndRegisteredDefaults`, `ContextMenuTests.testContextMenuAPIHighlightsRequestedItem` and `ContextMenuTests.testContextMenuAwaitsJavaScriptItemState` sometimes fail. Each passes on its own, and the unchanged upstream code fails the same way. Rerun before treating a failure as real.

- **Shortcuts need a hand check.** Print is ⌥⌘P, Strikethrough ⇧⌘X, Quick Open ⌘P, Show Sidebar ⌃⌘S and Filter Files ⌥⌘J. Tests show the editor leaves these keys to the menu and no two menu items share them, but a real key press can't be tested from the command line. Owner to try each with the cursor in the editor.
- **The sidebar is now `NSOutlineView`** (milestone 4). Clicks, ↑/↓ and Return were rebuilt to match milestone 3; the switching tests, including 50 rapid switches, pass unchanged. Looks not yet checked by eye: Claude Code can't take screenshots on this Mac.
- **The folder itself renamed or deleted** while its window is open: the sidebar shows "Can't Open Folder" with the system's message; files on screen stay open so nothing is lost. Following the folder is deferred (below).
- **No MarkEdit toolbar buttons in folder windows.** Table of contents, statistics, formatting and extension buttons are missing until milestone 5 merges the toolbars. The folder window keeps its sidebar button.
- **Arrowing onto a file that's open in its own window** brings that window forward, which takes focus out of the sidebar. That follows the "edited in one place" decision; revisit if it gets in the way.
- **Sidebar rows use the system size.** Row height follows System Settings › Appearance › Sidebar icon size, rather than the mockup's fixed 30 pt.
- **An older DirectMark was still running** during this session (launched from Xcode earlier). Quit it before trying milestone 4, so the new build opens.
- **Test folders.** `~/Development/notes` (3 files) and `~/Development/directmark-testfolder` (600 files with spaces, emoji and accents in names, plus hidden items that shouldn't show). The test folder is generated and safe to delete.

## Deferred

- **Follow a renamed or moved folder window.** Keep the window open on the folder's new location instead of showing "Can't Open Folder". Also in SPEC.md › Deferred.

## Log

| Date | Milestone | What changed |
| --- | --- | --- |
| 2026-12-13 | — | Spec, design and handoff package written. |
| 2026-12-13 | 1 | Display name "MarkEdit Folders" from `Local.xcconfig` (bundle ID `com.sprouticus.markedit-folders`, version 0.1.0). App update checks turned off in `AppUpdater.swift`, including Check for Updates…. App builds with Xcode 27.2; MarkEditMacTests pass apart from the flaky tests above. |
| 2026-12-13 | 1 | Renamed the app to DirectMark (`com.sprouticus.directmark`). The Dock had kept showing "MarkEdit" because macOS ignores an unlocalized `CFBundleDisplayName` and uses the file name, which was still `MarkEdit.app`. `APP_PRODUCT_NAME` in `Local.xcconfig` now names the app, display name and executable; the Swift module stays `MarkEdit`. Repo now lives at `~/Development/directmark`. |
| 2026-12-13 | 1 | `Local.xcconfig` is now tracked in git (its `.gitignore` line removed, marked `FOLDERS:`), so any Mac that clones the fork builds DirectMark with `com.sprouticus.directmark`. Deleted the stale build folder from the repo's old `~/Developer/directmark` location. |
| 2026-12-13 | 1 | Owner tried the app and signed off. Milestone 1 done. |
| 2026-12-13 | 2 | Added File › Open Folder… (⌥⇧⌘O; ⇧⌘O stays with Quick Search) and a folder window: a standard sidebar listing the folder's .md, .markdown and .mdown files, folders first then Finder order, collapsed at start; dot items, `node_modules` and folders without markdown are hidden; capped at 5,000 files. A single click opens the file in a normal window; arrows move the selection and Return opens. New code is in `MarkEditMac/Sources/Folder/`, plus one `FOLDERS:` line in `AppDelegate.swift`. Ten scanner tests added (600 files scan in about 0.2 s). App builds; all 77 MarkEditMacTests pass (one upstream Keychain test skips without signing). Decisions added to the spec. Waiting for the owner to try it. |
| 2026-12-13 | 2 | Owner tried the app and signed off. Milestone 2 done. |
| 2026-12-14 | 3 | Plan approved; spec decisions and the milestone 3 prompt updated first. Folder windows now edit files in place: one editor per file, the 5 most recently used keep theirs (undo, cursor, scroll), older ones are saved, closed and their editor reused. Each switch saves the file being left first and stays on it if the save fails; switches run one at a time with the newest click winning; keys typed during a switch are held and go to the new file. A click puts the cursor in the editor, ↑/↓ keep focus in the sidebar, Return moves into the editor. Go › Back (⌃⌘[) and Forward (⌃⌘]). Title is the file name, subtitle its location (Notes/projects); empty state "No File Open". Global show/hide hotkey now counts folder windows. New code in `Folder/` (`FolderEditorHost`, `FolderContentViewController`, `FolderHistory`, `FolderEditorCache`, `FolderWindow`); `// FOLDERS:` hooks in `EditorDocument.swift`, `EditorPreloader.swift`, `EditorViewController+UI.swift`, `NSApplication+Extras.swift` and `AppDelegate+Document.swift`. 31 new tests, including 50 rapid switches while typing (60/60 passes over 5 repeated runs). Full MarkEditMacTests: 108 run, 1 skipped (Keychain), 1 failure in the known-flaky `ContextMenuTests`, which passes 2 of 3 times on its own. Waiting for the owner to try it. |
| 2026-12-14 | 3 | Confirmed with the owner: if a switch fails, keys typed during it go into the file still showing. The failed-save test now types during the switch and checks the keys land in that file, after its text, and in no other (36/36 passes over 3 runs of the switching tests). |
| 2026-12-14 | 3 | Owner tried the app, including ⌃⌘[ / ⌃⌘] with the cursor in the editor, and signed off. Milestone 3 done. |
| 2026-12-14 | 4 | Shortcut decisions: Print moved to ⌥⌘P (Page Setup stays ⇧⌘P) and Format › Strikethrough to ⇧⌘X, app-wide, freeing ⌘P for Quick Open and ⌃⌘S for Toggle Sidebar. Done in code at launch in `FolderMenu.swift`; the Strikethrough tooltip in `EditorToolbarItems.swift` is the one `// FOLDERS:` core edit. Five new tests. Full MarkEditMacTests: 113 run, 0 failures, 1 skipped (Keychain). Milestone 4 plan not started. |
| 2026-12-14 | 4 | Plan approved with recommendations on all seven open decisions; spec updated first (sidebar now `NSOutlineView`; decisions on new empty folders, trash prompts, ⌘P in normal windows, non-markdown renames, right-click-only rename, ⌥⌘J, and files changed by other apps). Built: filter field at the top of the sidebar (name match, ignores case and accents, opens folders holding matches and restores yours after); ⌘P Quick Open on MarkEdit's Quick Search panel with its own matcher, recent files first; folder watching with FSEvents grouped over 0.5 s (new files appear in about 0.7 s); right-click New File, New Folder, Rename, Reveal in Finder, Move to Trash, with the agreed prompts; renaming keeps open files open with their undo, including files inside a renamed folder; held files follow renames, moves and deletes by Finder, Terminal or other apps; View › Show Sidebar (⌃⌘S) and Filter Files (⌥⌘J); folders dropped on the Dock icon open in a folder window. `// FOLDERS:` edits: a folder type in `Info.plist` and one line in `AppDelegate.swift`. 45 new tests. Full MarkEditMacTests: 158 run, 0 failures, 1 skipped (Keychain) on 2 of 3 runs; the other run failed only the known-flaky `ContextMenuTests`. Waiting for the owner to try it. |
| 2026-12-14 | 4 | Owner settled the milestone 4 follow-ups: trashing the open file, curly quotes and Keep as the extension prompt's default stay as built. A folder with nothing at all in it now goes to the Trash without asking; anything inside, hidden files included, still asks, and the count includes hidden items. "Can't Open Folder" stays for a renamed or deleted folder; following it is now under Deferred here and in the spec. |
