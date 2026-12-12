import AppKit

/// The Nib mark: the tip of a fountain pen. One drawing serves the app icon, the menu bar
/// and the browser extension, so all three always match.
enum NibIcon {
    /// Draws the mark into `rect`. The slit and the hole take the colour `cut`.
    /// Without `cut` they are punched out, which a menu bar template image needs.
    static func draw(in rect: CGRect, color: NSColor, cut: NSColor? = nil) {
        let u = min(rect.width, rect.height) / 100
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * u, y: rect.minY + y * u) }

        let body = NSBezierPath()
        body.move(to: point(50, 8))
        body.curve(to: point(26, 54), controlPoint1: point(45, 24), controlPoint2: point(26, 40))
        body.line(to: point(36, 80))
        body.line(to: point(64, 80))
        body.line(to: point(74, 54))
        body.curve(to: point(50, 8), controlPoint1: point(74, 40), controlPoint2: point(55, 24))
        body.close()
        body.append(NSBezierPath(roundedRect: CGRect(origin: point(36, 85), size: CGSize(width: 28 * u, height: 8 * u)),
                                 xRadius: 2 * u, yRadius: 2 * u))
        color.setFill()
        body.fill()

        // A slit thinner than one pixel disappears in the 16 pixel icon.
        let slit = max(4 * u, 1)
        let details = NSBezierPath(rect: CGRect(x: rect.minX + 50 * u - slit / 2, y: rect.minY + 8 * u, width: slit, height: 44 * u))
        details.appendOval(in: CGRect(origin: point(43.5, 45.5), size: CGSize(width: 13 * u, height: 13 * u)))
        NSGraphicsContext.saveGraphicsState()
        if let cut {
            cut.setFill()
        } else {
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            NSColor.black.setFill()
        }
        details.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// The menu bar picture. macOS colours a template image to fit a light or dark menu bar.
    static func menuBar(side: CGFloat = 18) -> NSImage {
        let image = NSImage(size: CGSize(width: side, height: side), flipped: false) { rect in
            draw(in: rect, color: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Nib"
        return image
    }

    /// A green tile with the white mark, as PNG data. `inset` leaves the margin that macOS app icons have.
    static func tile(pixels: Int, inset: CGFloat) -> Data? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        let dark = NSColor(srgbRed: 0.09, green: 0.27, blue: 0.21, alpha: 1)
        let light = NSColor(srgbRed: 0.18, green: 0.45, blue: 0.35, alpha: 1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let side = CGFloat(pixels)
        let square = CGRect(x: 0, y: 0, width: side, height: side).insetBy(dx: side * inset, dy: side * inset)
        let shape = NSBezierPath(roundedRect: square, xRadius: square.width * 0.225, yRadius: square.width * 0.225)
        NSGradient(starting: dark, ending: light)?.draw(in: shape, angle: 90)
        draw(in: square.insetBy(dx: square.width * 0.14, dy: square.width * 0.14), color: .white, cut: dark)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    /// Writes the extension icons and the `AppIcon.iconset` folder. `Source/make-icons.sh` calls this.
    static func write(to folder: String) throws {
        let root = URL(fileURLWithPath: folder)
        let set = root.appendingPathComponent("AppIcon.iconset")
        try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        for pixels in [16, 32, 48, 128] {
            try tile(pixels: pixels, inset: 0)?.write(to: root.appendingPathComponent("nib-\(pixels).png"))
        }
        for points in [16, 32, 128, 256, 512] {
            try tile(pixels: points, inset: 0.1)?.write(to: set.appendingPathComponent("icon_\(points)x\(points).png"))
            try tile(pixels: points * 2, inset: 0.1)?.write(to: set.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
        }
        // The menu bar mark on white and on black, to check it by eye.
        for (name, back, front) in [("menubar-light", NSColor.white, NSColor.black), ("menubar-dark", NSColor.black, NSColor.white)] {
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 72, pixelsHigh: 72, bitsPerSample: 8,
                                             samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let context = NSGraphicsContext(bitmapImageRep: rep) else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            back.setFill()
            CGRect(x: 0, y: 0, width: 72, height: 72).fill()
            draw(in: CGRect(x: 18, y: 18, width: 36, height: 36), color: front, cut: back)
            NSGraphicsContext.restoreGraphicsState()
            try rep.representation(using: .png, properties: [:])?.write(to: root.appendingPathComponent(name + ".png"))
        }
    }
}
