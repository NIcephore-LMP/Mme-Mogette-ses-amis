import AppKit

enum Anim: String, CaseIterable {
    case sit, walk, run, stretch, sleep, rear, back
}

/// Charge les images de chaque animation.
/// Si des PNG personnalisés existent (ex. `walk_0.png`, `walk_1.png`…) dans
/// `Mme Mogette.app/Contents/Resources/Sprites/` ou
/// `~/Library/Application Support/MmeMogette/Sprites/`, ils remplacent les sprites provisoires.
final class SpriteLibrary {
    private(set) var frames: [Anim: [CGImage]] = [:]
    let yarn: CGImage
    let heart: CGImage
    let zee: CGImage
    /// Hauteur de référence (en pixels d'art) utilisée pour calculer l'échelle à l'écran.
    let artHeight: Int

    init(palette: PixelPalette = .mogette) {
        for anim in Anim.allCases {
            frames[anim] = Self.loadCustom(anim) ?? CatArt.frames(anim).map { PixelArt.image($0, palette: palette) }
        }
        yarn = PixelArt.image(CatArt.yarn, palette: palette)
        heart = PixelArt.image(CatArt.heart, palette: palette)
        zee = PixelArt.image(CatArt.zee, palette: palette)
        artHeight = frames[.sit]?.first?.height ?? 16
    }

    func frame(_ anim: Anim, _ index: Int) -> CGImage {
        let list = frames[anim] ?? []
        return list[((index % list.count) + list.count) % list.count]
    }

    func count(_ anim: Anim) -> Int { frames[anim]?.count ?? 1 }

    static var customDirectories: [URL] {
        var dirs: [URL] = []
        if let res = Bundle.main.resourceURL { dirs.append(res.appendingPathComponent("Sprites")) }
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            dirs.append(support.appendingPathComponent("MmeMogette/Sprites"))
        }
        return dirs
    }

    private static func loadCustom(_ anim: Anim) -> [CGImage]? {
        for dir in customDirectories.reversed() { // Application Support a priorité
            var images: [CGImage] = []
            while let img = PixelArt.load(dir.appendingPathComponent("\(anim.rawValue)_\(images.count).png")) {
                images.append(img)
            }
            if !images.isEmpty { return images }
        }
        return nil
    }

    /// Planche de contrôle : toutes les images agrandies, une animation par ligne.
    func contactSheet(zoom: Int = 8) -> CGImage {
        let rows = Anim.allCases.map { frames[$0] ?? [] }
        let cellW = (rows.flatMap { $0 }.map(\.width).max() ?? 24) * zoom + 16
        let cellH = (rows.flatMap { $0 }.map(\.height).max() ?? 16) * zoom + 16
        let cols = rows.map(\.count).max() ?? 1
        let ctx = CGContext(data: nil, width: cols * cellW, height: rows.count * cellH, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(NSColor(hex: 0xDDE3EA).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: cols * cellW, height: rows.count * cellH))
        ctx.interpolationQuality = .none
        for (r, imgs) in rows.enumerated() {
            for (c, img) in imgs.enumerated() {
                let y = (rows.count - 1 - r) * cellH + 8
                ctx.draw(img, in: CGRect(x: c * cellW + 8, y: y, width: img.width * zoom, height: img.height * zoom))
            }
        }
        return ctx.makeImage()!
    }
}
