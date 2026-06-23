import Foundation
import CoreGraphics

enum OriginMode: String, CaseIterable, Identifiable {
    case topLeft    = "Top-Left"
    case bottomLeft = "Bottom-Left"
    var id: String { rawValue }
}

final class AppState: ObservableObject {
    // Pixel coords in the rendered image (top-left origin, y↓). Divide by renderScale for display.
    @Published var cursorPixel: CGPoint? = nil
    @Published var rectStart:   CGPoint? = nil
    @Published var rectEnd:     CGPoint? = nil

    @Published var originMode:   OriginMode = .topLeft
    @Published var imageSize:    CGSize     = .zero   // rendered image dimensions
    @Published var renderScale:  CGFloat    = 1.0     // pixels per logical unit (2.0 for PDF rendered at 2×)
    @Published var zoomScale:    CGFloat    = 1.0     // display magnification
    @Published var isPDF:        Bool       = false
    @Published var notes:        String     = ""

    // Image size in logical units (image pixels for bitmaps, PDF points for PDFs).
    var logicalSize: CGSize {
        CGSize(width:  imageSize.width  / renderScale,
               height: imageSize.height / renderScale)
    }

    var displayCursorX: String {
        guard let p = cursorPixel else { return "—" }
        return "\(Int(p.x / renderScale))"
    }

    var displayCursorY: String {
        guard let p = cursorPixel else { return "—" }
        return displayY(Int(p.y / renderScale))
    }

    var displayRect: (ox: String, oy: String, w: String, h: String)? {
        guard let s = rectStart, let e = rectEnd else { return nil }
        let lx = Int(min(s.x, e.x) / renderScale)
        let rx = Int(max(s.x, e.x) / renderScale)
        let ty = Int(min(s.y, e.y) / renderScale)
        let by = Int(max(s.y, e.y) / renderScale)
        let w = rx - lx, h = by - ty
        guard w > 0 || h > 0 else { return nil }
        let oy = originMode == .bottomLeft ? Int(logicalSize.height) - 1 - by : ty
        return (String(lx), String(oy), String(w), String(h))
    }

    func clearRect() { rectStart = nil; rectEnd = nil }

    private func displayY(_ py: Int) -> String {
        originMode == .bottomLeft
            ? "\(Int(logicalSize.height) - 1 - py)"
            : "\(py)"
    }
}
