import AppKit

let args = CommandLine.arguments

// `MmeMogette --bulle-test <fichier.png>` : dessine une bulle d'exemple (contrôle visuel).
if let i = args.firstIndex(of: "--bulle-test"), i + 1 < args.count {
    let texte = PixelBubble.couper("Coucou ! Mme Mogette fait la sieste sur mon Dock, et toi ? Ça va bien ? à ce soir", largeur: 150)
    let img = PixelBubble.bulle([.init(texte: "Juliette", couleur: PixelBubble.pseudo)] + texte.map { .init(texte: $0, couleur: PixelBubble.encre) })
    PixelArt.writePNG(PixelArt.upscale(img, by: 4), to: URL(fileURLWithPath: args[i + 1]))
    exit(0)
}

// `MmeMogette --export-sprites <dossier>` : exporte une planche de contrôle des sprites (PNG).
if let i = args.firstIndex(of: "--export-sprites"), i + 1 < args.count {
    let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var companion = Companion.mogette
    if let c = args.firstIndex(of: "--companion"), c + 1 < args.count, let v = Companion(rawValue: args[c + 1]) { companion = v }
    var version: PixelColorVersion = args.contains("--palette-origine") ? .original : .v1
    if let i = args.firstIndex(of: "--palette"), i + 1 < args.count, let selected = PixelColorVersion(rawValue: args[i + 1]) {
        version = selected
    }
    let library = SpriteLibrary(companion: companion, pixelMode: args.contains("--pixel"), colorVersion: version)
    PixelArt.writePNG(library.contactSheet(), to: dir.appendingPathComponent("planche.png"))
    // Aperçu des poses clés, en grand.
    let picks: [(Anim, Int)] = [(.sit, 0), (.walk, 0), (.walk, 6), (.rear, 0), (.sleep, 0), (.lick, 0), (.back, 0), (.stretch, 5)]
    let imgs = picks.map { library.frame($0.0, $0.1) }
    let cw = imgs.map(\.width).max()!, ch = imgs.map(\.height).max()!
    let ctx = CGContext(data: nil, width: cw * 4, height: ch * 2, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(NSColor(hex: 0x3B4A63).cgColor); ctx.fill(CGRect(x: 0, y: 0, width: cw * 4, height: ch * 2))
    for (i, img) in imgs.enumerated() {
        ctx.draw(img, in: CGRect(x: (i % 4) * cw + (cw - img.width) / 2, y: (1 - i / 4) * ch, width: img.width, height: img.height))
    }
    PixelArt.writePNG(ctx.makeImage()!, to: dir.appendingPathComponent("apercu.png"))
    print("Planche écrite dans \(dir.path)/planche.png")
    exit(0)
}

// `MmeMogette --export-windows <dossier>` : images prêtes pour la version Windows
// (pixel art, palette V2), police pixel et réglages, à lancer depuis l'app construite.
if let i = args.firstIndex(of: "--export-windows"), i + 1 < args.count {
    let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
    let fm = FileManager.default
    try? fm.removeItem(at: dir)
    try? fm.createDirectory(at: dir.appendingPathComponent("police"), withIntermediateDirectories: true)
    var meta: [String: Any] = ["W": CatRenderer.W, "H": CatRenderer.H, "K": CatRenderer.K]
    var compagnons: [[String: Any]] = []
    for companion in Companion.allCases {
        let lib = SpriteLibrary(companion: companion, pixelMode: true, colorVersion: .v2)
        let sub = dir.appendingPathComponent(companion.rawValue)
        try? fm.createDirectory(at: sub, withIntermediateDirectories: true)
        var counts: [String: Int] = [:]
        for anim in Anim.allCases {
            counts[anim.rawValue] = lib.count(anim)
            for n in 0..<lib.count(anim) { PixelArt.writePNG(lib.frame(anim, n), to: sub.appendingPathComponent("\(anim.rawValue)_\(n).png")) }
        }
        if companion == .mogette {
            PixelArt.writePNG(lib.yarn, to: dir.appendingPathComponent("yarn.png"))
            PixelArt.writePNG(lib.heart, to: dir.appendingPathComponent("heart.png"))
            PixelArt.writePNG(lib.zee, to: dir.appendingPathComponent("zee.png"))
        }
        compagnons.append(["id": companion.rawValue, "nom": companion.name, "unitPixels": lib.unitPixels,
                           "artHeight": lib.artHeight, "isCustom": lib.isCustom, "frames": counts])
    }
    meta["compagnons"] = compagnons
    meta["police"] = PixelBubble.exporterPolice(vers: dir.appendingPathComponent("police"))
    let data = try! JSONSerialization.data(withJSONObject: meta, options: [.prettyPrinted, .sortedKeys])
    try! data.write(to: dir.appendingPathComponent("meta.json"))
    print("Export Windows écrit dans \(dir.path)")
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

// `MmeMogette --import-sheet planche.png [dossier] [--grid 4x4] [--map ...]`
if let i = args.firstIndex(of: "--import-sheet"), i + 1 < args.count {
    let sheet = URL(fileURLWithPath: args[i + 1])
    var out = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MmeMogette/Sprites")
    if i + 2 < args.count, !args[i + 2].hasPrefix("--") { out = URL(fileURLWithPath: args[i + 2], isDirectory: true) }
    var cols = 4, rows = 4, map = SheetImporter.defaultMap
    if let g = args.firstIndex(of: "--grid"), g + 1 < args.count {
        let p = args[g + 1].split(separator: "x").compactMap { Int($0) }
        if p.count == 2 { cols = p[0]; rows = p[1] }
    }
    if let m = args.firstIndex(of: "--map"), m + 1 < args.count { map = args[m + 1] }
    var match: String? = nil
    if let m = args.firstIndex(of: "--match"), m + 1 < args.count { match = args[m + 1] }
    do { try SheetImporter.run(sheet: sheet, out: out, cols: cols, rows: rows, map: map, matchHeightOf: match) }
    catch { print("Erreur : \(error.localizedDescription)"); exit(1) }
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
