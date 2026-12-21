import CoreGraphics

/// Une déclinaison transforme les pixels d'une pose de Mme Mogette en un autre chat.
/// Les motifs et les reflets restent ancrés aux pixels des dessins de référence.
struct CompanionAppearance {
    typealias RGB = SIMD3<Double>

    /// Pelage : teinte en fonction de la luminosité d'origine (sombre → clair).
    let coat: [(Double, RGB)]
    /// Couleur des « points » (oreilles, masque, queue) mélangée au pelage.
    let points: RGB
    let pointsStrength: Double
    let iris: [(Double, RGB)]

    static let maurice = CompanionAppearance(
        coat: [(0, [47, 38, 34]), (19, [107, 89, 73]), (44, [180, 160, 138]), (75, [215, 198, 173]), (120, [236, 220, 196]), (190, [249, 238, 217]), (255, [255, 249, 236])],
        points: RGB(194, 151, 111), pointsStrength: 0.64,
        iris: [(0, [23, 24, 27]), (90, [75, 91, 100]), (170, [134, 159, 170]), (255, [246, 248, 249])]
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
            case .sit, .paw: return Face(155, 101, 171, 113, otherEye: 186)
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
        var out = b
        guard anim != .back else { return out }
        // Contour de profil en pixels par rapport à l’œil : un seul arc va du
        // front au menton, avec une légère saillie à la truffe.
        let contour: [(Double, Double)] = [
            (-28, 0), (-22, 6), (-16, 11), (-9, 14), (-2, 15),
            (4, 15), (9, 17), (14, 16), (20, 12), (26, 6), (30, 2)
        ]
        for y in 0..<b.h {
            let row = Double(y) + 0.5 - ey
            var profileOffset = 0.0
            if profile, row > contour[0].0, let k = contour.indices.dropFirst().first(where: { row <= contour[$0].0 }) {
                let (y0, x0) = contour[k-1], (y1, x1) = contour[k]
                let edge = ex + x0 + (x1-x0) * (row-y0)/(y1-y0)
                let lo = max(0, Int(ex)-10), hi = min(b.w-1, Int(ex)+38)
                if let original = (lo...hi).last(where: { b.p[(y*b.w+$0)*4+3] > 128 }) {
                    let ends = SpriteFX.smooth(-28, -20, row) * (1-SpriteFX.smooth(22, 30, row))
                    profileOffset = (Double(original) - edge) * ends
                }
            }
            for x in 0..<b.w {
            let xx = Double(x) + 0.5, yy = Double(y) + 0.5
            let dx = xx - cx, dy = yy - ey
            let reach = 1 - SpriteFX.smooth(halfW * 1.3, halfW * 1.9, abs(dx))
            guard reach > 0, abs(dy) < 54 else { continue }
            let region = reach * (1 - SpriteFX.smooth(36, 54, abs(dy)))
            let temple = 1 - SpriteFX.smooth(12, 38, abs(dy + 3))
            // Garder les yeux à leur place pour le clignement. Arrondir les côtés
            // du crâne et prolonger les joues sous les yeux jusque vers le col.
            let outerCheek = SpriteFX.smooth(15, 32, abs(dx))
            let lowerCheek = SpriteFX.smooth(4, 17, dy)
            var shiftX = -dx * 0.27 * temple * max(outerCheek, lowerCheek)
            let front = profile ? SpriteFX.smooth(ex - 17, ex + 6, xx) : 0
            shiftX += (profileOffset - shiftX) * front
            let crown = (1 - SpriteFX.smooth(7, 30, abs(dx)))
                * (1 - SpriteFX.smooth(6, 24, abs(dy + 28)))
            let chin = (1 - SpriteFX.smooth(20, 45, abs(dx)))
                * (1 - SpriteFX.smooth(5, 22, abs(dy - 24)))
            let ear = min(0, dy + 17) * SpriteFX.smooth(11, 25, abs(dx))
            let noseX = profile ? ex + 6 + (f.nose.x - ex - 6) / 2.45 : f.nose.x
            let noseBand = (1 - SpriteFX.smooth(4, profile ? 12 : 10, abs(xx - noseX)))
                * SpriteFX.smooth(-17, -3, dy) * (1 - SpriteFX.smooth(7, 37, dy))
            let lift = max(0, min(profile ? 4 : 9, f.nose.y - ey - 2))
            let shiftY = (crown * 5 + ear * 0.08 - chin * 6 * SpriteFX.smooth(5, 16, abs(dx)) + noseBand * lift) * (1 - front)
            let sx = Int(floor(xx + region * shiftX)), sy = Int(floor(yy + region * shiftY))
            guard sx >= 0, sx < b.w, sy >= 0, sy < b.h else { continue }
            let source = (sy * b.w + sx) * 4
            let i = (y * b.w + x) * 4
            for channel in 0..<4 { out.p[i + channel] = b.p[source + channel] }
        }}
        return out
    }

