import SwiftUI
import AppKit
import PDFKit

struct ContentView: View {
    @StateObject private var state = AppState()
    @State private var image: NSImage?
    @State private var statusText = "Open an image or PDF  ·  ⌘O"
    @State private var canvasSize: CGSize = .zero

    var body: some View {
        HStack(spacing: 0) {
            canvasArea
            Divider()
            infoPanel.frame(width: 180)
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button("Open…", action: openFile)
                    .keyboardShortcut("o")
            }
            ToolbarItem(placement: .principal) {
                Text(statusText)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            ToolbarItemGroup(placement: .automatic) {
                Text("Origin:")
                Picker("", selection: $state.originMode) {
                    ForEach(OriginMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 200)
                .disabled(state.isPDF)  // PDFs always use bottom-left
            }
        }
    }

    // MARK: Canvas + zoom bar

    var canvasArea: some View {
        VStack(spacing: 0) {
            ZStack {
                // Transparent layer that tracks available canvas size.
                GeometryReader { geo in
                    Color.clear
                        .onAppear { canvasSize = geo.size }
                        .onChange(of: geo.size) { canvasSize = $0 }
                }
                if let img = image {
                    InspectorCanvas(state: state, image: img)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    placeholder
                }
            }
            Divider()
            zoomBar
        }
    }

    var placeholder: some View {
        ZStack {
            Color(nsColor: NSColor(white: 0.2, alpha: 1))
            VStack(spacing: 10) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 52))
                    .foregroundColor(.secondary)
                Text("Open an image or PDF  (⌘O)")
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var zoomBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "minus.magnifyingglass")
                .font(.caption)
                .foregroundColor(.secondary)
            Slider(value: $state.zoomScale, in: 0.1...4.0)
                .frame(maxWidth: 200)
            Image(systemName: "plus.magnifyingglass")
                .font(.caption)
                .foregroundColor(.secondary)
            Text("\(Int(state.zoomScale * 100))%")
                .font(.caption)
                .monospacedDigit()
                .frame(width: 36, alignment: .trailing)
            Button("1:1") { state.zoomScale = 1.0 / state.renderScale }
                .font(.caption)
                .help("Zoom to 1 screen pixel = 1 logical unit")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    // MARK: Info panel

    var infoPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            section("Cursor") {
                row("X", state.displayCursorX)
                row("Y", state.displayCursorY)
            }
            Divider()
            section("Rectangle") {
                if let r = state.displayRect {
                    row("X", r.ox)
                    row("Y", r.oy)
                    row("W", r.w)
                    row("H", r.h)
                } else {
                    Text("—").foregroundColor(.secondary)
                }
                Button("Clear") { state.clearRect() }
                    .padding(.top, 8)
                    .disabled(state.displayRect == nil)
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Notes").font(.headline)
                    Text("Right-click: point or rect")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                ZStack(alignment: .topLeading) {
                    if state.notes.isEmpty {
                        Text("Type here, or right-click\nthe canvas to add values…")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(Color(nsColor: .placeholderTextColor))
                            .padding(.vertical, 5)
                            .padding(.horizontal, 5)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $state.notes)
                        .font(.system(size: 11, design: .monospaced))
                        .scrollContentBackground(.hidden)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
                .cornerRadius(4)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                )
                HStack(spacing: 6) {
                    Button("Clear") { state.notes = "" }
                        .disabled(state.notes.isEmpty)
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(state.notes, forType: .string)
                    }
                    .disabled(state.notes.isEmpty)
                }
            }
            .padding(12)
        }
    }

    @ViewBuilder
    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            content()
        }
        .padding(12)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .foregroundColor(.secondary)
                .frame(width: 14, alignment: .leading)
            Text(value).monospacedDigit()
        }
    }

    // MARK: Zoom helpers

    /// Zoom level that fits `imageSize` inside the current canvas, capped at 1:1.
    private func fitZoom(for imageSize: CGSize) -> CGFloat {
        guard canvasSize.width > 0, canvasSize.height > 0 else { return 1.0 }
        let fit = min(canvasSize.width / imageSize.width,
                      canvasSize.height / imageSize.height)
        return max(0.1, min(fit, 4.0))
    }

    // MARK: File I/O

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .gif, .bmp, .tiff, .pdf]
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        state.clearRect()
        state.cursorPixel = nil

        if url.pathExtension.lowercased() == "pdf" {
            loadPDF(url: url)
        } else {
            loadBitmap(url: url)
        }
    }

    private func loadBitmap(url: URL) {
        guard let img = NSImage(contentsOf: url) else { return }
        if let rep = img.representations.first as? NSBitmapImageRep {
            img.size = CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        }
        state.renderScale = 1.0
        state.isPDF       = false
        state.zoomScale   = fitZoom(for: img.size)
        state.originMode  = .topLeft
        state.imageSize   = img.size
        image = img
        statusText = "\(Int(img.size.width)) × \(Int(img.size.height)) px  ·  \(url.lastPathComponent)"
    }

    private func loadPDF(url: URL) {
        guard let doc = PDFDocument(url: url),
              let page = doc.page(at: 0) else { return }

        let mediaBox = page.bounds(for: .mediaBox)

        // Render at 2× for Retina sharpness; divide coordinates by 2 to report in PDF points.
        let renderScale: CGFloat = 2.0
        let size = CGSize(width:  ceil(mediaBox.width  * renderScale),
                          height: ceil(mediaBox.height * renderScale))

        let img = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            NSColor.white.setFill()
            NSRect(origin: .zero, size: size).fill()
            ctx.scaleBy(x: renderScale, y: renderScale)
            page.draw(with: .mediaBox, to: ctx)
            return true
        }

        state.renderScale = renderScale
        state.isPDF       = true
        state.originMode  = .bottomLeft
        state.zoomScale   = fitZoom(for: size)
        state.imageSize   = size
        image = img

        let pageInfo = doc.pageCount > 1 ? "  ·  page 1 of \(doc.pageCount)" : ""
        statusText = "\(Int(mediaBox.width)) × \(Int(mediaBox.height)) pt\(pageInfo)  ·  \(url.lastPathComponent)"
    }
}
