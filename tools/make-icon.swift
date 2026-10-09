// Turns a square artwork image into a compact macOS .iconset.
// Usage: swift tools/make-icon.swift <artwork> <out.iconset> [master.jpg] [--large]
//
// Size-conscious on purpose: one PNG per pixel size, no duplicate 32/256 slots, and nothing
// above 256 px unless --large is passed (the Dock and Finder lists never need more; a 512 px
// photo PNG alone would be ~70% of the file).
import AppKit

let large = CommandLine.arguments.contains("--large")
let args = CommandLine.arguments.filter { $0 != "--large" }
guard args.count >= 3, let art = NSImage(contentsOfFile: args[1]),
      let cg = art.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    print("usage: make-icon <artwork> <out.iconset> [master.jpg]"); exit(1)
}

// Square crop around the subject (the sweeper sits slightly below centre in the artwork).
let side = Double(min(cg.width, cg.height)) * 0.70
let cx = Double(cg.width) * 0.483, cy = Double(cg.height) * 0.508
let crop = cg.cropping(to: CGRect(x: cx - side / 2, y: cy - side / 2, width: side, height: side))!

func render(_ px: Int, masked: Bool, image: CGImage = crop) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high
    let s = CGFloat(px)
    var shape = CGRect(x: 0, y: 0, width: s, height: s)
    if masked {
        // Apple's icon grid: an 824/1024 rounded square with a soft shadow below it.
        shape = shape.insetBy(dx: s * 100 / 1024, dy: s * 100 / 1024)
        let path = NSBezierPath(roundedRect: shape, xRadius: shape.width * 0.225, yRadius: shape.width * 0.225)
        if px >= 64 {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
            shadow.shadowOffset = NSSize(width: 0, height: -s * 10 / 1024)
            shadow.shadowBlurRadius = s * 22 / 1024
            shadow.set()
            NSColor.black.setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        path.addClip()
    }
    ctx.cgContext.draw(image, in: shape)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let out = URL(fileURLWithPath: args[2])
try? FileManager.default.removeItem(at: out)
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let slots = [(16, "icon_16x16"), (32, "icon_16x16@2x"), (64, "icon_32x32@2x"),
             (128, "icon_128x128"), (256, "icon_128x128@2x")] + (large ? [(512, "icon_256x256@2x")] : [])
for (px, name) in slots {
    let png = render(px, masked: true).representation(using: .png, properties: [:])!
    try! png.write(to: out.appendingPathComponent(name + ".png"))
}

// Optional: the full artwork at 1024 px as a small JPEG, kept in the repo so the icon can be
// regenerated later (`swift tools/make-icon.swift assets/icon-source.jpg build/AppIcon.iconset`).
if args.count >= 4 {
    let jpg = render(1024, masked: false, image: cg).representation(using: .jpeg, properties: [.compressionFactor: 0.7])!
    try! jpg.write(to: URL(fileURLWithPath: args[3]))
}
print("wrote \(slots.count) sizes to \(out.path)")
