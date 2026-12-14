# MarkEdit Folders spec

Dec 13, 2026

## Overview

MarkEdit Folders is a personal fork of [MarkEdit](https://github.com/MarkEdit-app/MarkEdit) that opens a whole folder of markdown files in one window. A sidebar lists the files, and clicking one edits it in place. The idea comes from [markview](https://github.com/vicmpen/markview), which browses a folder's markdown in the browser but can't edit it.

MarkEdit opens one file per window, so working across a folder of notes means juggling many windows. markview shows the whole folder but is read-only. This fork combines the two.

**Goals**

- Open a folder and see every markdown file in it, including subfolders, in a sidebar.
- Click a file to edit it in the same window, using MarkEdit's editor unchanged.
- Never lose an edit: save before switching files.
- Feel native: a standard Mac sidebar and keyboard shortcuts.

**Non-goals for v1**

- Git, sync or search across file contents.
- Non-markdown files (images, PDFs).
- Shipping on the Mac App Store or merging upstream. This is a personal build.

## User experience

The window has three parts: a sidebar, the MarkEdit editor and a status bar. The [design mockup](https://claude.ai/artifact/NU5xq5HqkfCwREz6c9J3AV) shows the layout.

| Area | Behavior |
| --- | --- |
| Open a folder | File › Open Folder… (⌥⇧⌘O) or drag a folder onto the Dock icon. Opens a new folder window. |
| Sidebar tree | Every .md, .markdown and .mdown file, recursively. Folders first, then files, A–Z. Hides dot-folders and node\_modules. Folders expand and collapse. |
| Switching files | A single click opens the file in the editor and puts the cursor in it. The previous file is saved first. ↑ and ↓ open files as the selection moves, with keyboard focus staying in the sidebar; Return moves the cursor into the editor. ⌃⌘\[ and ⌃⌘\] go back and forward through recently opened files. |
| Filter | A field at the top of the sidebar narrows the list by file name as you type. |
| Quick Open | ⌘P opens a fuzzy finder over every file in the folder. |
| Sidebar toggle | A toolbar button and ⌃⌘S hide or show the sidebar. |
| Right-click menu | New File, New Folder, Rename, Reveal in Finder, Move to Trash. |
| Title and status | The title shows the file name and its path in the folder. The status bar shows save state and word count. |
| Restore | Reopening the app restores each folder window, its expanded folders and the last open file. |

Opening a single file still works as it does today, in a normal MarkEdit window. The mockup's Edit / Split / Preview switch is a later milestone.

### Appearance and themes

The fork keeps all of MarkEdit's color themes and its light and dark modes. The sidebar, toolbar and status bar take their colors from the active theme, so the whole window matches the editor.

- Follow the system's light or dark mode, with a toolbar button to switch it by hand.
- Keep MarkEdit's separate light theme and dark theme settings. Light: GitHub, Xcode, Winter is Coming, Minimal, Rosé Pine Dawn, Solarized. Dark: GitHub, Xcode, Dracula, Cobalt, Winter is Coming, Minimal, SynthWave '84, Night Owl, Rosé Pine, Solarized.
- Work out the chrome colors from each theme's palette (`colorPattern` in AppTheme.swift): the sidebar is the background mixed slightly toward the text color, and the selected row uses the accent. Check that text meets 4.5:1 contrast on every theme.
- A theme picker in the toolbar changes the theme for the current appearance.

## How MarkEdit is built today

MarkEdit is a standard AppKit document app. Each file is an `NSDocument` that owns one window, and the editor is CodeMirror 6 running in a web view. These are the parts the fork touches, as of the main branch on Dec 13, 2026.

| Part | Where | What matters for the fork |
| --- | --- | --- |
| `EditorDocument` | MarkEditMac/Sources/Editor/Models/EditorDocument.swift | The `NSDocument` subclass. Handles read, write, autosave in place and revert. `makeWindowControllers()` builds one `EditorWindowController` per file. |
| `EditorWindowController` | MarkEditMac/Sources/Editor/EditorWindowController.swift | The window, loaded from the Main storyboard. Window tabs follow a Tabbing Mode setting. |
| `EditorViewController` | MarkEditMac/Sources/Editor/Controllers/ | Hosts the web view. Its `representedObject` is the document, and `resetEditor()` reloads content. |
| `EditorPreloader` | MarkEditMac/Sources/Editor/Models/EditorPreloader.swift | Keeps a warm editor view controller ready so new windows open fast. |
| `AppDocumentController` | MarkEditMac/Sources/Main/AppDocumentController.swift | The app's `NSDocumentController` subclass for opening files. |
| `BookmarkStore` | MarkEditMac/Sources/Main/BookmarkStore.swift | Saves security-scoped bookmarks for files and folders the user grants, in preferences. |
| Quick Search | AppDelegate+QuickSearch.swift and the QuickSearch modules | An existing command palette that Quick Open can reuse. |
| CoreEditor | CoreEditor/ | The TypeScript editor, built with Vite and Yarn. No changes are needed here. |
| Entitlements | MarkEditMac/Info.entitlements | Sandboxed, with user-selected read-write and a temporary exception for read-write anywhere in the home folder. |
| Build settings | Build.xcconfig | Bundle ID `app.cyan.markedit-dev`, ad hoc signing. An optional Local.xcconfig overrides it. |

The app is sandboxed, but the home-folder exception means folders inside your home folder can be read and written without extra prompts. Folders elsewhere, such as external drives, need a bookmark.

## Technical design

Keep one `EditorDocument` per file, so saving, autosave, versions and revert keep working unchanged. A new folder window holds one editor and swaps which document it shows.

### Folder window

- New `FolderWindowController` with an `NSSplitViewController`: a sidebar item on the left, the editor on the right.
- The sidebar is an `NSOutlineView` (source-list style), chosen in milestone 4 over the SwiftUI `List` used until then: it has built-in rename-in-place, the standard right-click outline on the clicked row, exact control of which folders are open while filtering, and reloads that keep scroll position and selection.
- The editor pane is one `EditorViewController`, taken from `EditorPreloader` like a normal window.
- One `FolderSession` model per window holds the root URL, the file tree, expanded folders and the open file.

### Scanning the folder

- `FileManager.enumerator(at:includingPropertiesForKeys:options:)` with `.skipsHiddenFiles` and `.skipsPackageDescendants`. Also skip `node_modules`.
- Include .md, .markdown and .mdown. Build the tree off the main thread.
- Cap at 5,000 files and show a notice past that.

### Switching files

Each open file keeps its own editor, and the folder window shows one of them at a time. The window controller moves between documents through `NSDocument`'s `addWindowController` and `removeWindowController`, but never moves an editor between two open documents. A document asks its editor for the current text when it saves, so a shared editor could hand one file's text to another file's save.

1. Stop the outgoing editor from taking keystrokes. Keys typed during the switch are held and passed to the new file's editor once it shows.
2. Ask the current document to save, and wait for it to finish. If the save fails, stay on that file and show the error.
3. Open the new file with `openDocument(withContentsOf:display: false)`, so it creates no window of its own, and give it an editor of its own.
4. Move the folder window controller to the new document and show its editor.
5. Restore the file's last cursor position (MarkEdit's selection history does this).

The 5 most recently used files keep their editors, so undo, cursor, scroll and find stay with each file. Opening a sixth saves and closes the least recently used one, and its editor is reused for the next file. Switches run one at a time; a click during a switch replaces the pending target.

Documents opened this way never call `makeWindowControllers()`, so no check is needed there. If the swap proves fragile, the fallback is native window tabs: each click opens or focuses a tab in the folder window's tab group.

### Folder access

- Inside the home folder, the existing entitlement covers reading and writing.
- Elsewhere, Open Folder adds the folder to `BookmarkStore`. Calls to `startAccessingSecurityScopedResource()` wrap the session's lifetime.
- The folder's bookmark is saved with the window's restoration state.

### Watching for changes

- An `FSEventStream` on the root folder, with events grouped over 0.5 s, rescans the tree.
- If the open file changes on disk, `NSDocument`'s existing presenter logic reloads it or asks the user.

### Menus and shortcuts

- File › Open Folder… (⌥⇧⌘O), View › Toggle Sidebar (⌃⌘S), Go › Back (⌃⌘\[), Go › Forward (⌃⌘\]), Go › Quick Open (⌘P).
- Check each shortcut against MarkEdit's existing ones before using it. To free ⌘P and ⌃⌘S, File › Print moves to ⌥⌘P and Format › Strikethrough to ⇧⌘X, app-wide.

## Build plan

Build in five milestones, each one usable on its own. Hand Claude Code one milestone at a time, and have it build and run the app before calling a milestone done.

1. **Fork and build.** Fork the repo, add the upstream remote, create Local.xcconfig with your own bundle ID and app name, then build and run unchanged.
   - Done when: the renamed app runs next to the real MarkEdit without sharing settings.
2. **Read-only sidebar.** Add Open Folder, the folder window and the sidebar tree. Clicking a file opens it in a normal MarkEdit window.
   - Done when: a folder of 200+ files lists in under a second, and clicks open the right files.
3. **Edit in one window.** Swap documents inside the folder window, as in Switching files.
   - Done when: 50 rapid switches with edits lose no text, and undo stays per file for the 5 most recently used files; a file reopened after that keeps its cursor but not its undo.
4. **Find and manage files.** Add the filter field, ⌘P Quick Open, folder watching and the right-click menu.
   - Done when: files made in Finder appear within a second, and renames keep the file open.
5. **Polish.** Add window restoration, a remembered sidebar width, Edit / Split / Preview using MarkEdit's preview extension, and dark mode checks.
   - Done when: quitting and reopening restores every folder window as it was.

A good first prompt for Claude Code: "Read this spec and the MarkEdit source. Do milestone 1, then propose a file-by-file plan for milestone 2 before writing code."

## Decisions and risks

**Decisions**

| Question | Decision |
| --- | --- |
| One folder or several per window? | One folder per window. Opening another folder opens another window. |
| Back and forward history? | Yes. Each window keeps a history of opened files, with ⌃⌘\[ to go back and ⌃⌘\] to go forward (Go menu). ⌘\[ / ⌘\] are MarkEdit's Indent Less / More, ⌥⌘\[ / ⌥⌘\] are the editor's Fold / Unfold, and ⌃⌘← / ⌃⌘→ are MarkEdit's Go Back / Forward inside one file. |
| Which file types show? | Markdown only: .md, .markdown and .mdown. |
| Single or double click to open? | Single click opens the file, like Notes and Xcode. |
| Open Folder shortcut? | ⌥⇧⌘O, because MarkEdit already uses ⇧⌘O for Quick Search. |
| Folders with no markdown files? | Hidden from the sidebar. |
| Arrow keys before milestone 3? | Arrows move the selection and Return opens the file, until milestone 3 opens files in place. |
| How does the editor move between files? | One editor per file, not one shared editor. The 5 most recently used files keep theirs; older ones are saved, closed and their editor reused. A shared editor would lose undo on every switch and risk saving one file's text into another. |
| Focus when switching? | A mouse click on a file puts the cursor in the editor. ↑ and ↓ keep focus in the sidebar and open files as you move. Return on a file moves the cursor into the editor; on a folder it opens or closes it. |
| Typing during a switch? | The outgoing editor stops taking keystrokes once a switch starts. Keys typed meanwhile go to the new file. If the switch fails, such as when the file being left won't save, they go into the file still showing. |
| File already open in its own window? | Clicking it in the sidebar brings that window forward; the folder window stays on its current file. The same goes for a file open in another folder window. A file is edited in one place at a time. |
| Opening a file held by a folder window from Finder or Quick Search? | The folder window switches to it and comes forward. |
| Sidebar in milestone 3? | Stays SwiftUI. Revisit before milestone 4's rename and right-click menu. |
| Sidebar from milestone 4? | `NSOutlineView`, for rename-in-place, the right-click menu, filtering and reloads that keep state. |
| Toolbar in folder windows? | The folder window's own toolbar (sidebar button) until milestone 5, which merges in MarkEdit's toolbar buttons. |
| Empty state before a file is picked? | "No File Open" with "Choose a file in the sidebar to start editing." |
| Window title? | The file name as the title and its location in the folder as the subtitle, such as **launch-plan.md** over *Notes/projects*. The folder name when no file is open. |
| Window tabs in folder windows? | Still disallowed. |
| Quick Open shortcut? | ⌘P, in every window. Print moves to ⌥⌘P; Page Setup stays ⇧⌘P. Changed in code at launch (`FolderMenu.swift`), not in Main.storyboard. |
| Toggle Sidebar shortcut? | ⌃⌘S, in every window. Format › Strikethrough moves to ⇧⌘X, and its toolbar tooltip says so (`// FOLDERS:` in `EditorToolbarItems.swift`). |
| Folders when a window opens? | Collapsed, with no count badges for now (the mockup shows them). |
| Dragging a folder onto the Dock icon? | Deferred to milestone 4. |
| New folders, which have no markdown files yet? | A folder made in the window stays visible until the window closes or the folder is deleted. Other folders with no markdown files stay hidden. |
| Confirm Move to Trash? | Files: no, as in Finder, since the Trash can be emptied back. Folders: yes when the folder holds anything, hidden files such as .DS_Store included, because the sidebar hides non-markdown files; a folder with nothing at all in it goes without asking. Title "Move "<name>" to the Trash?", body "It contains N items, including M that aren't shown in the sidebar." (N counts hidden items; second half dropped when M is 0), buttons Cancel / Move to Trash. Prompts use curly quotes, as macOS does. |
| Trashing the open file from the sidebar? | It's saved first, then closed, and the window shows "No File Open". (A file moved by another app stays on screen; see below.) |
| Default button in the extension prompt? | Keep, as in Finder, so Return keeps the old extension. |
| The folder itself renamed or deleted while its window is open? | The sidebar shows "Can't Open Folder" with the system's message; open files stay open. Following the folder is deferred. |
| ⌘P in a single-file window? | Opens MarkEdit's Quick Search. In a folder window it opens Quick Open over the folder's files. |
| Renaming to a non-markdown name? | A name typed without an extension keeps the old one. A non-markdown extension asks first: title "Change the extension to ".txt"?", body ""<name>" won't appear in the sidebar, because it only lists markdown files.", buttons Keep ".md" / Use ".txt". Names starting with "." are refused. |
| How to start a rename? | Right-click › Rename only. A click on a selected row already puts the cursor in the editor, so there's no Finder-style slow click to rename. |
| Shortcut to the filter field? | ⌥⌘J, as in Xcode. |
| A held file renamed, moved or deleted by another app? | Renamed or moved within the folder: stays open with its undo, and the title follows. Moved out of the folder or to the Trash: the file on screen stays, with a subtitle saying where it went, and closes when you switch away; held files not on screen are saved and closed. Deleted outright: the text stays in the editor and ⌘S writes it back. |
| Quick Open's matching? | MarkEdit's Quick Search panel, with a small matcher in `Folder/` over the files the sidebar found. MarkEdit's own matcher is private to its module. |

**Risks**

| Risk | Why | Fallback |
| --- | --- | --- |
| Document swapping breaks something | MarkEdit assumes one document per window in places like closing, the save panel and tab history. | Use native window tabs per file in milestone 3. |
| Editor state leaks between files | Undo history, find state or scroll position may carry over when the web view is reused. | Reset the editor fully on each switch, or keep a small pool of editors. |
| Upstream changes conflict | MarkEdit releases often, and edits to core files make merges painful. | Put new code in new files and keep core edits to a few marked hooks. |
| Large folders feel slow | A recursive scan of thousands of files blocks the UI if done on the main thread. | Scan in the background, cap the count and load subfolders lazily. |

## Deferred

Agreed ideas, not scheduled in any milestone yet.

- **Follow a renamed or moved folder window.** When the window's own folder is renamed or moved, keep the window open on its new location, instead of showing "Can't Open Folder".

## Fork housekeeping

- **License.** MarkEdit and markview are both MIT. Keep MarkEdit's LICENSE file and copyright line, and credit markview in the README for the idea.
- **Name and icon.** Use your own app name and icon so the fork isn't mistaken for official MarkEdit. "MarkEdit Folders" is a working title.
- **Bundle ID.** Set `PRODUCT_BUNDLE_IDENTIFIER` in Local.xcconfig to your own, such as `com.yourname.markedit-folders`. A separate ID keeps settings and bookmarks apart from the real app.
- **Signing.** Ad hoc signing works on your own Macs. A free Apple ID is enough to run it on other Macs you own. Notarizing to share it needs a paid developer account.
- **Staying in sync.** Keep `upstream` pointed at MarkEdit-app/MarkEdit and rebase your branch on each release. Prefix new files with `Folder` so they're easy to find.
- **Requirements.** A Mac with Xcode, plus Node and Yarn for the CoreEditor build.

## Sources

- [MarkEdit on GitHub](https://github.com/MarkEdit-app/MarkEdit), source read Dec 13, 2026
- [markview on GitHub](https://github.com/vicmpen/markview)
- [MarkEdit Folders design mockup](https://claude.ai/artifact/NU5xq5HqkfCwREz6c9J3AV)