    /// Raccourcit les pointes isolées en travaillant sur le contour du pelage.
    /// Les pixels conservés gardent exactement leur couleur et leur grain.
    private func trimFur(_ image: inout SpriteFX.Bitmap, face: Face) {
        let w = image.w, h = image.h, pitch = w + 1
        var sums = [Int](repeating: 0, count: pitch * (h + 1))
        for y in 0..<h {
            var row = 0
            for x in 0..<w {
                if image.p[(y*w+x)*4+3] >= 100 { row += 1 }
                sums[(y+1)*pitch+x+1] = sums[y*pitch+x+1] + row
            }
        }
        let earCenter = face.otherEye.map { ($0 + face.eye.x)/2 } ?? face.eye.x - 12
        for y in 0..<h { for x in 0..<w {
            let i = (y*w+x)*4

            let dy = Double(y) - face.eye.y
            if dy < -12 && dy > -52 && abs(Double(x)-earCenter) < 40 { continue }
            let r = x < w/3 ? 11 : 6
            let l = max(0,x-r), t = max(0,y-r), b = min(h,y+r+1), right = min(w,x+r+1)
            let count = sums[b*pitch+right] - sums[t*pitch+right] - sums[b*pitch+l] + sums[t*pitch+l]
            let area = (right-l)*(b-t)
            if image.p[i+3] < 60 && count * 100 > area * 58 {
                // Relier les petites encoches entre mèches par la teinte voisine.
                // L’intégrale lit le masque d’origine pour garder la forme stable.
                let neighbors = [(x-r/2,y),(x+r/2,y),(x,y-r/2),(x,y+r/2)]
                for (nx,ny) in neighbors where nx >= 0 && nx < w && ny >= 0 && ny < h {
                    let j = (ny*w+nx)*4
                    guard image.p[j+3] == 255 else { continue }
                    for c in 0..<4 { image.p[i+c] = image.p[j+c] }
                    break
                }
            } else if count * 2 < area {
                for c in 0..<4 { image.p[i+c] = 0 }
            }
        }}
    }

    /// Motif à l'échelle de la planche : paupière supérieure, iris gris-bleu,
    /// pupille ronde et reflet unique. Le même regard accompagne le cycle de marche.
    private func drawEyes(_ image: inout SpriteFX.Bitmap, face: Face) {
        guard !face.closed else { return }
        let rows = ["...llll...", ".llssssll.", ".lshpppssl", "lsppppppsl",
                    "lsppppppsl", "lsippppisl", ".liippiiil", "..liiiill.", "...llll..."]
        let colors: [Character: RGB] = ["l": [67,55,50], "s": Self.ramp(iris, 125),
            "p": [40,39,42], "h": [240,239,226], "i": Self.ramp(iris, 183)]
        let eyes = [face.eye.x] + (face.otherEye.map { [$0] } ?? [])
        for cx in eyes {
            let left = Int(cx.rounded()) - 8, top = Int(face.eye.y.rounded()) - 7
            for (row, line) in rows.enumerated() {
                for (col, mark) in line.enumerated() {
                    guard let color = colors[mark] else { continue }
                    for y in (top + row*15/9)..<(top + (row+1)*15/9) {
                        for x in (left + col*16/10)..<(left + (col+1)*16/10) {
                            let i = (y*image.w+x)*4
                            let alpha = Double(image.p[i+3])/255
                            for c in 0..<3 { image.p[i+c] = UInt8(color[c]*alpha) }
                        }
                    }
                }
            }
        }
    }

