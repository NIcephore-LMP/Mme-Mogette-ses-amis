import AppKit
import ImageIO
import UniformTypeIdentifiers

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

/// Couleurs du pelage, relevées sur les photos de Mme Mogette (écaille de tortue).
struct PixelPalette {
    var colors: [Character: NSColor]
    /// Teintes tirées au hasard (mais toujours au même endroit) pour le pelage marbré « b ».
    var tortie: [NSColor]
    /// Teintes de la queue grise touffue « g ».
    var tail: [NSColor]

    static let mogette = PixelPalette(
        colors: [
            "k": NSColor(hex: 0x17110F), // contour
            "B": NSColor(hex: 0x2B211D), // noir
            "O": NSColor(hex: 0xC27C45), // roux
            "c": NSColor(hex: 0xE8C49A), // crème (poitrail, patte)
            "w": NSColor(hex: 0xF4EEE6), // blanc
            "p": NSColor(hex: 0xE59CA2), // rose (nez, oreilles)
            "e": NSColor(hex: 0xD6B03A), // yeux ambre
            "r": NSColor(hex: 0xD94A4A), // pelote rouge
        ],
        tortie: [NSColor(hex: 0x2B211D), NSColor(hex: 0x3D2E27), NSColor(hex: 0x6E4C36),
                 NSColor(hex: 0xC27C45), NSColor(hex: 0xA8673B), NSColor(hex: 0x2B211D)],
        tail: [NSColor(hex: 0x8C837C), NSColor(hex: 0x6F6660), NSColor(hex: 0xA39A92), NSColor(hex: 0x8C837C)]
    )
}

enum PixelArt {
    /// Transforme un dessin ASCII (une chaîne par ligne) en image, 1 caractère = 1 pixel.
    static func image(_ rows: [String], palette: PixelPalette) -> CGImage {
        let h = rows.count
        let w = rows.map(\.count).max() ?? 1
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (ry, row) in rows.enumerated() {
            for (rx, ch) in row.enumerated() {
                guard let c = color(ch, rx, ry, palette) else { continue }
                ctx.setFillColor(c.cgColor)
                ctx.fill(CGRect(x: rx, y: h - 1 - ry, width: 1, height: 1))
            }
        }
        return ctx.makeImage()!
    }

    private static func color(_ ch: Character, _ x: Int, _ y: Int, _ palette: PixelPalette) -> NSColor? {
        switch ch {
        case "b": return palette.tortie[patch(x, y, cell: 3) % palette.tortie.count]
        case "g": return palette.tail[patch(x, y, cell: 2) % palette.tail.count]
        default: return palette.colors[ch]
        }
    }

    /// Bruit par cellules : des taches irrégulières mais identiques d'une image à l'autre.
    private static func patch(_ x: Int, _ y: Int, cell: Int) -> Int {
        let cx = (x + (y / cell) % 2) / cell, cy = y / cell
        var h = UInt32(truncatingIfNeeded: cx &* 73_856_093) ^ UInt32(truncatingIfNeeded: cy &* 19_349_663) ^ 0x5BD1_E995
        h ^= h >> 13; h = h &* 0x5BD1_E995; h ^= h >> 15
        return Int(h % 1000)
    }

    /// Agrandit une image sans lissage (pixels nets).
    static func upscale(_ img: CGImage, by factor: Int) -> CGImage {
        let w = img.width * factor, h = img.height * factor
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .none
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()!
    }

    static func load(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    static func writePNG(_ img: CGImage, to url: URL) {
        guard let dst = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dst, img, nil)
        CGImageDestinationFinalize(dst)
    }
}
