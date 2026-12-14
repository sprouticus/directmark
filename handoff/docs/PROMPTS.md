# Prompts for Claude Code

Paste one prompt per milestone. Each asks for a plan first, so you can check it before any code is written. Try the app yourself before moving on.

## Milestone 1 — Fork and build

> Read CLAUDE.md and handoff/docs/SPEC.md. We're on milestone 1. Check that Local.xcconfig gives the app its own bundle ID, and change the app's display name to "MarkEdit Folders" so it's easy to tell apart from real MarkEdit. Then turn off the automatic update check in MarkEditMac/Sources/Updater so the fork never offers to install upstream MarkEdit; keep the change small and marked with `// FOLDERS:`. Build the app, run the existing MarkEditMac tests, and tell me how to launch it. Update handoff/docs/PROGRESS.md.

## Milestone 2 — Read-only sidebar

> Milestone 2. Read the spec sections "User experience", "Folder window" and "Scanning the folder", and look at handoff/design/mockup.html. Propose a file-by-file plan for: File › Open Folder… (⌥⇧⌘O), a FolderWindowController with a sidebar tree of the folder's markdown files (.md, .markdown, .mdown; folders first; hide dot-folders and node_modules), and single-click opening each file in a normal MarkEdit window for now. Include unit tests for the scanner. Wait for my OK before writing code.

## Milestone 3 — Edit in one window

> Milestone 3, the riskiest one. Read CLAUDE.md, handoff/docs/PROGRESS.md, and the spec's "Switching files" section, risks table and decisions table. Build the folder window's editor as the spec describes: one editor per file, with the 5 most recently used files keeping theirs (undo, cursor, scroll); older files are saved, closed and their editor reused. Save before every switch and stay on the file if the save fails. Run switches one at a time, the latest click winning. Once a switch starts, stop the outgoing editor from taking keystrokes and pass keys typed meanwhile to the new file. A click on a file puts the cursor in the editor; ↑/↓ keep focus in the sidebar and open files as you move; Return moves the cursor into the editor. Add Go › Back (⌃⌘[) and Go › Forward (⌃⌘]) and confirm on a real build that they work with the cursor in the editor. A file already open in its own window comes forward instead of moving in. Keep the SwiftUI sidebar and the folder window's own toolbar. Show "No File Open" before a file is picked, title the window with the file name and its folder path as the subtitle, and fix the global show/hide hotkey hiding folder windows. Keep core changes to small `// FOLDERS:` hooks. Add unit tests for history and the editor cache, and integration tests for 50 rapid switches while typing, undo per file, a failed save, typing right after a click, and a file open elsewhere. Update handoff/docs/PROGRESS.md.

## Milestone 4 — Find and manage files

> Milestone 4. Plan the sidebar filter field, ⌘P Quick Open (reuse MarkEdit's QuickSearch if it fits), folder watching with FSEvents (rescans grouped over 0.5 s), and the sidebar right-click menu: New File, New Folder, Rename, Reveal in Finder, Move to Trash. Renaming the open file must keep it open. Wait for my OK.

## Milestone 5 — Polish

> Milestone 5. Read handoff/design/README.md and themes.json. Plan: window restoration (folder, expanded folders, open file), a remembered sidebar width, sidebar, toolbar and status bar colors worked out from the active theme's colorPattern in light and dark mode (text at 4.5:1 contrast or better for every theme), and the Edit / Split / Preview switch using MarkEdit's preview extension. Wait for my OK.

## Useful any time

- **Resume:** "Read CLAUDE.md and handoff/docs/PROGRESS.md and tell me where we are and what's next."
- **Something broke:** "Here's what I did and what happened: … Find the cause before changing anything, and explain it to me."
- **Upstream update:** "I've rebased on a new MarkEdit release. Build, run the tests, and check every `// FOLDERS:` change still makes sense."