    func frame(_ image: CGImage, anim: Anim, index: Int, referencePose: Bool) -> CGImage {
        let source = SpriteFX.Bitmap(image)
        var tinted = source
        let landmarks = referencePose && source.w == 336 && source.h == 276
        let face = Face.reference(anim, index)
        let eyes = [face.eye.x] + (face.otherEye.map { [$0] } ?? [])
        let center = face.otherEye.map { (face.eye.x + $0) / 2 } ?? face.eye.x - 12
        let tailEnd = anim == .sleep || anim == .stretch ? 136.0 : 100.0
        let palette = (0...255).map { Self.ramp(coat, Double($0)) }

        for y in 0..<source.h { for x in 0..<source.w {
            let i = (y * source.w + x) * 4
            let alpha = Double(source.p[i + 3]) / 255
            guard alpha > 0 else { continue }
            let rgb = RGB(Double(source.p[i]), Double(source.p[i + 1]), Double(source.p[i + 2])) / alpha
            let lum = min(255, max(0, 0.30 * rgb.x + 0.55 * rgb.y + 0.15 * rgb.z))
            var color = palette[Int(lum.rounded())]
            if landmarks {
                let xx = Double(x), yy = Double(y), dy = yy - face.eye.y
                let tail = 1 - SpriteFX.smooth(tailEnd - 35, tailEnd + 15, xx)
                let ears = SpriteFX.smooth(16, 30, -dy)
                    * (1 - SpriteFX.smooth(23, 42, abs(xx - center))) * (1 - SpriteFX.smooth(43, 52, -dy))
                let toes = anim == .sleep || anim == .back ? 0 : SpriteFX.smooth(253, 269, yy)
                let tint = max(tail, ears, toes * 0.7) * pointsStrength
                color += (points * (color / 255) - color) * tint

                // Les plis beiges suivent les coins internes des yeux vers les joues.
                // Leur densité module les mèches présentes au lieu de recouvrir le dessin.
                for eyeX in eyes {
                    let inward = eyeX < face.nose.x ? 1.0 : -1.0
                    let foldX = eyeX + inward * (8 - dy * 0.22)
                    let fold = (1 - SpriteFX.smooth(1.0, 4.5, abs(xx - foldX)))
                        * SpriteFX.smooth(2, 6, dy) * (1 - SpriteFX.smooth(9, 17, dy))
                    color -= RGB(48, 47, 40) * fold
                    let dx = (xx - eyeX) / 8, ey = dy / (face.closed ? 4 : 9)
                    let eye = 1 - SpriteFX.smooth(0.65, 1.2, dx * dx + ey * ey)
                    if face.closed && lum < 62 {
                        color += (rgb - color) * eye
                    } else if !face.closed {
                        // Réserver toute l’ancienne orbite avant le changement de
                        // silhouette afin qu’il ne reste qu’un seul œil en profil.
                        let socket = 1 - SpriteFX.smooth(0.9, 2.2, dx * dx + ey * ey)
                        color += (RGB(212,191,169) - color) * socket
                    }
                }
                let nx = (xx - face.nose.x) / 5, ny = (yy - face.nose.y) / 4
                let nose = 1 - SpriteFX.smooth(0.35, 1.2, nx * nx + ny * ny)
                color += (RGB(repeating: lum) + RGB(56, 23, 22) - color) * nose
            }
            for c in 0..<3 { tinted.p[i+c] = UInt8(min(255, max(0, color[c] * alpha)).rounded()) }
        }}
        var shaped = Self.reshape(tinted, anim: anim, index: index, active: landmarks)
        if landmarks {
            trimFur(&shaped, face: face)
            drawEyes(&shaped, face: face)
        }
        return shaped.image()
    }
}
