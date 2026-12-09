# Changelog

All notable changes to Photo Sift. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

`0.x` versions come before the first stable release. Bump:

- **minor** (`0.6.0` → `0.7.0`) for a new feature or a change in behavior,
- **patch** (`0.6.0` → `0.6.1`) for fixes only.

The version lives in `MARKETING_VERSION` in `PhotoSift/PhotoSift.xcodeproj/project.xcproj`. The build number (`CURRENT_PROJECT_VERSION`) goes up by 1 with every release. Every release has a `vX.Y.Z` tag.

## 0.11.0 - 2026-12-09

### Added

- ⌘E exports the current photo (or the grid selection) to `Album/` at once, without the export sheet. Same rules as “Export”, but nothing goes to the Trash: photos marked for deletion are skipped, and the message says why a photo was not exported. Also in the File menu as “Export to `Album/`” (the folder name from Settings).
- File menu: New (⌘N) launches another Photo Sift instance, so several folders can be open at once; Open… (⌘O); Open Recent with Clear Menu. Export to `Album/` sits in the same group, so Close stays last.
- View menu: Show Grid / Show Single Photo (same as G).
- Right-click menu on the photo, filmstrip thumbnails and grid thumbnails: Export to `Album/`, Darkroom, Mark for deletion, Show in Finder.

### Changed

- The histogram is always shown (not only in the hidden tools mode), fixed at the top of the side panel: everything below it (photo details, status or edit tools) scrolls, the histogram stays in place.

## 0.10.2 - 2026-12-02

### Changed

- `.gitignore` ignores every `assets*` folder in the repository root (e.g. `assets copy/`), so test photos never land in the repository.

## 0.10.1 - 2026-12-02

### Changed

- Darkroom no longer locks editing or export: a photo marked for or sent to the Darkroom goes to two places, its RAW to the Darkroom (folder or Photos) and its JPEG to `Album/` on export.
- “Send to Darkroom” copies the ARW and XMP to `Darkroom/` instead of moving them. RAW files always stay in the session folder (an APFS clone, no extra space), and the session XMP keeps the JPEG's edits.

## 0.10.0 - 2026-12-01

### Added

- Comparison (C or the toolbar button next to Darkroom): the current photo next to the following one. The left photo has a blue “Active” badge and receives ⌫ / X / P, edits and the info panel. ← / → move the pair by one, zoom (Z or mouse hold) is synchronized on both photos and appears on both at once, M and B apply to both. Works in F mode too. C or Esc ends it, D / R / G end it as well.

- English interface, now the default. Settings switch between English and Polski at once, without a restart.
- Darkroom and Album subfolder names are editable in Settings (default `Darkroom/` and `Album/`; installs from before 0.10.0 keep `Ciemnia/`).

### Changed

- Editing moved from E to D, as Develop in Lightroom Classic: D opens Light and, pressed again in edit mode, goes back to browsing. E does nothing now.
- Darkroom mark moved from C to P, and C now compares, as in Lightroom Classic (P = pick, C = compare).
- Photos on screen decode right away, in parallel, instead of waiting in one queue: both photos of the comparison load and zoom at the same time. Prefetching the neighbours stays one photo at a time (next first) and skips photos you have already browsed past.
- The image cache is limited to 1 GB of decoded pixels instead of 64 images, so zooming into many photos no longer grows memory to several GB.

## 0.9.0 - 2026-11-30

### Changed

- The „Światło i kolor” edit tab is now called „Światło”.

### Added

- Hidden tools mode (⇧⌘D): Saturation slider next to Vibrance (-100 = black and white).
- Hidden tools mode: HSL with a tab per colour band (eight) and Hue / Saturation / Luminance sliders.
- Hidden tools mode: post-crop vignette with amount, midpoint, feather and roundness.
- Hidden tools mode: linear and radial masks in a third edit tab, „Maski”, any number per photo. Each mask has its own exposure, contrast, highlights, shadows, clarity, temperature, tint, vibrance and saturation, can be inverted or switched off, and is shaped with handles on the photo. O tints the open mask red, ⌫ removes it, Esc closes it.
- New XMP fields `saturation`, `vignette`, `hslHue` / `hslSaturation` / `hslLuminance` and `masks`, written only when used.

## 0.8.2 - 2026-11-30

### Added

- README: how to make a Release build and install it in `/Applications` on another Mac.

## 0.8.1 - 2026-11-30

### Added

- **Hidden tools mode (⇧⌘D)** for internal testing: app-wide, remembered between launches, not shown anywhere in the interface. It shows a histogram card at the top of the side panel (luminance and R, G, B of the current photo with its edits), the Highlights, Shadows and Clarity sliders and a tone curve editor with RGB / R / G / B curves. Values set there stay in the XMP and apply in preview and export when the mode is off. Edits without them keep their fingerprint.

