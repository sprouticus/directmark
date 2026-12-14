# Design

Open `mockup.html` in any browser. It's a clickable version of the folder window and needs no internet connection.

## What you can try

- Click files in the sidebar; open and close folders.
- Type in the filter field (⌘P focuses it) to narrow the list by name.
- ⌘[ and ⌘], or the arrow buttons, go back and forward through opened files.
- Switch view modes with the four-part button in the toolbar: Markdown Source, Side-by-Side, Overlay and Mixed.
- The sun/moon button switches light and dark mode. The Theme menu lists MarkEdit's themes for the current mode. Light and dark keep separate theme choices, as MarkEdit does.

The mockup starts in your system's light or dark mode.

## Layout

| Part | Notes |
| --- | --- |
| Toolbar | Traffic lights, sidebar toggle, back and forward, file name with its folder path, appearance toggle, theme menu, the Markdown View Modes extension's own view-mode button (its four modes, icons and order; absent when the extension isn't installed), new file. The real app also has MarkEdit's own buttons (Table of Contents, Headings, Bold, Italic, List). |
| Sidebar | Default width 248 pt. Filter field, folder name, then the tree: folders first, then files, A–Z. No counts anywhere: no file total in the header and no folder badges, because the sidebar is for navigation only. Rows 30 pt tall, 18 pt indent per level. |
| Editor | MarkEdit's editor, unchanged. The mockup imitates its markdown highlighting. |
| Preview | Drawn by the extension: beside the editor in Side-by-Side, alone in Overlay. Mixed shows formatting in place with markdown symbols hidden. The preview uses the extension's own colors, not the theme's. |
| Status bar | Save state, word count, line count, line and column, theme and mode. The mockup draws it across the full window; the real app puts it under the editor only, because since macOS 11 sidebars run the full height of the window, as in Finder and Mail. "Edited" has an orange dot. With no file open, only the theme and mode show. |

## How colors come from the theme

The real app should work these out from each theme's `colorPattern` in `AppTheme.swift`, so the whole window matches the editor. The six entries are `[background, text, accent, keyword, string, comment]`. All values are mixes between the background and text colors:

| Element | Light mode | Dark mode |
| --- | --- | --- |
| Editor and preview background | background | background |
| Toolbar and status bar | 4.5% toward text | 6% toward text |
| Sidebar | 6.5% toward text | 8% toward text |
| Borders | 14% toward text | 18% toward text |
| Secondary text | 62% toward text; 75% if that fails 4.5:1 on the sidebar | same |
| Selected row | accent, with background or text color on top, whichever contrasts more | same |
| Folder icons | accent | accent |
| Headings in the editor | accent | accent |
| List markers | keyword | keyword |
| Code | string, on a 4% (light) or 7% (dark) tint | same |

These are starting values from the mockup. Tune them in the real app, keeping all text at 4.5:1 contrast or better on every theme.

## Files

- `mockup.html` — the standalone mockup.
- `themes.json` — every theme's palette.
- `canvas-source/` — source of the Claude design canvas (https://claude.ai/artifact/NU5xq5HqkfCwREz6c9J3AV). These files only render inside Claude; use `mockup.html` everywhere else.
