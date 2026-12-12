// Finder draws the app, Applications alias, shortcut and file names over this background.
// Run only while packaging, so the app and browser helper carry no installer code.
import AppKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count == 3, ["standard", "notarized"].contains(CommandLine.arguments[2]) else {
    fail("Usage: swift Installer.swift <folder> standard|notarized")
}
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let needsHelp = CommandLine.arguments[2] == "standard"
let size = NSSize(width: 600, height: needsHelp ? 444 : 284)

if needsHelp {
    // A real Finder shortcut opens Settings. Text on the background cannot receive a click.
    let link = root.appendingPathComponent("Privacy & Security.inetloc")
    let settings = ["URL": "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Security"]
    try PropertyListSerialization.data(fromPropertyList: settings, format: .xml, options: 0).write(to: link)
    let workspace = NSWorkspace.shared
    let icon = workspace.icon(forFile: "/System/Applications/System Settings.app")
    // A 256 pixel image is enough for the 96 point icon on a Retina display.
    let small = NSImage(size: NSSize(width: 256, height: 256), flipped: false) { rect in
        icon.draw(in: rect)
        return true
    }
    guard workspace.setIcon(small, forFile: link.path, options: []) else {
        fail("Finder could not set the System Settings icon.")
    }
}

guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2,
                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let context = NSGraphicsContext(bitmapImageRep: rep) else { fail("Could not draw the installer.") }
NSGraphicsContext.current = context
let transform = NSAffineTransform()
transform.scale(by: 2)
transform.concat()
let green = NSColor(srgbRed: 0.10, green: 0.34, blue: 0.26, alpha: 1)
let ink = NSColor(srgbRed: 0.17, green: 0.23, blue: 0.21, alpha: 1)
let mist = NSColor(srgbRed: 0.94, green: 0.97, blue: 0.95, alpha: 1)
NSGradient(starting: mist, ending: .white)?.draw(in: NSRect(origin: .zero, size: size), angle: 90)

// Positions count down from the top, as in the Finder script. Never crop an instruction.
func text(_ line: String, top: CGFloat, left: CGFloat? = nil, font: CGFloat, weight: NSFont.Weight,
          color: NSColor = ink, emphasis: String? = nil) {
    let label = NSMutableAttributedString(string: line, attributes: [
        .font: NSFont.systemFont(ofSize: font, weight: weight), .foregroundColor: color
    ])
    if let emphasis {
        label.addAttribute(.font, value: NSFont.systemFont(ofSize: font, weight: .semibold),
                           range: (line as NSString).range(of: emphasis))
    }
    let x = left ?? (size.width - label.size().width) / 2
    guard x >= 20, x + label.size().width <= (left == nil ? 580 : 397) else {
        fail("The installer has no room for " + line)
    }
    label.draw(at: NSPoint(x: round(x), y: size.height - top - ceil(label.size().height)))
}

text("Install Nib", top: 26, font: 28, weight: .bold, color: green)
text("Drag Nib to Applications, then open it from there.", top: 70, font: 15, weight: .regular,
     emphasis: "Applications")

// The two 96 point icons share the arrow's centre line.
let y = size.height - 169
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 254, y: y))
arrow.line(to: NSPoint(x: 346, y: y))
arrow.move(to: NSPoint(x: 331, y: y + 13))
arrow.line(to: NSPoint(x: 346, y: y))
arrow.line(to: NSPoint(x: 331, y: y - 13))
arrow.lineWidth = 4
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
green.withAlphaComponent(0.73).setStroke()
arrow.stroke()

if needsHelp {
    green.withAlphaComponent(0.18).setFill()
    NSRect(x: 40, y: size.height - 272, width: 520, height: 1).fill()
    text("Having trouble opening Nib?", top: 302, left: 44, font: 17, weight: .semibold, color: green)
    text("If macOS can’t verify Nib, click Done.", top: 338, left: 44, font: 14, weight: .regular, emphasis: "Done")
    text("Double-click Privacy & Security, then click", top: 360, left: 44, font: 14, weight: .regular, emphasis: "Privacy & Security")
    text("Open Anyway next to Nib.", top: 382, left: 44, font: 14, weight: .regular, emphasis: "Open Anyway")
}

rep.size = size
guard let png = rep.representation(using: .png, properties: [:]) else { fail("Could not save the background.") }
try png.write(to: root.appendingPathComponent(".background/background.png"))
