import CoreGraphics

/// Une déclinaison transforme les pixels d'une pose de Mme Mogette en un autre chat.
/// Les yeux sont repérés automatiquement sur chaque image (iris vert-gris de Mme Mogette),
/// ce qui évite toute table de coordonnées à tenir à jour quand la planche change.
struct CompanionAppearance {
    typealias RGB = SIMD3<Double>

    /// Pelage : teinte en fonction de la luminosité d'origine (sombre → clair).
    let coat: [(Double, RGB)]
    /// Couleur des « points » (oreilles, masque, queue) mélangée au pelage.
    let points: RGB
    let pointsStrength: Double
    let iris: [(Double, RGB)]
    let outline: RGB
    /// Rayon (pixels) du lissage de la silhouette : efface les longues mèches.
    let smoothRadius: Int

    static let maurice = CompanionAppearance(
        coat: [(0, [150, 112, 86]), (60, [214, 184, 150]), (120, [236, 214, 182]), (190, [247, 233, 210]), (255, [255, 249, 236])],
        points: RGB(214, 140, 84), pointsStrength: 0.7,
        iris: [(0, [22, 48, 92]), (90, [58, 118, 196]), (170, [126, 184, 236]), (255, [214, 238, 255])],
        outline: RGB(104, 72, 54),
        smoothRadius: 0
    )

    static func ramp(_ stops: [(Double, RGB)], _ v: Double) -> RGB {
        let v = min(255, max(0, v))
        let i = stops.indices.dropFirst().first { stops[$0].0 >= v } ?? stops.count - 1
        let (lo, a) = stops[i - 1], (hi, b) = stops[i]
        return a + (b - a) * ((v - lo) / max(1, hi - lo))
    }

    /// Repères partagés de la planche de Mme Mogette, en pixels, origine en haut.
    private struct Face {
        let eye: CGPoint
        let otherEye: CGFloat?
        let nose: CGPoint
        let closed: Bool

        init(_ x: CGFloat, _ y: CGFloat, _ nx: CGFloat, _ ny: CGFloat,
             otherEye: CGFloat? = nil, closed: Bool = false) {
            eye = CGPoint(x: x, y: y)
            nose = CGPoint(x: nx, y: ny)
            self.otherEye = otherEye
            self.closed = closed
        }

        static func reference(_ anim: Anim, _ index: Int) -> Face {
            switch anim {
            case .sit: return Face(155, 101, 171, 113, otherEye: 186)
            case .blink: return Face(154, 102, 170, 113, otherEye: 189, closed: true)
            case .rear: return Face(156, 65, 170, 79, otherEye: 187)
            case .lick: return Face(199, 109, 210, 117, otherEye: 219, closed: true)
            case .sleep: return Face(210, 201, 231, 215, otherEye: 250, closed: true)
            case .stretch: return Face(251, 164, 277, 171, closed: true)  // planche recadrée : pattes plus coupées
            case .crouch: return Face(269, 196, 293, 208)
            case .back: return Face(289, 241, 306, 230)
            case .walk:
                let bob = 1.5 * sin(4 * .pi * Double(index) / 24)
                return Face(290, 146 + bob, 313, 157 + bob)
            case .run:
                let positions = [Face(279, 159, 301, 170), Face(276, 151, 296, 161),
                                 Face(272, 152, 293, 163), Face(274, 162, 296, 174)]
                return positions[index % positions.count]
            }
        }
    }

