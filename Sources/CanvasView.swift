import AppKit
import SwiftUI

// MARK: - NSViewRepresentable wrapper

struct InspectorCanvas: NSViewRepresentable {
    @ObservedObject var state: AppState
    var image: NSImage?

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller   = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers    = true
        scroll.backgroundColor       = .black
        scroll.documentView          = InspectorView(state: state)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let canvas = scroll.documentView as? InspectorView else { return }
        canvas.state = state
        canvas.image = image
        if let img = image {
            let z = state.zoomScale
            canvas.setFrameSize(CGSize(width: img.size.width * z, height: img.size.height * z))
            canvas.needsDisplay = true
        }
    }
}

// MARK: - Custom NSView

final class InspectorView: NSView {
    weak var state: AppState?
    var image: NSImage? { didSet { needsDisplay = true } }

    // Stored in image-pixel coords (already divided by zoomScale).
    private var dragA: CGPoint?
    private var dragB: CGPoint?

    init(state: AppState) {
        self.state = state
        super.init(frame: .zero)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self, userInfo: nil
        ))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.2, alpha: 1).setFill()
        dirtyRect.fill()

        let zoom = state?.zoomScale ?? 1.0

        if let img = image {
            img.draw(in: NSRect(origin: .zero,
                                size: CGSize(width: img.size.width * zoom, height: img.size.height * zoom)))
        }

        // Convert stored pixel coords back to view coords for drawing.
        if let a = dragA, let b = dragB {
            let va = CGPoint(x: a.x * zoom, y: a.y * zoom)
            let vb = CGPoint(x: b.x * zoom, y: b.y * zoom)
            guard va.x != vb.x || va.y != vb.y else { return }
            let r = NSRect(x: min(va.x, vb.x), y: min(va.y, vb.y),
                           width: abs(vb.x - va.x), height: abs(vb.y - va.y))
            NSColor.systemRed.withAlphaComponent(0.15).setFill()
            r.fill()
            let path = NSBezierPath(rect: r)
            path.lineWidth = 1.5
            NSColor.systemRed.setStroke()
            path.stroke()
        }
    }

    // MARK: Mouse events

    override func mouseMoved(with event: NSEvent) { updateCursor(event) }
    override func mouseExited(with event: NSEvent) { state?.cursorPixel = nil }

    override func mouseDown(with event: NSEvent) {
        let px = pixelPoint(event)
        dragA = px; dragB = px
        state?.rectStart = px
        state?.rectEnd   = px
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let px = pixelPoint(event)
        dragB = px
        state?.rectEnd = px
        updateCursor(event)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let px = pixelPoint(event)
        dragB = px
        state?.rectEnd = px
        needsDisplay = true
    }

    // Right-click: save rect if drawn, otherwise save cursor point.
    override func rightMouseUp(with event: NSEvent) {
        guard let state else { return }
        if let r = state.displayRect {
            appendNote("(\(r.ox), \(r.oy))  \(r.w) × \(r.h)", to: state)
        } else {
            updateCursor(event)
            guard state.cursorPixel != nil else { return }
            appendNote("(\(state.displayCursorX), \(state.displayCursorY))", to: state)
        }
    }

    // MARK: Helpers

    private func pixelPoint(_ event: NSEvent) -> CGPoint {
        let zoom = state?.zoomScale ?? 1.0
        let pt = convert(event.locationInWindow, from: nil)
        return CGPoint(x: pt.x / zoom, y: pt.y / zoom)
    }

    private func updateCursor(_ event: NSEvent) {
        let zoom = state?.zoomScale ?? 1.0
        let pt   = convert(event.locationInWindow, from: nil)
        guard let img = image,
              pt.x >= 0, pt.x < img.size.width  * zoom,
              pt.y >= 0, pt.y < img.size.height * zoom else {
            state?.cursorPixel = nil
            return
        }
        state?.cursorPixel = CGPoint(x: pt.x / zoom, y: pt.y / zoom)
    }

    private func appendNote(_ text: String, to state: AppState) {
        state.notes = state.notes.isEmpty ? text : state.notes + "\n" + text
    }
}
