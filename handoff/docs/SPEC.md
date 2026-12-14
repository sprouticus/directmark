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
| Switching files | A single click opens the file in the editor. The previous file is saved first. Arrow keys move the selection. ⌘\[ and ⌘\] go back and forward through recently opened files. |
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
- The sidebar is a SwiftUI `List` with `OutlineGroup` hosted in an `NSHostingController`. Fall back to `NSOutlineView` if keyboard behavior feels wrong.
- The editor pane is one `EditorViewController`, taken from `EditorPreloader` like a normal window.
- One `FolderSession` model per window holds the root URL, the file tree, expanded folders and the open file.

### Scanning the folder

- `FileManager.enumerator(at:includingPropertiesForKeys:options:)` with `.skipsHiddenFiles` and `.skipsPackageDescendants`. Also skip `node_modules`.
- Include .md, .markdown and .mdown. Build the tree off the main thread.
- Cap at 5,000 files and show a notice past that.

### Switching files

The window controller moves between documents. `NSDocument` supports this through `addWindowController` and `removeWindowController`.

1. Ask the current document to save if it has changes, and wait for it to finish.
2. Remove the window controller from the current document, then close that document.
3. Open the new file with `AppDocumentController.openDocument(withContentsOf:display: false)`, so it creates no window of its own.
4. Add the folder window controller to the new document and set the editor's `representedObject` to it.
5. Reload the editor and restore the file's last cursor position.

`makeWindowControllers()` needs a check so documents opened from a folder window don't build their own window. If the swap proves fragile, the fallback is native window tabs: each click opens or focuses a tab in the folder window's tab group.

### Folder access

- Inside the home folder, the existing entitlement covers reading and writing.
- Elsewhere, Open Folder adds the folder to `BookmarkStore`. Calls to `startAccessingSecurityScopedResource()` wrap the session's lifetime.
- The folder's bookmark is saved with the window's restoration state.

### Watching for changes

- An `FSEventStream` on the root folder, with events grouped over 0.5 s, rescans the tree.
- If the open file changes on disk, `NSDocument`'s existing presenter logic reloads it or asks the user.

### Menus and shortcuts

- File › Open Folder… (⌥⇧⌘O), View › Toggle Sidebar (⌃⌘S), Go › Quick Open (⌘P).
- Check each shortcut against MarkEdit's existing ones before using it.

## Build plan

Build in five milestones, each one usable on its own. Hand Claude Code one milestone at a time, and have it build and run the app before calling a milestone done.

1. **Fork and build.** Fork the repo, add the upstream remote, create Local.xcconfig with your own bundle ID and app name, then build and run unchanged.
   - Done when: the renamed app runs next to the real MarkEdit without sharing settings.
2. **Read-only sidebar.** Add Open Folder, the folder window and the sidebar tree. Clicking a file opens it in a normal MarkEdit window.
   - Done when: a folder of 200+ files lists in under a second, and clicks open the right files.
3. **Edit in one window.** Swap documents inside the folder window, as in Switching files.
   - Done when: 50 rapid switches with edits lose no text, and undo stays per file.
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
| Back and forward history? | Yes. Each window keeps a history of opened files, with ⌘\[ to go back and ⌘\] to go forward. |
| Which file types show? | Markdown only: .md, .markdown and .mdown. |
| Single or double click to open? | Single click opens the file, like Notes and Xcode. |
| Open Folder shortcut? | ⌥⇧⌘O, because MarkEdit already uses ⇧⌘O for Quick Search. |
| Folders with no markdown files? | Hidden from the sidebar. |
| Arrow keys before milestone 3? | Arrows move the selection and Return opens the file, until milestone 3 opens files in place. |
| Folders when a window opens? | Collapsed, with no count badges for now (the mockup shows them). |
| Dragging a folder onto the Dock icon? | Deferred to milestone 4. |

**Risks**

| Risk | Why | Fallback |
| --- | --- | --- |
| Document swapping breaks something | MarkEdit assumes one document per window in places like closing, the save panel and tab history. | Use native window tabs per file in milestone 3. |
| Editor state leaks between files | Undo history, find state or scroll position may carry over when the web view is reused. | Reset the editor fully on each switch, or keep a small pool of editors. |
| Upstream changes conflict | MarkEdit releases often, and edits to core files make merges painful. | Put new code in new files and keep core edits to a few marked hooks. |
| Large folders feel slow | A recursive scan of thousands of files blocks the UI if done on the main thread. | Scan in the background, cap the count and load subfolders lazily. |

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