    /// Morphologie de M.Maurice : petites oreilles, nez court (face plate), tête plus ronde.
    /// Ne déplace pas les yeux, pour que leurs repères restent valables.
    static func reshape(_ b: SpriteFX.Bitmap, anim: Anim, index: Int, active: Bool) -> SpriteFX.Bitmap {
        guard active else { return b }
        let f = Face.reference(anim, index)
        let ex = Double(f.eye.x), ey = Double(f.eye.y)
        let profile = f.otherEye == nil
        let cx = profile ? ex - 8 : (ex + Double(f.otherEye!)) / 2
        let halfW = profile ? 30.0 : 34.0
        let earBase = ey - 13                      // au-dessus : les oreilles
        let upside = anim == .back                 // sur le dos : tête à l'envers
        var out = SpriteFX.Bitmap(w: b.w, h: b.h)
        for y in 0..<b.h { for x in 0..<b.w {
            var sx = Double(x) + 0.5, sy = Double(y) + 0.5
            let dxh = abs(sx - cx)
            let inHead = 1 - SpriteFX.smooth(halfW * 0.8, halfW * 1.3, dxh)
            if !upside {
                // Oreilles : tout ce qui dépasse au-dessus de la base est échantillonné plus haut → oreilles réduites.
                if sy < earBase { sy = earBase - (earBase - sy) * (1 + 2.5 * inHead) }
                // Face large : de face, les joues s'élargissent sous les yeux (les yeux ne bougent pas).
                if !profile {
                    let widen = 0.32 * SpriteFX.smooth(ey + 3, ey + 16, sy) * (1 - SpriteFX.smooth(ey + 30, ey + 42, sy))
                    let reach = 1 - SpriteFX.smooth(halfW * 1.1, halfW * 1.6, dxh)
                    sx = cx + (sx - cx) / (1 + widen * reach)
                }
                // Nez court : en profil, le museau est ramené vers l'œil.
                if profile && sx > ex + 3 {
                    let band = 1 - SpriteFX.smooth(14, 26, abs(sy - (ey + 6)))
                    sx = ex + 3 + (sx - ex - 3) * (1 + 0.55 * band)
                }
            }
            let c = b.sample(sx, sy)
            let i = (y * b.w + x) * 4
            out.p[i] = UInt8(min(255, c.0)); out.p[i+1] = UInt8(min(255, c.1)); out.p[i+2] = UInt8(min(255, c.2)); out.p[i+3] = UInt8(min(255, c.3))
        }}
        return out
    }

