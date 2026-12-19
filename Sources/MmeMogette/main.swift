import AppKit

let args = CommandLine.arguments

// `MmeMogette --export-sprites <dossier>` : exporte une planche de contrôle des sprites (PNG).
if let i = args.firstIndex(of: "--export-sprites"), i + 1 < args.count {
    let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let library = SpriteLibrary()
    PixelArt.writePNG(library.contactSheet(), to: dir.appendingPathComponent("planche.png"))
    print("Planche écrite dans \(dir.path)/planche.png")
    exit(0)
}

// `MmeMogette --proposals <dossier>` : planche des propositions de tête.
if let i = args.firstIndex(of: "--proposals"), i + 1 < args.count {
    let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let options: [(String, CatRenderer.Style)] = [
        ("A · trois-quarts, yeux en amande", .init(view: .threeQuarter, eyes: .almond)),
        ("B · trois-quarts, yeux ronds", .init(view: .threeQuarter, eyes: .round)),
        ("C · de face, yeux en amande", .init(view: .front, eyes: .almond)),
        ("D · de face, yeux ronds", .init(view: .front, eyes: .round)),
        ("E · de profil, yeux en amande", .init(view: .profile, eyes: .almond)),
    ]
    let zoom = 4
    let cellW = CatRenderer.PW * zoom, cellH = CatRenderer.PH * zoom, label = 56
    let headZoom = 8, headBox = 26 * CatRenderer.K
    let width = cellW * 3 + 64, height = options.count * (cellH + label) + 24
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let g = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = g
    g.imageInterpolation = .none
    NSColor(hex: 0xE4E8EE).setFill(); NSRect(x: 0, y: 0, width: width, height: height).fill()
    for (row, (name, style)) in options.enumerated() {
        CatRenderer.style = style
        let sit = CatRenderer.render(CatRenderer.sit(tail: 0, closed: false))
        let walk = CatRenderer.render(CatRenderer.quadruped(CatRenderer.walk(0.125)))
        let top = height - 12 - row * (cellH + label)
        (name as NSString).draw(at: NSPoint(x: 16, y: top - 40),
                                withAttributes: [.font: NSFont.boldSystemFont(ofSize: 30), .foregroundColor: NSColor(hex: 0x26313F)])
        let y = top - label - cellH
        g.cgContext.interpolationQuality = .none
        g.cgContext.draw(sit, in: CGRect(x: 16, y: y, width: cellW, height: cellH))
        g.cgContext.draw(walk, in: CGRect(x: 32 + cellW, y: y, width: cellW, height: cellH))
        // Gros plan sur la tête (assise)
        let hx = Int(40 * Double(CatRenderer.K)) - headBox / 2, hy = CatRenderer.PH - Int(33.5 * Double(CatRenderer.K)) - headBox / 2
        if let crop = sit.cropping(to: CGRect(x: hx, y: max(0, hy), width: headBox, height: headBox)) {
            let side = cellH; _ = headZoom
            g.cgContext.draw(crop, in: CGRect(x: 48 + cellW * 2, y: y + (cellH - side) / 2, width: side, height: side))
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("propositions.png"))
    print("Propositions écrites dans \(dir.path)/propositions.png")
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
