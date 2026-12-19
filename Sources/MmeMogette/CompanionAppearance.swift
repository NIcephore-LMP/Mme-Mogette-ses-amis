import CoreGraphics

/// Une déclinaison transforme les pixels d'une pose de référence avant son animation.
struct CompanionAppearance {
    typealias RGB = SIMD3<Double>
    let tones: [RGB]
    let eyeTint: RGB
    let tailTint: RGB
    let cheekWidth: Double
    let crownRise: Double
    let jawDepth: Double
    let profileReach: Double
    let muzzleLift: Double
    let earShortening: Double

    static let maurice = CompanionAppearance(
        tones: creamTones, eyeTint: RGB(0.75, 0.96, 1.14), tailTint: RGB(15, 25, 34),
        cheekWidth: 0.24, crownRise: 11, jawDepth: 7, profileReach: 0.41,
        muzzleLift: 10, earShortening: 0.42
    )

    private static let creamTones: [RGB] = {
        let stops: [(Double, RGB)] = [
            (0, [34, 29, 27]), (17, [88, 74, 64]), (40, [154, 134, 116]),
            (72, [198, 180, 157]), (118, [227, 210, 187]), (177, [246, 232, 210]),
            (255, [255, 247, 230])
        ]
        return (0...255).map { value in
            let v = Double(value)
            let i = stops.indices.dropFirst().first { stops[$0].0 >= v }!
            let (lo, a) = stops[i - 1], (hi, b) = stops[i]
            return a + (b - a) * ((v - lo) / (hi - lo))
        }
    }()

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
            case .stretch: return Face(294, 164, 320, 171, closed: true)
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

    private func weight(_ distance: Double, inner: Double, outer: Double) -> Double {
        1 - SpriteFX.smooth(inner, outer, abs(distance))
    }

    func frame(_ image: CGImage, anim: Anim, index: Int, referencePose: Bool) -> CGImage {
        let source = SpriteFX.Bitmap(image)
        var output = source
        let face = Face.reference(anim, index)
        let center = face.otherEye.map { (face.eye.x + $0) / 2 } ?? face.eye.x - 12
        let hasLandmarks = referencePose && source.w == 336 && source.h == 276
        let tailEnd = anim == .stretch || anim == .sleep ? 136.0 : 100.0
        for y in 0..<source.h {
            for x in 0..<source.w {
                let xx = Double(x), yy = Double(y)
                var sx = x, sy = y
                if hasLandmarks && anim != .back {
                    let dx = xx - center, dy = yy - face.eye.y
                    // Élargir surtout les tempes et le bas des joues. Le sommet
                    // du crâne remonte entre les oreilles, le menton descend vers le col.
                    let region = weight(dx, inner: 48, outer: 70) * weight(dy, inner: 40, outer: 66)
                    let cheeks = weight(dy - 5, inner: 13, outer: 40)
                    let crown = weight(dx, inner: 9, outer: 32) * weight(dy + 28, inner: 7, outer: 26)
                    let ear = SpriteFX.smooth(10, 25, abs(dx)) * min(0, dy + 17)
                    let jaw = weight(dx, inner: 22, outer: 48) * weight(dy - 24, inner: 5, outer: 21)
                    let profile = face.otherEye == nil
                    var horizontal = -dx * cheekWidth * cheeks
                    var noseAxis = face.nose.x
                    if profile && xx >= face.eye.x {
                        // Ramener la truffe près de l’œil en comprimant l’arête du nez.
                        // Garder les derniers pixels du bout du nez à leur largeur initiale.
                        let bridge = face.nose.x - face.eye.x
                        let reach = min(bridge * profileReach, xx - face.eye.x)
                        horizontal = reach * (1 / profileReach - 1) * weight(dy - 8, inner: 9, outer: 30)
                        noseAxis = face.eye.x + bridge * profileReach
                    }
                    let lift = min(muzzleLift, face.nose.y - face.eye.y - 2)
                    let muzzle = weight(xx - noseAxis, inner: profile ? 4 : 5, outer: profile ? 13 : 17)
                        * weight(yy - face.nose.y + lift, inner: 5, outer: 25)
                    let vertical = muzzle * lift + crown * crownRise + ear * earShortening - jaw * jawDepth
                    sx = min(source.w - 1, max(0, Int((xx + region * horizontal).rounded())))
                    sy = min(source.h - 1, max(0, Int((yy + region * vertical).rounded())))
                }
                let s = (sy * source.w + sx) * 4, d = (y * source.w + x) * 4
                let alpha = Double(source.p[s+3]) / 255
                output.p[d+3] = source.p[s+3]
                guard alpha > 0 else {
                    for c in 0..<3 { output.p[d+c] = 0 }
                    continue
                }
                let rgb = RGB(Double(source.p[s]), Double(source.p[s+1]), Double(source.p[s+2])) / alpha
                let lum = min(255, max(0, 0.26 * rgb.x + 0.57 * rgb.y + 0.17 * rgb.z))
                var color = tones[Int(lum.rounded())]
                if hasLandmarks {
                    color -= tailTint * (1 - SpriteFX.smooth(tailEnd - 32, tailEnd + 20, xx))
                    let ex = min(abs(Double(sx) - face.eye.x), abs(Double(sx) - (face.otherEye ?? face.eye.x)))
                    let ey = (Double(sy) - face.eye.y) / (face.closed ? 4 : 9)
                    let eye = weight(ex * ex / 64 + ey * ey, inner: 0.65, outer: 1.15)
                    let iris = face.closed ? rgb : lum * eyeTint
                    color += (iris - color) * eye
                    let nx = (Double(sx) - face.nose.x) / 5, ny = (Double(sy) - face.nose.y) / 4
                    let nose = weight(nx * nx + ny * ny, inner: 0.35, outer: 1.15)
                    color += (RGB(repeating: lum) + RGB(54, 22, 21) - color) * nose
                }
                for c in 0..<3 { output.p[d+c] = UInt8(min(255, max(0, color[c] * alpha)).rounded()) }
            }
        }
        return output.image()
    }
}