    func frame(_ image: CGImage, anim: Anim, index: Int, referencePose: Bool) -> CGImage {
        let src = Self.reshape(SpriteFX.Bitmap(image), anim: anim, index: index,
                               active: referencePose && image.width == 336 && image.height == 276)
        let w = src.w, h = src.h
        var out = src
        func rgb(_ i: Int) -> RGB {
            let a = Double(src.p[i + 3]) / 255
            return a > 0 ? RGB(Double(src.p[i]), Double(src.p[i + 1]), Double(src.p[i + 2])) / a : RGB(0, 0, 0)
        }

        // 1. Yeux : repères mesurés sur la planche de Mme Mogette (voir Face.reference).
        let bb = src.box
        let landmarks = referencePose && w == 336 && h == 276
        let face = Face.reference(anim, index)
        var eyes: [CGPoint] = []
        if landmarks {
            eyes.append(face.eye)
            if let o = face.otherEye { eyes.append(CGPoint(x: o, y: face.eye.y)) }
        }
        var eye = [Bool](repeating: false, count: w * h)
        if !face.closed {
            for e in eyes {
                for y in max(0, Int(e.y) - 8)...min(h - 1, Int(e.y) + 8) { for x in max(0, Int(e.x) - 8)...min(w - 1, Int(e.x) + 8) {
                    let dx = (Double(x) - e.x) / 7.5, dy = (Double(y) - e.y) / 7
                    guard dx * dx + dy * dy <= 1 else { continue }
                    let j = y * w + x
                    let c = rgb(j * 4)
                    if src.p[j * 4 + 3] > 200 && 0.3 * c.x + 0.55 * c.y + 0.15 * c.z > 62 && c.x - c.z < 28 { eye[j] = true }
                }}
            }
        }
        let en = Double(eyes.count)
        let head = eyes.isEmpty ? (0.0, 0.0) : (eyes.map { Double($0.x) }.reduce(0, +) / en, Double(eyes[0].y))
        let hasEyes = !eyes.isEmpty

        // Trous intérieurs (blancs supprimés au détourage : museau, doigts) : on les rebouche en crème.
        var outside = [Bool](repeating: false, count: w * h)
        var stack: [Int] = []
        for x in 0..<w { stack.append(x); stack.append((h - 1) * w + x) }
        for y in 0..<h { stack.append(y * w); stack.append(y * w + w - 1) }
        while let j = stack.popLast() {
            if outside[j] || src.p[j * 4 + 3] >= 40 { continue }
            outside[j] = true
            let x = j % w, y = j / w
            if x > 0 { stack.append(j - 1) }; if x < w - 1 { stack.append(j + 1) }
            if y > 0 { stack.append(j - w) }; if y < h - 1 { stack.append(j + w) }
        }
        // 2. Silhouette adoucie : ouverture morphologique (érosion puis dilatation) de l'alpha.
        var mask = [UInt8](repeating: 0, count: w * h)
        for j in 0..<(w * h) { mask[j] = (src.p[j * 4 + 3] > 90 || !outside[j]) ? 1 : 0 }
        func morph(_ m: [UInt8], _ r: Int, erode: Bool) -> [UInt8] {
            // passe horizontale puis verticale (élément carré)
            var tmp = m, res = m
            for y in 0..<h { for x in 0..<w {
                var v: UInt8 = erode ? 1 : 0
                for k in max(0, x - r)...min(w - 1, x + r) { if erode { v &= m[y * w + k] } else { v |= m[y * w + k] } }
                tmp[y * w + x] = v
            }}
            for y in 0..<h { for x in 0..<w {
                var v: UInt8 = erode ? 1 : 0
                for k in max(0, y - r)...min(h - 1, y + r) { if erode { v &= tmp[k * w + x] } else { v |= tmp[k * w + x] } }
                res[y * w + x] = v
            }}
            return res
        }
        let r = smoothRadius
        let opened = r > 0 ? morph(morph(mask, r, erode: true), r, erode: false) : mask
        let box = bb
        let bw = Double(box.2 - box.0)

        for y in 0..<h { for x in 0..<w {
            let j = y * w + x, i = j * 4
            var a = Double(src.p[i + 3]) / 255
            if a < 0.16 && !outside[j] && y > box.1 && y < box.3 {
                let fill = RGB(250, 240, 222)
                for k in 0..<3 { out.p[i + k] = UInt8(fill[k]) }; out.p[i + 3] = 255; continue
            }
            guard a > 0 else { continue }
            if opened[j] == 0 && outside[j] { a *= 0.0 }          // mèche fine supprimée
            guard a > 0 else { for k in 0..<4 { out.p[i + k] = 0 }; continue }
            let c = rgb(i)
            let lum = 0.3 * c.x + 0.55 * c.y + 0.15 * c.z
            var color: RGB
            // Contour : pixel sombre au bord de la silhouette.
            var edge = false
            if lum < 40 {
                for (dx, dy) in [(2, 0), (-2, 0), (0, 2), (0, -2)] {
                    let nx = x + dx, ny = y + dy
                    if nx < 0 || ny < 0 || nx >= w || ny >= h || src.p[(ny * w + nx) * 4 + 3] < 80 { edge = true }
                }
            }
            var nearEye = false
            for e in eyes where !face.closed {
                let dx = (Double(x) - e.x) / 10, dy = (Double(y) - e.y) / 9.5
                if dx * dx + dy * dy <= 1 { nearEye = true }
            }
            let nd: Double = {
                guard landmarks else { return 9 }
                let dx = (Double(x) - face.nose.x) / 11, dy = (Double(y) - face.nose.y - 3) / 10
                return dx * dx + dy * dy
            }()
            var nearClosed = false
            for e in eyes where face.closed {
                let dx = (Double(x) - e.x) / 10, dy = (Double(y) - e.y) / 6
                if dx * dx + dy * dy <= 1 { nearClosed = true }
            }
            if nearClosed && lum < 70 {
                color = RGB(110, 72, 60)                      // paupières fermées
            } else if nd <= 1 && !nearEye && lum < 85 {
                color = nd < 0.12 ? RGB(196, 120, 112) : RGB(112, 74, 62)   // truffe rosée, bouche brune
            } else if nearEye && !eye[j] && lum < 70 {
                color = RGB(52, 40, 38)                       // contour de l'œil, bien net
            } else if eye[j] {
                color = lum > 205 ? RGB(250, 252, 255) : Self.ramp(iris, lum * 1.1)
            } else if edge {
                color = outline                               // traits sombres : brun chaud, pas noir
            } else if lum < 26 {
                color = Self.ramp(coat, 105)                 // traits intérieurs : simples plis du pelage
            } else {
                // Contraste adouci : le pelage de Mme Mogette (sombre et contrasté) devient crème et uni.
                color = Self.ramp(coat, 45 + lum * 0.85)
                // Points roux : autour de la tête (oreilles, masque) et sur la queue.
                var pt = 0.0
                if hasEyes {
                    let dx = Double(x) - head.0, dy = Double(y) - head.1
                    let d = (dx * dx + dy * dy).squareRoot()
                    pt = max(pt, 0.45 * (1 - SpriteFX.smooth(bw * 0.02, bw * 0.09, d)))
                    let above = SpriteFX.smooth(-bw * 0.01, -bw * 0.06, dy)
                    pt = max(pt, above * (1 - SpriteFX.smooth(bw * 0.06, bw * 0.15, d))) // oreilles
                }
                let tailZone = anim == .sit || anim == .blink || anim == .rear || anim == .lick
                    ? 1 - SpriteFX.smooth(0, bw * 0.35, Double(x - box.0)) : 1 - SpriteFX.smooth(bw * 0.05, bw * 0.3, Double(x - box.0))
                if anim != .back { pt = max(pt, tailZone * 0.8) }
                let t = pt * pointsStrength
                color = color + (points * (color / 255) * 1.02 - color) * t
            }
            for k in 0..<3 { out.p[i + k] = UInt8(min(255, max(0, color[k] * a)).rounded()) }
            out.p[i + 3] = UInt8(min(255, a * 255).rounded())
        }}
        // Silhouette ronde de poil court : on floute le masque et on le re-seuille,
        // ce qui efface les mèches et comble les creux entre elles.
        do {
            let R = 7
            var integ = [Int](repeating: 0, count: (w + 1) * (h + 1))
            for y in 0..<h { var row = 0; for x in 0..<w {
                row += out.p[(y * w + x) * 4 + 3] > 128 ? 1 : 0
                integ[(y + 1) * (w + 1) + x + 1] = integ[y * (w + 1) + x + 1] + row
            }}
            func count(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> Int {
                integ[y1 * (w + 1) + x1] - integ[y0 * (w + 1) + x1] - integ[y1 * (w + 1) + x0] + integ[y0 * (w + 1) + x0]
            }
            var shaped = out
            for y in 0..<h { for x in 0..<w {
                let x0 = max(0, x - R), y0 = max(0, y - R), x1 = min(w, x + R + 1), y1 = min(h, y + R + 1)
                let inside = Double(count(x0, y0, x1, y1)) / Double((x1 - x0) * (y1 - y0)) > 0.5
                let i = (y * w + x) * 4
                let was = out.p[i + 3] > 128
                if inside && !was {
                    var acc = RGB(0, 0, 0), n = 0.0
                    for yy in y0..<y1 { for xx in x0..<x1 {
                        let k = (yy * w + xx) * 4
                        if out.p[k + 3] > 200 { acc += RGB(Double(out.p[k]), Double(out.p[k + 1]), Double(out.p[k + 2])); n += 1 }
                    }}
                    if n > 0 { let c = acc / n; for k in 0..<3 { shaped.p[i + k] = UInt8(c[k]) }; shaped.p[i + 3] = 255 }
                } else if !inside && was {
                    // Les oreilles (au-dessus des yeux) sont gardées : on ne les arrondit pas.
                    let isEar = !eyes.isEmpty && anim != .back && eyes.contains { e in
                        Double(y) < e.y - 6 && Double(y) > e.y - 40 && abs(Double(x) - e.x) < 26
                    }
                    if !isEar { for k in 0..<4 { shaped.p[i + k] = 0 } }
                }
            }}
            out = shaped
        }
        // Poil court : pelage lissé (hors des yeux), puis contour net redessiné.
        let blurR = 2
        var plush = out
        for y in 0..<h { for x in 0..<w {
            let i = (y * w + x) * 4
            guard out.p[i + 3] > 200 else { continue }
            if eyes.contains(where: { let dx = Double(x) - $0.x, dy = Double(y) - $0.y; return dx * dx + dy * dy < 150 }) { continue }
            var acc = RGB(0, 0, 0), n = 0.0
            for yy in max(0, y - blurR)...min(h - 1, y + blurR) { for xx in max(0, x - blurR)...min(w - 1, x + blurR) {
                let k = (yy * w + xx) * 4
                guard out.p[k + 3] > 200 else { continue }
                let a = Double(out.p[k + 3]) / 255
                acc += RGB(Double(out.p[k]), Double(out.p[k + 1]), Double(out.p[k + 2])) / a; n += 1
            }}
            let a = Double(out.p[i + 3]) / 255
            let c = acc / max(1, n)
            for k in 0..<3 { plush.p[i + k] = UInt8(min(255, c[k] * a).rounded()) }
        }}
        for y in 0..<h { for x in 0..<w {
            let i = (y * w + x) * 4
            guard plush.p[i + 3] > 128 else { continue }
            var border = false
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = x + dx, ny = y + dy
                if nx < 0 || ny < 0 || nx >= w || ny >= h || plush.p[(ny * w + nx) * 4 + 3] < 128 { border = true }
            }
            if border {
                plush.p[i + 3] = 255
                for k in 0..<3 { plush.p[i + k] = UInt8(outline[k]) }
            }
        }}
        out = plush
        if landmarks && !upsideFace(anim) { paintFace(&out, face: face, eyes: eyes, mouth: anim != .lick) }
        return out.image()
    }

