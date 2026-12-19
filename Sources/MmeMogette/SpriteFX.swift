import CoreGraphics

/// Animations dérivées des dessins importés : une planche ChatGPT n'a souvent
/// qu'une image par pose, on la fait vivre par de petites déformations.
enum SpriteFX {
    struct Bitmap {
        var w: Int, h: Int, p: [UInt8]   // RGBA prémultiplié, rangée 0 = haut
        init(_ img: CGImage) {
            w = img.width; h = img.height; p = [UInt8](repeating: 0, count: w * h * 4)
            let ctx = CGContext(data: &p, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        init(w: Int, h: Int) { self.w = w; self.h = h; p = [UInt8](repeating: 0, count: w * h * 4) }
        func image() -> CGImage {
            var q = p
            let ctx = CGContext(data: &q, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            return ctx.makeImage()!
        }
        /// Boîte englobante des pixels visibles (x0, y0 haut, x1, y1 bas exclus).
        var box: (Int, Int, Int, Int) {
            var x0 = w, y0 = h, x1 = 0, y1 = 0
            for y in 0..<h { for x in 0..<w where p[(y * w + x) * 4 + 3] > 40 {
                x0 = min(x0, x); x1 = max(x1, x + 1); y0 = min(y0, y); y1 = max(y1, y + 1)
            }}
            return x1 > x0 ? (x0, y0, x1, y1) : (0, 0, w, h)
        }
        /// Échantillonnage bilinéaire.
        func sample(_ x: Double, _ y: Double) -> (Double, Double, Double, Double) {
            let fx = x - 0.5, fy = y - 0.5
            let x0 = Int(fx.rounded(.down)), y0 = Int(fy.rounded(.down))
            let tx = fx - Double(x0), ty = fy - Double(y0)
            var out = (0.0, 0.0, 0.0, 0.0)
            for (dx, dy, wgt) in [(0, 0, (1 - tx) * (1 - ty)), (1, 0, tx * (1 - ty)), (0, 1, (1 - tx) * ty), (1, 1, tx * ty)] {
                let xx = x0 + dx, yy = y0 + dy
                guard xx >= 0, yy >= 0, xx < w, yy < h, wgt > 0 else { continue }
                let i = (yy * w + xx) * 4
                out.0 += Double(p[i]) * wgt; out.1 += Double(p[i+1]) * wgt; out.2 += Double(p[i+2]) * wgt; out.3 += Double(p[i+3]) * wgt
            }
            return out
        }
    }

    /// Déforme une image : `map(x, y)` donne, pour un pixel de destination, la position source.
    static func warp(_ src: Bitmap, width: Int? = nil, _ map: (Double, Double) -> (Double, Double)) -> CGImage {
        var dst = Bitmap(w: width ?? src.w, h: src.h)
        let off = Double(dst.w - src.w) / 2
        for y in 0..<dst.h { for x in 0..<dst.w {
            let (sx, sy) = map(Double(x) + 0.5 - off, Double(y) + 0.5)
            let c = src.sample(sx, sy)
            let i = (y * dst.w + x) * 4
            dst.p[i] = UInt8(min(255, c.0.rounded())); dst.p[i+1] = UInt8(min(255, c.1.rounded()))
            dst.p[i+2] = UInt8(min(255, c.2.rounded())); dst.p[i+3] = UInt8(min(255, c.3.rounded()))
        }}
        return dst.image()
    }

    static func smooth(_ e0: Double, _ e1: Double, _ v: Double) -> Double {
        let t = min(1, max(0, (v - e0) / (e1 - e0))); return t * t * (3 - 2 * t)
    }

    static func enrich(_ frames: inout [Anim: [CGImage]]) {
        // Étirement en plusieurs temps : l'avant s'allonge, puis l'arrière, puis relâche.
        if let s = frames[.stretch], s.count == 1 {
            let b = Bitmap(s[0]); let (x0, _, x1, _) = b.box
            let pivot = Double(x0) + Double(x1 - x0) * 0.42      // vers les pattes arrière
            let wide = Int(Double(b.w) * 1.3)
            let steps: [(Double, Double)] = [(0, 0), (0.04, 0), (0.08, 0), (0.12, 0.02), (0.13, 0.06), (0.13, 0.09), (0.13, 0.09), (0.08, 0.05), (0.03, 0.02), (0, 0)]
            var out: [CGImage] = []
            if let stand = frames[.walk]?.first { out.append(stand) }
            for (front, back) in steps {
                out.append(warp(b, width: wide) { x, y in
                    let sx = x > pivot ? pivot + (x - pivot) / (1 + front) : pivot - (pivot - x) / (1 + back)
                    // L'avant s'abaisse un peu en s'allongeant (épaules vers le sol), pas les pattes.
                    let dip = front * 0.35 * Double(b.h) * smooth(pivot, Double(x1), x) * (1 - smooth(Double(b.h) * 0.75, Double(b.h), y))
                    return (sx, y - dip)
                })
            }
            if let stand = frames[.walk]?.first { out.append(stand) }
            frames[.stretch] = out
        }
        // Respiration (sommeil, sur le dos, assise) : le haut du corps gonfle doucement.
        func breathe(_ anim: Anim, amount: Double, count: Int) {
            guard let f = frames[anim], f.count == 1 else { return }
            let b = Bitmap(f[0]); let (_, y0, _, y1) = b.box
            frames[anim] = (0..<count).map { i in
                let s = 1 + amount * (0.5 - 0.5 * cos(Double(i) / Double(count) * 2 * .pi))
                return warp(b) { x, y in (x, Double(y1) - (Double(y1) - y) / s) }
            } + []
            _ = y0
        }
        breathe(.sleep, amount: 0.035, count: 8)
        breathe(.back, amount: 0.03, count: 6)
        breathe(.sit, amount: 0.012, count: 8)
        // Debout : léger balancement.
        if let f = frames[.rear], f.count == 1 {
            let b = Bitmap(f[0]); let (_, y0, _, y1) = b.box
            frames[.rear] = (0..<6).map { i in
                let a = sin(Double(i) / 6 * 2 * .pi) * 0.025
                return warp(b) { x, y in (x + a * (Double(y1) - y) * (Double(y1 - y0) > 0 ? 1 : 0), y) }
            }
        }
        // Toilette : la tête monte et descend le long de la patte.
        if let f = frames[.lick], f.count == 1 {
            let b = Bitmap(f[0]); let (_, y0, _, y1) = b.box
            let hgt = Double(y1 - y0)
            frames[.lick] = (0..<6).map { i in
                let d = sin(Double(i) / 6 * 2 * .pi) * hgt * 0.025
                return warp(b) { x, y in
                    let k = 1 - smooth(Double(y0) + hgt * 0.3, Double(y0) + hgt * 0.55, y)
                    return (x, y + d * k)
                }
            }
        }
        // Prête à bondir : l'arrière-train se dandine.
        if let f = frames[.crouch], f.count == 1 {
            let b = Bitmap(f[0]); let (x0, y0, x1, y1) = b.box
            frames[.crouch] = (0..<4).map { i in
                let d = sin(Double(i) / 4 * 2 * .pi) * Double(x1 - x0) * 0.015
                return warp(b) { x, y in
                    let k = 1 - smooth(Double(x0), Double(x0) + Double(x1 - x0) * 0.45, x)
                    let up = 1 - smooth(Double(y0) + Double(y1 - y0) * 0.6, Double(y1), y)
                    return (x - d * k * up, y)
                }
            }
        }
    }
}
