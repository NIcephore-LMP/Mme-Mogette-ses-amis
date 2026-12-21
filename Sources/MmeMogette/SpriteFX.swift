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
        var box: (Int, Int, Int, Int) { bounds(in: 0..<h) }

        func bounds(in rows: Range<Int>) -> (Int, Int, Int, Int) {
            var x0 = w, y0 = h, x1 = 0, y1 = 0
            for y in rows { for x in 0..<w where p[(y * w + x) * 4 + 3] > 40 {
                x0 = min(x0, x); x1 = max(x1, x + 1); y0 = min(y0, y); y1 = max(y1, y + 1)
            }}
            return x1 > x0 ? (x0, y0, x1, y1) : (0, 0, w, h)
        }
        // Centre horizontal de la tête dans la moitié haute de la toile assise.
        var headCenterX: Double {
            let (left, _, right, _) = bounds(in: 0..<max(1, h / 2))
            return Double(left + right) / 2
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

    /// Une palette commune à toutes les poses évite les changements de teinte en mouvement.
    static func pixelPortrait(_ image: CGImage, companion: Companion, block: Int, pose: Anim, index: Int, colorVersion: PixelColorVersion,
                              faceBounds: (Int, Int, Int, Int)? = nil, seatedHeadX: Double? = nil) -> CGImage {
        let swatches: [Int]
        switch companion {
        case .archie:
            swatches = [0x211c23, 0x33262b, 0x473238, 0x58403d, 0x714e43, 0x886354,
               0xa57e69, 0xc39d85, 0xe7cbbc, 0x925332, 0xd98939, 0xf3bd64]
        case .maurice:
            swatches = [0x382e35, 0x5d494a, 0x79594e, 0x977260, 0xb48e73, 0xcba68a,
               0xdfbea1, 0xedd0b2, 0xf5dfc4, 0xffecd4, 0x736e7a, 0x969da6,
               0xb58279, 0xdba898]
        case .mogette:
            swatches = [0x231e21, 0x393137, 0x504348, 0x665654, 0x806c66,
                        0x9a857c, 0xb59e91, 0xd2bdac, 0xeddbca, 0x91694e,
                        0xb68866, 0xd3a780, 0xe9c5a1]
        }
        // La sélection des pixels reste basée sur la palette d’origine pour
        // conserver exactement le placement des ombres, des taches et des iris.
        let tones: [Int: Int]
        switch (companion, colorVersion) {
        case (.archie, .v2):
            tones = [0x211c23: 0x1b1713, 0x33262b: 0x2d2119, 0x473238: 0x402c20,
                     0x58403d: 0x523a29, 0x714e43: 0x694831, 0x886354: 0x865e40,
                     0xa57e69: 0xa67a53, 0xc39d85: 0xc39974, 0xe7cbbc: 0xe2c3a9,
                     0x16141a: 0x171614, 0x423e46: 0x39362f]
        case (.mogette, .v2):
            tones = [0x231e21: 0x1b1a18, 0x393137: 0x2c2925, 0x504348: 0x403b34,
                     0x665654: 0x574e42, 0x806c66: 0x726556, 0x9a857c: 0x8e7d6a,
                     0xb59e91: 0xaa9580, 0xd2bdac: 0xcab39b, 0xeddbca: 0xe8d4bc,
                     0x91694e: 0x855a39, 0xb68866: 0xad784e, 0xd3a780: 0xce9869,
                     0xe9c5a1: 0xe7bb90]
        case (.archie, .v1):
            tones = [0x211c23: 0x221f1c, 0x33262b: 0x342b24, 0x473238: 0x48392f,
                         0x58403d: 0x594638, 0x714e43: 0x705543, 0x886354: 0x896a55,
                         0xa57e69: 0xa38369, 0x16141a: 0x171614, 0x423e46: 0x45413c]
        case (.mogette, .v1):
            tones = [0x231e21: 0x23211e, 0x393137: 0x393630, 0x504348: 0x504b43,
                         0x665654: 0x665e53, 0x806c66: 0x807569, 0x9a857c: 0x998e81,
                         0xb59e91: 0xb3a697]
        case (_, .original), (.maurice, _):
            tones = [:]
        }
        let colors = swatches.map { SIMD3<Int>($0 >> 16, ($0 >> 8) & 255, $0 & 255) }
        let src = Bitmap(image)
        var dst = Bitmap(w: src.w, h: src.h)
        let archie = companion == .archie
        // Centre du regard dans la silhouette visible de chaque pose.
        let gaze: (Double, Double)
        if companion == .mogette {
            switch pose {
            case .sit, .blink, .paw: gaze = (0.68, 0.25)
            case .walk: gaze = (0.91, 0.33)
            case .run: gaze = (0.92, 0.29)
            case .rear: gaze = (0.71, 0.21)
            case .back: gaze = (0.90, 0.41)
            case .stretch: gaze = (0.76, 0.47)
            case .sleep: gaze = (0.77, 0.62)
            case .lick: gaze = (0.84, 0.29)
            case .crouch: gaze = (0.91, 0.44)
            }
        } else {
            switch pose {
            case .sit, .blink, .paw: gaze = archie ? (0.63, 0.22) : (0.61, 0.245)
            case .walk: gaze = archie ? (0.91, 0.30) : (0.86, 0.32)
            case .run:
                let positions = archie ? [(0.92, 0.24), (0.91, 0.24), (0.83, 0.26), (0.92, 0.30)]
                                      : [(0.87, 0.37), (0.86, 0.32), (0.90, 0.32), (0.85, 0.31)]
                gaze = positions[index % positions.count]
            case .rear: gaze = archie ? (0.62, 0.15) : (0.61, 0.13)
            case .back: gaze = archie ? (0.924, 0.70) : (0.77, 0.29)
            case .stretch: gaze = archie ? (0.74, 0.55) : (0.75, 0.54)
            case .sleep: gaze = archie ? (0.85, 0.73) : (0.72, 0.67)
            case .lick: gaze = archie ? (0.83, 0.31) : (0.79, 0.33)
            case .crouch: gaze = archie ? (0.91, 0.55) : (0.86, 0.53)
            }
        }
        let (left, top, right, bottom) = faceBounds ?? src.box
        var cx = Double(left) + Double(right - left) * gaze.0
        if let seatedHeadX {
            cx += src.headCenterX - seatedHeadX
        }
        let cy = Double(top) + Double(bottom - top) * gaze.1
        let scale = Double(src.h) / 276
        let eyeSwatches = companion == .mogette
            ? [0x161719, 0x525d57, 0x88998f, 0xb0c3b6, 0xd5e0d4, 0xf5f2e7]
            : [0x16141a, 0x423e46, 0x637284, 0xa2b4c3, 0xf9f3de]
        let facialColors = colors + eyeSwatches.map {
            SIMD3<Int>($0 >> 16, ($0 >> 8) & 255, $0 & 255)
        }
        var replacements: [SIMD3<Int>: SIMD3<Int>] = [:]
        for (old, new) in tones {
            let key = SIMD3(old >> 16, (old >> 8) & 255, old & 255)
            replacements[key] = SIMD3(new >> 16, (new >> 8) & 255, new & 255)
        }
        func paint(_ rows: Range<Int>, _ cols: Range<Int>, palette: [SIMD3<Int>]) {
            var rgb = SIMD3<Int>.zero
            var alpha = 0
            var amber = SIMD3<Int>.zero, amberCount = 0
            for yy in rows { for xx in cols {
                let i = (yy * src.w + xx) * 4
                let color = SIMD3(Int(src.p[i]), Int(src.p[i+1]), Int(src.p[i+2]))
                rgb = rgb &+ color
                // Les petits iris cuivrés doivent rester visibles sur la grille.
                if companion == .archie, color.x > 145, color.y - color.z > 36, color.x - color.z > 85 {
                    amber = amber &+ color
                    amberCount += 1
                }
                alpha += Int(src.p[i+3])
            }}
            guard alpha >= rows.count * cols.count * 112 else { return }
            let sample = amberCount >= max(1, rows.count * cols.count / 4)
                ? amber / amberCount : (rgb &* 255) / alpha
            var nearest = colors[0], best = Int.max
            for color in palette {
                let d = sample &- color
                let distance = 2*d.x*d.x + 3*d.y*d.y + d.z*d.z
                if distance < best { best = distance; nearest = color }
            }
            nearest = replacements[nearest] ?? nearest
            for yy in rows { for xx in cols {
                let i = (yy * dst.w + xx) * 4
                dst.p[i] = UInt8(nearest.x)
                dst.p[i+1] = UInt8(nearest.y)
                dst.p[i+2] = UInt8(nearest.z)
                dst.p[i+3] = 255
            }}
        }

        for y in stride(from: 0, to: src.h, by: block) {
            for x in stride(from: 0, to: src.w, by: block) {
                let dx = (Double(x) + Double(block)/2 - cx) / scale
                let dy = (Double(y) + Double(block)/2 - cy) / scale
                let inFace = dx*dx/(44*44) + dy*dy/(31*31) < 1
                let inEyes = dx*dx/(29*29) + dy*dy/(12*12) < 1
                let step = inEyes ? max(1, block/4) : inFace ? max(1, block/2) : block
                let endY = min(y + block, src.h), endX = min(x + block, src.w)
                for yy in stride(from: y, to: endY, by: step) {
                    for xx in stride(from: x, to: endX, by: step) {
                        paint(yy..<min(yy+step, endY), xx..<min(xx+step, endX),
                              palette: inEyes ? facialColors : colors)
                    }
                }
            }
        }
        return dst.image()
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

    /// Marche fabriquée à partir d'un seul dessin : on repère les pattes (colonnes séparées
    /// sous le ventre) et on les fait osciller chacune à son tour, avec le dos qui ondule.
    static func synthWalk(_ sources: [CGImage]) -> [CGImage]? {
        // Choisit le dessin aux pattes les plus regroupées (posture neutre).
        func legSpread(_ b: Bitmap) -> Int {
            let (_, y0, _, y1) = b.box; let y = y1 - max(1, (y1 - y0) / 10)
            var lo = b.w, hi = 0
            for x in 0..<b.w where b.p[(y * b.w + x) * 4 + 3] > 100 { lo = min(lo, x); hi = max(hi, x) }
            return hi - lo
        }
        let bitmaps = sources.map { Bitmap($0) }
        // Le dessin où le plus de pieds touchent le sol (pattes bien distinctes), puis le plus regroupé.
        func feet(_ b: Bitmap) -> Int {
            let (x0, y0, x1, y1) = b.box; let y = y1 - max(2, (y1 - y0) / 20)
            var n = 0, on = false
            for x in x0...x1 { let o = x < x1 && b.p[(y * b.w + x) * 4 + 3] > 100; if o && !on { n += 1 }; on = o }
            return n
        }
        guard let b = bitmaps.max(by: { (feet($0), -legSpread($0)) < (feet($1), -legSpread($1)) }) else { return nil }
        let (bx0, by0, bx1, by1) = b.box
        let H = by1 - by0
        func runs(_ y: Int) -> [(Int, Int)] {
            var r: [(Int, Int)] = []; var start = -1
            for x in bx0...bx1 {
                let on = x < bx1 && b.p[(y * b.w + x) * 4 + 3] > 100
                if on && start < 0 { start = x }
                if !on && start >= 0 { if x - start >= 2 { r.append((start, x)) }; start = -1 }
            }
            return r
        }
        // Haut des pattes : on remonte depuis le sol tant que les pattes restent séparées.
        var legTop = by1 - 1
        var y = by1 - max(2, H / 20)
        let footRuns = runs(y)
        guard footRuns.count >= 2 else { return nil }
        while y > by0 + H / 3 {
            if runs(y).count < 2 { break }
            legTop = y; y -= 1
        }
        legTop += max(1, H / 40)
        // Chaque patte : sa colonne aux pieds, élargie un peu.
        let legs = footRuns.filter { $0.1 - $0.0 < (bx1 - bx0) / 3 }
        guard legs.count >= 2 else { return nil }
        let legLen = Double(by1 - legTop)
        let midX = Double(bx0 + bx1) / 2
        // Phases : les pattes arrière (gauche) et avant (droite) alternent, en diagonale.
        let phases: [Double] = legs.enumerated().map { i, l in
            let front = Double(l.0 + l.1) / 2 > midX
            let inPair = legs.filter { (Double($0.0 + $0.1) / 2 > midX) == front }.firstIndex { $0 == l } ?? 0
            return (front ? 0.25 : 0) + (inPair % 2 == 0 ? 0 : 0.5) + Double(i) * 0
        }
        let n = 12
        let amp = legLen * 0.36          // amplitude du pas au niveau du pied
        let lift = legLen * 0.16
        return (0..<n).map { f in
            let t = Double(f) / Double(n)
            let bob = (0.5 - 0.5 * cos(t * 4 * .pi)) * Double(H) * 0.012
            var dst = Bitmap(w: b.w, h: b.h)
            for yy in 0..<b.h { for xx in 0..<b.w {
                let x = Double(xx) + 0.5, y = Double(yy) + 0.5
                var c = (0.0, 0.0, 0.0, 0.0)
                if y < Double(legTop) + 0.5 {
                    // Corps : léger rebond, la queue ondule.
                    var sx = x
                    if x < Double(bx0) + Double(bx1 - bx0) * 0.25 {
                        let k = 1 - (x - Double(bx0)) / (Double(bx1 - bx0) * 0.25)
                        sx = x; let sy = y + bob - sin(t * 2 * .pi) * k * k * Double(H) * 0.03
                        c = b.sample(sx, sy)
                    } else { c = b.sample(sx, y + bob) }
                } else {
                    // Pattes : chaque patte pivote depuis le haut ; le pied se lève quand il avance.
                    let s = (y - Double(legTop)) / max(1, legLen)
                    for (i, l) in legs.enumerated() {
                        let ph = (t + phases[i]) * 2 * .pi
                        let dx = sin(ph) * amp * pow(s, 1.25)
                        let up = max(0, cos(ph)) * lift * s
                        let sx = x - dx
                        if sx >= Double(l.0) - 1 && sx <= Double(l.1) + 1 {
                            let cc = b.sample(sx, (y + up + bob * (1 - s)))
                            if cc.3 > c.3 { c = cc }
                        }
                    }
                    // Ventre / fourrure non attribués à une patte : restent en place.
                    // Haut des cuisses / fourrure du ventre : reste en place et s'estompe vers le bas,
                    // ce qui bouche les trous laissés par les pattes qui bougent.
                    if c.3 < 250 && s < 0.2 {
                        let cc = b.sample(x, y + bob)
                        let fade = 1 - smooth(0.06, 0.2, s)
                        let a = cc.3 * fade
                        if a > c.3 {
                            let k = 1 - c.3 / 255
                            c = (c.0 + cc.0 * fade * k, c.1 + cc.1 * fade * k, c.2 + cc.2 * fade * k, c.3 + a * k)
                        }
                    }
                }
                let i = (yy * b.w + xx) * 4
                dst.p[i] = UInt8(min(255, c.0)); dst.p[i+1] = UInt8(min(255, c.1)); dst.p[i+2] = UInt8(min(255, c.2)); dst.p[i+3] = UInt8(min(255, c.3))
            }}
            return dst.image()
        }
    }

    static func smooth(_ e0: Double, _ e1: Double, _ v: Double) -> Double {
        let t = min(1, max(0, (v - e0) / (e1 - e0))); return t * t * (3 - 2 * t)
    }

    static func enrich(_ frames: inout [Anim: [CGImage]]) {
        // Marche synthétique désactivée (refusée) : on garde les 8 dessins de la planche.
        // if let w = frames[.walk], !w.isEmpty, let walk = synthWalk(w) { frames[.walk] = walk }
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
        // Debout : elle se penche d'un côté en se balançant (le haut du corps pivote sur les hanches).
        if let f = frames[.rear], f.count == 1 {
            let b = Bitmap(f[0]); let (x0, y0, x1, y1) = b.box
            let px = Double(x0 + x1) / 2, py = Double(y1) - Double(y1 - y0) * 0.12
            let n = 16
            frames[.rear] = (0..<n).map { i in
                let deg = 5.5 + 3.5 * sin(Double(i) / Double(n) * 2 * .pi)   // toujours penchée, plus ou moins
                let a = deg * .pi / 180
                return warp(b, width: Int(Double(b.w) * 1.15)) { x, y in
                    // poids : 0 aux pieds, 1 au-dessus des hanches
                    let k = smooth(py + Double(y1 - y0) * 0.04, py - Double(y1 - y0) * 0.1, y)
                    let ang = a * k
                    let dx = x - px, dy = y - py
                    return (px + dx * cos(ang) - dy * sin(ang), py + dx * sin(ang) + dy * cos(ang))
                }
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