    private func upsideFace(_ anim: Anim) -> Bool { anim == .back }

    /// Traits de M.Maurice peints par-dessus : petit nez rose haut placé, plis du nez, bouche boudeuse.
    private func paintFace(_ b: inout SpriteFX.Bitmap, face: Face, eyes: [CGPoint], mouth showMouth: Bool) {
        let w = b.w, h = b.h
        func put(_ x: Int, _ y: Int, _ c: RGB, _ k: Double = 1, force: Bool = false) {
            guard x >= 0, y >= 0, x < w, y < h else { return }
            let i = (y * w + x) * 4
            if force { b.p[i] = UInt8(c.x); b.p[i + 1] = UInt8(c.y); b.p[i + 2] = UInt8(c.z); b.p[i + 3] = 255; return }
            let a = Double(b.p[i + 3]) / 255
            guard a > 0.5 else { return }
            for n in 0..<3 {
                let old = Double(b.p[i + n]) / a
                b.p[i + n] = UInt8(min(255, max(0, (old + (c[n] - old) * k) * a)).rounded())
            }
        }
        func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ c: RGB, _ k: Double = 1) {
            let n = Int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
            for t in 0...n {
                let f = Double(t) / Double(n)
                put(Int((x0 + (x1 - x0) * f).rounded(.down)), Int((y0 + (y1 - y0) * f).rounded(.down)), c, k)
            }
        }
        let ey = Double(face.eye.y)
        let profile = eyes.count < 2
        func inTri(_ px: Double, _ py: Double, _ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double)) -> Bool {
            func s(_ p1: (Double, Double), _ p2: (Double, Double)) -> Double { (px - p2.0) * (p1.1 - p2.1) - (p1.0 - p2.0) * (py - p2.1) }
            let d1 = s(a, b), d2 = s(b, c), d3 = s(c, a)
            return !((d1 < 0 || d2 < 0 || d3 < 0) && (d1 > 0 || d2 > 0 || d3 > 0))
        }
        func ear(_ base1: (Double, Double), _ base2: (Double, Double), _ tip: (Double, Double), cutBelow: Double) {
            let cx = (base1.0 + base2.0 + tip.0) / 3, cy = (base1.1 + base2.1 + tip.1) / 3
            func shrink(_ p: (Double, Double), _ k: Double) -> (Double, Double) { (cx + (p.0 - cx) * k, cy + (p.1 - cy) * k + 1.5) }
            let i1 = shrink(base1, 0.55), i2 = shrink(base2, 0.55), it = shrink(tip, 0.6)
            for y in Int(min(tip.1, base1.1, base2.1) - 2)...Int(max(tip.1, base1.1, base2.1) + 2) {
                for x in Int(min(base2.0, base1.0, tip.0) - 2)...Int(max(base2.0, base1.0, tip.0) + 2) {
                    let px = Double(x) + 0.5, py = Double(y) + 0.5
                    guard inTri(px, py, base1, base2, tip) else { continue }
                    let nearEdge = !inTri(px + 1.2, py, base1, base2, tip) || !inTri(px - 1.2, py, base1, base2, tip) || !inTri(px, py - 1.2, base1, base2, tip)
                    if nearEdge && py < cutBelow { put(x, y, outline, 1, force: true) }
                    else if inTri(px, py, i1, i2, it) { put(x, y, RGB(232, 168, 160), 1, force: true) }
                    else { put(x, y, RGB(228, 172, 120), 1, force: true) }
                }
            }
        }
        func drawEars(lx: Double, rx: Double) {
            let span = rx - lx
            for side in [-1.0, 1.0] {
                let ex = side < 0 ? lx : rx
                ear((ex + side * span * 0.62, ey - span * 0.28), (ex - side * span * 0.12, ey - span * 0.62),
                    (ex + side * span * 0.55, ey - span * 0.95), cutBelow: ey - span * 0.3)
            }
        }
        let cream = RGB(246, 234, 214)
        let noseC = RGB(214, 142, 128), noseD = RGB(156, 92, 84)
        let mouth = RGB(98, 62, 52), crease = RGB(190, 138, 106)
        if !profile {
            let lx = Double(eyes[0].x), rx = Double(eyes[1].x)
            let cx = (lx + rx) / 2
            drawEars(lx: lx, rx: rx)
            guard showMouth else { return }
            // Efface l'ancien museau de Mme Mogette.
            for y in Int(ey + 2)...Int(ey + 24) { for x in Int(cx - 13)...Int(cx + 13) {
                let dx = (Double(x) - cx) / 12, dy = (Double(y) - (ey + 13)) / 11
                if dx * dx + dy * dy <= 1 { put(x, y, cream, 1, force: true) }
            }}
            // Plis du nez (larmiers) : du coin intérieur de l'œil vers le nez.
            let half = (rx - lx) / 2
            line(cx - half + 4, ey + 3, cx - 4.5, ey + 6, crease)
            line(cx + half - 4, ey + 3, cx + 4.5, ey + 6, crease)
            // Nez : petit triangle rose, très haut (entre les yeux).
            let ny = ey + 1.5
            let rows: [Double] = [4.5, 3.5, 2.5, 1.5, 0.5]
            for (r, hw) in rows.enumerated() {
                for x in Int((cx - hw).rounded(.down))...Int((cx + hw).rounded(.down)) {
                    let edge = abs(Double(x) + 0.5 - cx) > hw - 1 || r == rows.count - 1
                    put(x, Int(ny) + r, edge ? noseD : noseC)
                }
            }
            // Philtrum puis bouche boudeuse (arc vers le bas).
            line(cx, ny + 5, cx, ny + 9, mouth)
            for o in [0.0, 0.8] {
                line(cx, ny + 9 + o, cx - 4, ny + 11 + o, mouth); line(cx - 4, ny + 11 + o, cx - 8, ny + 15 + o, mouth)
                line(cx, ny + 9 + o, cx + 4, ny + 11 + o, mouth); line(cx + 4, ny + 11 + o, cx + 8, ny + 15 + o, mouth)
            }
        } else {
            // De profil : une petite oreille derrière l'œil, nez rose au bout du museau raccourci, bouche tombante.
            let ex = Double(face.eye.x)
            ear((ex - 2, ey - 11), (ex - 22, ey - 7), (ex - 13, ey - 26), cutBelow: ey - 9)
            let nx = ex + 3 + (Double(face.nose.x) - ex - 3) / 1.55
            for dy in 0..<3 { for dx in -1...1 { put(Int(nx) + dx - 1, Int(ey) + 5 + dy, dy == 2 ? noseD : noseC) } }
            line(nx - 1, ey + 8, nx - 2, ey + 11, mouth)
            line(nx - 2, ey + 11, nx - 7, ey + 13, mouth)
        }
    }
}
