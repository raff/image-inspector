# Image Inspector

A native macOS utility for measuring pixel coordinates and regions in images and PDFs. Useful for finding the position of UI elements, annotating layout measurements, or extracting coordinates for use in code.

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue) ![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)

---

## Features

- Open bitmap images (PNG, JPEG, GIF, BMP, TIFF) and PDF files
- Live cursor coordinates as you move the mouse over the image
- Click and drag to draw a measurement rectangle; shows origin, width, and height
- Switchable coordinate origin: **Top-Left** (standard image convention) or **Bottom-Left** (PDF / OpenGL convention)
- Zoom slider (10 %–400 %) with fit-to-window on open and a 1:1 reset button
- Notes panel — type freely or right-click the canvas to append the current point or rectangle; persists across file changes so you can annotate multiple images in one session
- Copy notes to clipboard with one click

---

## Requirements

- macOS 13 Ventura or later
- Xcode Command Line Tools (`xcode-select --install`)

No third-party dependencies.

---

## Building

### As a .app bundle (recommended)

```bash
make app
open ImageInspector.app
```

This compiles a release build, assembles the `.app` bundle, and ad-hoc signs it for local use. On first launch macOS Gatekeeper may prompt — right-click the app → **Open**, or approve it in **System Settings › Privacy & Security**.

### Quick dev run (terminal)

```bash
swift run          # or: make run
```

Note: keyboard input in the Notes panel is limited when launched this way because the terminal process holds keyboard focus. Use the `.app` bundle for full functionality.

### Clean

```bash
make clean
```

---

## Usage

### Opening a file

Click **Open…** in the toolbar (or press **⌘O**) and select any supported image or PDF. The image opens zoomed to fit the window.

Only the first page of a multi-page PDF is displayed. The status bar shows the page count if there is more than one page.

### Reading cursor coordinates

Move the mouse over the image. The **Cursor** section in the right panel updates live with the X and Y position under the pointer. Coordinates clear when the cursor leaves the image.

### Measuring a rectangle

Click and drag anywhere on the image to draw a selection rectangle. The **Rectangle** section shows:

| Field | Meaning |
|-------|---------|
| X, Y  | Origin corner of the rectangle |
| W     | Width in logical units |
| H     | Height in logical units |

The origin corner is **top-left** in Top-Left mode and **bottom-left** in Bottom-Left mode. The rectangle persists after you release the mouse; click **Clear** to remove it.

### Choosing the coordinate origin

Use the **Origin** segmented control in the toolbar:

| Mode | (0, 0) location | Y direction | Typical use |
|------|----------------|-------------|-------------|
| Top-Left | Top-left corner | Increases downward | Images, web/CSS, most UI frameworks |
| Bottom-Left | Bottom-left corner | Increases upward | PDFs, OpenGL, Core Graphics, mathematical plots |

PDFs automatically switch to Bottom-Left (which matches the PDF specification) and the control is disabled while a PDF is open.

### Zoom

The zoom bar at the bottom of the canvas contains:

- **Slider** — drag to scale from 10 % to 400 %
- **Percentage label** — shows the current zoom level
- **1:1 button** — resets to one screen pixel per logical unit (1 px per image pixel for bitmaps; 1 pt per PDF point for PDFs)

Coordinates are always reported in logical units regardless of zoom level.

### Notes

The **Notes** panel is a free-form text area in the right panel. It is not cleared when you open a new file, so you can build up annotations across multiple images in a single session.

**Right-clicking** on the canvas appends a line to Notes:
- If a rectangle is drawn → appends `(x, y)  W × H`
- If no rectangle → appends `(x, y)` at the right-click position

You can also type directly in the Notes area — add labels, separators, or any other context alongside the saved coordinates.

The **Copy** button copies the full contents of Notes to the clipboard. The **Clear** button wipes Notes entirely.

---

## Project structure

```
ImageInspector/
├── Sources/
│   ├── App.swift           Entry point (@main), WindowGroup scene
│   ├── AppState.swift      Shared observable state (coordinates, zoom, notes)
│   ├── CanvasView.swift    NSScrollView + custom NSView for rendering and mouse tracking
│   └── ContentView.swift   SwiftUI layout: toolbar, canvas area, zoom bar, info panel
├── Info.plist              App bundle metadata
├── Makefile                Build, package, and clean targets
└── Package.swift           Swift Package Manager manifest
```

---

## Implementation notes

### Coordinate pipeline

All internal coordinates are stored in **rendered-image pixel space** (top-left origin, Y increases downward). Two scale factors convert them for display:

- **`renderScale`** — pixels per logical unit. `1.0` for bitmaps (1 rendered pixel = 1 image pixel). `2.0` for PDFs, which are rendered at 2× for Retina sharpness, so all stored pixel values are divided by 2 before display to give PDF points.
- **`zoomScale`** — the current display magnification. Applied to the canvas frame and image drawing, but divided out from mouse positions before storing so that all stored coordinates are zoom-independent.

The conversion chain is:

```
screen position  ──÷ zoomScale──▶  pixel coord  ──÷ renderScale──▶  display value
```

The `AppState.displayCursorX/Y` and `displayRect` computed properties apply both divisions and the origin-flip (for Bottom-Left mode) before showing values in the panel.

### Canvas view (NSView + NSViewRepresentable)

SwiftUI's built-in gesture and image APIs don't provide sub-pixel mouse tracking or low-level drawing control, so the canvas is implemented as a custom `NSView` (`InspectorView`) wrapped in `NSViewRepresentable`.

Key design decisions:

- **`isFlipped = true`** — flips the NSView coordinate system so Y=0 is at the top, matching image pixel conventions. This means `convert(event.locationInWindow, from: nil)` returns coordinates that map directly to image pixels (after dividing by `zoomScale`), with no extra Y-axis inversion.
- **`NSTrackingArea`** — installed with `.mouseMoved` and `.mouseEnteredAndExited` so cursor coordinates update continuously without requiring a click.
- **Drag state** — `dragA`/`dragB` are stored in image-pixel coordinates. `draw()` multiplies them back by `zoomScale` to produce view coordinates for the rubber-band rectangle, so the overlay stays correct when zoom changes.
- **`NSScrollView` wrapper** — the `InspectorView` is the document view of an `NSScrollView`. `updateNSView` resizes the document view to `imageSize × zoomScale` on every zoom change; the scroll view adjusts its scrollers automatically.

### PDF rendering

PDFs are rendered with `PDFPage.draw(with:to:)` into an `NSImage` at 2× scale using a non-flipped `CGContext`. Because the PDF coordinate system (Y=0 at bottom) matches the non-flipped context, content renders at the correct orientation. `NSImage.draw(in:)` auto-compensates for the flipped `NSView`, so the page appears right-side up. The `renderScale = 2.0` factor means all coordinates reported to the user are in PDF points.

### Packaging

Running via `swift run` attaches the process to the terminal, which interferes with macOS window-server keyboard routing. `make app` wraps the release binary in a proper `.app` bundle (with `CFBundlePackageType = APPL`) and ad-hoc signs it. macOS then launches it through `launchd` as a first-class GUI application, giving it full keyboard focus.
