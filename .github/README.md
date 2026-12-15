<img src="icon.svg" width="96" alt="DirectMark icon">

# DirectMark

A Mac markdown editor for whole folders. Open a folder, see every markdown file in a sidebar, and click one to edit it in the same window.

DirectMark is a fork of [MarkEdit](https://github.com/MarkEdit-app/MarkEdit), the fast, native, open-source markdown editor for macOS. Everything MarkEdit does still works: themes, extensions, Shortcuts, AppleScript and single-file windows. DirectMark adds folder windows on top.

> [!NOTE]
> DirectMark isn't affiliated with or endorsed by MarkEdit. Please report DirectMark problems here, not to MarkEdit.

![A folder window in the GitHub light theme](screenshots/01-folder-window.png)

![The same folder in the Rosé Pine dark theme](screenshots/02-dark-theme.png)

![Quick Open (⌘P) in the Solarized light theme](screenshots/03-quick-open.png)

## What it adds

- **Folder windows.** File › Open Folder… (⌥⇧⌘O) opens a folder in its own window, with every `.md`, `.markdown` and `.mdown` file in a sidebar tree.
- **One click to edit.** Click a file to open it in the same window. Changes save before you switch, and the arrow keys step through files in the sidebar.
- **Back and forward** through the files you've opened (⌃⌘[ and ⌃⌘]).
- **Find files fast.** Type in the sidebar's filter field (⌥⌘J) or use Quick Open (⌘P), which puts recent files first.
- **Manage files** from the right-click menu: New File, New Folder, Rename, Reveal in Finder, Move to Trash.
- **Keeps up with Finder.** Files added, renamed or moved by other apps show up in the sidebar.
- **Matches your theme.** The sidebar, toolbar and status bar take their colors from the active MarkEdit theme, in light and dark mode.
- **Picks up where you left off.** Windows reopen with the same folder, file, cursor position and sidebar width.

| Command | Shortcut |
| --- | --- |
| Open Folder… | ⌥⇧⌘O |
| Quick Open | ⌘P |
| Filter files | ⌥⌘J |
| Toggle sidebar | ⌃⌘S |
| Back / Forward | ⌃⌘[ / ⌃⌘] |
| Print (moved from ⌘P) | ⌥⌘P |
| Strikethrough (moved from ⌃⌘S) | ⇧⌘X |

## Install

There are no prebuilt downloads yet, so build it from source. You need macOS 26 or later, Xcode 27 or later (MarkEdit's project format needs it), and Node 22. [SETUP.md](../SETUP.md) has the full steps.

```sh
git clone https://github.com/sprouticus/directmark.git
cd directmark
cd CoreEditor && yarn install && yarn build && cd ..
open MarkEdit.xcodeproj
```

In Xcode, choose the **MarkEditMac** scheme and press ⌘R. The app builds as `DirectMark.app`, with its own bundle ID, so it runs beside MarkEdit without touching MarkEdit's settings. To change the name, bundle ID or signing team, edit `Local.xcconfig`.

DirectMark doesn't check for updates. To get new MarkEdit features, pull from upstream and rebuild.

For the Source, Side-by-Side, Overlay and Mixed view modes, install the [Markdown View Modes](https://github.com/MarkEdit-app/MarkEdit-preview) extension from Extensions › Manage Extensions…, then relaunch.

## How it's built

New code lives in `MarkEditMac/Sources/Folder/`. The few changes to MarkEdit's own files are marked `// FOLDERS:`, so the fork stays easy to rebase on new MarkEdit releases. Each file still opens as its own MarkEdit document, so saving, autosave, versions and revert work exactly as in MarkEdit.

## Credits and license

All credit for the editor itself goes to [MarkEdit](https://github.com/MarkEdit-app/MarkEdit) and its contributors, built on [CodeMirror 6](https://codemirror.net/). DirectMark is released under the same [MIT license](../LICENSE).
