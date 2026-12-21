import AppKit

enum Companion: String, CaseIterable {
    case mogette, maurice, archie

    var name: String {
        switch self {
        case .mogette: return "Mme Mogette"
        case .maurice: return "M.Maurice"
        case .archie: return "Archie"
        }
    }

    var appearance: CompanionAppearance? {
        switch self {
        case .mogette, .archie: return nil
        case .maurice: return .maurice
        }
    }
}

enum PixelColorVersion: String, CaseIterable {
    case original = "Avant"
    case v1 = "V1"
    case v2 = "V2"

    static func saved(in defaults: UserDefaults) -> Self {
        if let key = defaults.string(forKey: "pixelColorVersion"), let version = Self(rawValue: key) {
            return version
        }
        if defaults.object(forKey: "originalPixelColors") != nil {
            return defaults.bool(forKey: "originalPixelColors") ? .original : .v1
        }
        return .v2
    }
}

enum Anim: String, CaseIterable {
    case sit, blink, walk, run, stretch, sleep, rear, back, lick, crouch, paw
}

/// Charge les images de chaque animation.
/// Si des PNG personnalisés existent (ex. `walk_0.png`, `walk_1.png`…) dans
/// `Mme Mogette et ses amis.app/Contents/Resources/Sprites/` ou
/// `~/Library/Application Support/MmeMogette/Sprites/`, ils remplacent les sprites provisoires.
final class SpriteLibrary {
    private(set) var frames: [Anim: [CGImage]] = [:]
    let yarn: CGImage
    let heart: CGImage
    let zee: CGImage
    /// Hauteur de référence (en pixels d'art) utilisée pour calculer l'échelle à l'écran.
    let artHeight: Int
    /// Pixels d'image par unité d'art (2 pour le dessin intégré, plus pour une planche importée).
    let unitPixels: Int
    /// Vrai si les images viennent d'une planche importée (illustration : lissage plutôt que pixels nets).
    let isCustom: Bool

    let pixelMode: Bool

    init(companion: Companion = .mogette, palette: PixelPalette = .mogette, pixelMode: Bool = false, colorVersion: PixelColorVersion = .v2) {
        self.pixelMode = pixelMode
        var custom = false
        // Un compagnon qui a sa propre planche (Sprites/<nom>/) l'utilise telle quelle ;
        // sinon il est dérivé de la planche de Mme Mogette par son apparence.
        let own = Self.hasOwnSprites(companion)
        for anim in Anim.allCases {
            if own, let imgs = Self.loadOwn(anim, companion: companion) {
                frames[anim] = imgs; custom = true; continue
            }
            let imported = Self.loadCustom(anim, companion: companion)
            let source = imported ?? CatRenderer.frames(anim)
            custom = custom || imported != nil
            if let appearance = companion.appearance {
                frames[anim] = source.enumerated().map { index, image in
                    appearance.frame(image, anim: anim, index: index, referencePose: imported != nil)
                }
            } else {
                frames[anim] = source
            }
        }
        isCustom = custom
        if custom { SpriteFX.enrich(&frames) }
        // Toutes les images partagent la même toile : sa largeur donne la résolution.
        unitPixels = max(1, (frames[.sit]?.first?.width ?? CatRenderer.PW) / CatRenderer.W)
        if self.pixelMode {
            let block = max(1, unitPixels * 2 / 3)
            let seated = frames[.sit]?.first.map(SpriteFX.Bitmap.init)
            let seatedBounds = seated?.box
            let seatedHeadX = seated?.headCenterX
            for anim in Anim.allCases {
                let sequence = frames[anim] ?? []
                frames[anim] = sequence.enumerated().map { index, image in
                    // L’étirement commence et finit par la pose de marche.
                    let standing = anim == .stretch && (index == 0 || index == sequence.count - 1) && sequence.count > 1
                    return SpriteFX.pixelPortrait(image, companion: companion, block: block,
                                                  pose: standing ? .walk : anim, index: index, colorVersion: colorVersion,
                                                  faceBounds: anim == .paw ? seatedBounds : nil,
                                                  seatedHeadX: anim == .paw ? seatedHeadX : nil)
                }
            }
        }
        yarn = CatRenderer.yarnImage()
        heart = PixelArt.image(CatArt.heart, palette: palette)
        zee = PixelArt.image(CatArt.zee, palette: palette)
        artHeight = CatRenderer.artHeight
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

    static func ownDirectories(_ c: Companion) -> [URL] {
        guard c != .mogette else { return [] }
        return customDirectories.reversed().map { $0.appendingPathComponent(c.rawValue) }
    }

    static func hasOwnSprites(_ c: Companion) -> Bool {
        ownDirectories(c).contains { FileManager.default.fileExists(atPath: $0.appendingPathComponent("sit_0.png").path) }
    }

    private static func loadOwn(_ anim: Anim, companion: Companion) -> [CGImage]? {
        for dir in ownDirectories(companion) {
            var images: [CGImage] = []
            while let img = PixelArt.load(dir.appendingPathComponent("\(anim.rawValue)_\(images.count).png")) { images.append(img) }
            if !images.isEmpty { return images }
        }
        return nil
    }

    private static func loadCustom(_ anim: Anim, companion: Companion) -> [CGImage]? {
        let directories = companion.appearance != nil
            ? [Bundle.main.resourceURL?.appendingPathComponent("Sprites")].compactMap { $0 }
            : Array(customDirectories.reversed())
        for dir in directories {
            var images: [CGImage] = []
            while let img = PixelArt.load(dir.appendingPathComponent("\(anim.rawValue)_\(images.count).png")) {
                images.append(img)
            }
            if !images.isEmpty { return images }
        }
        return nil
    }

    /// Planche de contrôle : toutes les images agrandies, une animation par ligne.
    func contactSheet(zoom: Int = 3) -> CGImage {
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