## 0.8.0 - 2026-11-30

### Added

- **Contrast** slider (Światło) and **Vibrance** slider (new Kolor section), -100 to +100. Contrast is an S-curve around mid-grey that never clips black or white; Vibrance uses the macOS vibrance filter, which saturates muted colours more than saturated ones. Both are saved in the XMP, switched off while holding M, and listed in the info panel. Edits without them keep their fingerprint, so earlier exports stay current.
- **Crop edges are draggable**, not only the corners. Dragging an edge resizes the crop at the same ratio, keeping the opposite edge in place and the crop centred along the dragged edge. A small bar marks the middle of each edge.

### Changed

- **Copy / paste (⇧⌘C / ⇧⌘V) carries all light and colour settings**, not only white balance: exposure, contrast, temperature, tint and vibrance (and the hidden highlights and shadows). Crop, straightening and orientation stay per photo. The buttons moved to the "Światło" header; in the grid the button reads "Wklej ustawienia".
- **Wider temperature range: -200 to +200.** Values from -100 to +100 look exactly as before, so existing edits do not change. Beyond them the white point moves further, up to about 3000 K (warm) and 15000 K (cool).

### Fixed

- A crop at its maximum size, e.g. right after switching landscape → portrait, no longer jumps back to the centre when dragged. It slides along the edge it touches.

## 0.7.0 - 2026-11-27

### Added

- **Open With from Finder.** Right-click a JPEG or ARW and choose Open With → PhotoSift. The app opens the photo's whole folder on that photo, replacing the folder that was open.

### Changed

- The app has a single window. Opening a photo from Finder reuses it instead of opening a second one.

## 0.6.0 - 2026-11-27

### Added

- **Mark for deletion** (X or the toolbar button). The photo stays in the folder with a red badge and moves to the Trash (JPEG, ARW, XMP) only at the start of the next export. The mark is saved in the XMP.
- **Do usunięcia** filter (⌘4).
- The export sheet shows how many photos will go to the Trash. Export is available even when the only pending work is deletion.

### Changed

- A photo holds one decision at a time: X clears the Darkroom mark and C clears the deletion mark, including photos already sent to Darkroom and photos without a RAW.
- The toolbar decision buttons (Delete, Mark for deletion, Darkroom, Edit) are icons with tooltips. In a narrow window the filters show icons with counts instead of names.

## 0.5.1 - 2026-11-27

### Added

- README.

## 0.5.0 - 2026-11-26

### Added

- F mode: the photo alone on black, full screen, without toolbars or the side panel. Navigation and decisions work; editing and the grid are off.
- ⌃⌘F toggles the window's full screen.
- While zooming, `=` zooms in and `-` zooms out one level. The changed level is remembered.

## 0.4.1 - 2026-11-25

### Fixed

- "Do Ciemni" sends exactly the photos the toolbar counts and the sheet lists. A photo deleted in Photos can be sent again only after pressing C.
- A failed XMP write after an import into Photos no longer causes a second import of the same photo in the session.
- When Photos rejects an import, files are added one by one and the message names the bad file.
- A second Enter in the "Do Ciemni" sheet no longer starts another send.

## 0.4.0 - 2026-11-25

### Added

- Darkroom target in Settings (⌘,): the `Ciemnia/` folder (default) or Apple Photos. Only the RAW goes to Photos, into an album named after the session folder, without duplicates.

### Changed

- Grid thumbnails fill their tile, with no dark band.

## 0.3.0 - 2026-11-25

### Added

- Highlights and shadows (built-in macOS filter) in the model, XMP and rendering. The sliders are hidden for now.
- ↑/↓ on a focused slider: exposure in 0.1 EV steps, temperature and tint in steps of 5.

## 0.2.0 - 2026-11-25

### Added

- RAW preview: hold B to see the real decode of the ARW file.

## 0.1.0 - 2026-11-25

First version (MVP).

### Added

- Culling JPEG + ARW sessions: a file pair is one photo, single and grid views, metadata, zoom, before/after, resume position, filters.
- Immediate delete to the Trash (⌫).
- Light edits saved in XMP: 3:2 crop, straighten, white balance, exposure, white balance copy, undo and redo.
- Darkroom: mark (C) and move RAWs to `Ciemnia/`.
- Export to `Album/`: 1:1 copies or renders with edits, never deleting anything from `Album/`.
- Keyboard-first controls and a shortcut cheat sheet (?).
