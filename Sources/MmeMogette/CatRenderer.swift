import AppKit

/// Dessine Mme Mogette en pixel art « peint » : chaque pose est construite à partir de volumes
/// (ellipses, segments arrondis, triangles) qui sont rastérisés sur une petite grille avec
/// un éclairage venant d'en haut à gauche, 4 tons par couleur, un tramage, des mèches de poil,
/// un contour sélectif et des détails posés à la main (yeux, nez, moustaches).
///
/// Toutes les coordonnées sont en pixels d'art, origine en bas à gauche, chat tourné vers la droite.
enum CatRenderer {
    /// Taille de la scène en « unités d'art » (les coordonnées des poses).
    static let W = 56
    static let H = 46
    /// Résolution : chaque unité d'art fait K × K vrais pixels (plus de détails, yeux plus fins).
    static let K = 2
    static let PW = W * K, PH = H * K
    private static let Kd = Double(K)
    /// Hauteur « debout » du chat, sert à calculer l'échelle à l'écran.
    static let artHeight = 36

    // MARK: - Couleurs (du plus sombre au plus clair), relevées sur les photos

    static let black: [UInt32] = [0x130F0E, 0x211917, 0x332722, 0x4A3A32]
    static let brown: [UInt32] = [0x291C15, 0x3E2A1F, 0x5A3E2C, 0x77573D]
    static let orange: [UInt32] = [0x874D26, 0xAF6934, 0xCE894D, 0xE5A96D]
    static let ginger: [UInt32] = [0xA4693A, 0xC78954, 0xDCA66F, 0xEFC793]
    static let cream: [UInt32] = [0xB38D6B, 0xD3B18A, 0xEACBA4, 0xF7E3C6]
    static let grey: [UInt32] = [0x4A4440, 0x6B635D, 0x8E8680, 0xB4ACA4]
    static let pink: [UInt32] = [0xB06A72, 0xD48A92, 0xEBAAAF, 0xF8CFD1]
    static let outline: UInt32 = 0x0D0908
    static let amber: UInt32 = 0xE2BE45, amberDark: UInt32 = 0xAD8526, glint: UInt32 = 0xFFF8E6
    static let whisker: UInt32 = 0xE9E3DB

    enum Mat { case coat, face, tail, cream, pink, black }

    struct V { var x: Double; var y: Double
        init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
        static func + (a: V, b: V) -> V { V(a.x + b.x, a.y + b.y) }
        static func - (a: V, b: V) -> V { V(a.x - b.x, a.y - b.y) }
        static func * (a: V, k: Double) -> V { V(a.x * k, a.y * k) }
    }

    enum Shape {
        case ellipse(V, Double, Double, Double)  // centre, rx, ry, rotation
        case capsule(V, V, Double, Double)       // a, b, rayon en a, rayon en b
        case poly([V])
    }

    struct Part {
        var shape: Shape
        var mat: Mat
        var group: Int = 0      // pièces du même groupe : pas de trait entre elles
        var bias: Int = 0       // décalage de ton (-1 = membre du fond, plus sombre)
        var fluff: Double = 0.12 // irrégularité du bord (poil long)
        var separate = false    // trait sombre là où la pièce passe devant une autre
    }

    struct Face {
        var c: V
        var rx: Double, ry: Double
        var front: Bool
        var closed = false
        var upsideDown = false
        var turn: Double = 0
    }

    struct Scene {
        var parts: [Part] = []
        var face: Face?
        var shadow: (x: Double, rx: Double)? = nil
    }

    // MARK: - Animations

    static func frames(_ anim: Anim) -> [CGImage] {
        switch anim {
        case .walk: return (0..<8).map { render(quadruped(walk(Double($0) / 8))) }
        case .run: return (0..<6).map { render(quadruped(run(Double($0) / 6))) }
        case .sit: return (0..<8).map { render(sit(tail: Double($0) / 8 * 2 * .pi, closed: false)) }
        case .paw:
            return (1...12).map { step in
                let t = Double(step) / 12
                let angle = t * t * (3 - 2 * t) * .pi / 2
                return render(sit(tail: 0, closed: false, pawReach: 1 - cos(angle)))
            }
        case .blink: return [render(sit(tail: 0, closed: true))]
        case .stretch:
            return [0, 0.35, 0.7, 1, 1, 1, 0.65, 0.3].map { render(quadruped(bow($0))) }
        case .sleep: return (0..<6).map { render(sleep(breath: sin(Double($0) / 6 * 2 * .pi))) }
        case .rear: return (0..<4).map { render(rear(Double($0) / 4)) }
        case .back: return (0..<4).map { render(onBack(Double($0) / 4)) }
        case .lick: return [render(sit(tail: 0, closed: true)), render(sit(tail: 0, closed: false))]
        case .crouch: return [render(quadruped(bow(0.35)))]
        }
    }

    // MARK: Quadrupède (marche, course, étirement)

    struct Quad {
        var body = V(25, 14.5), bodyRx = 13.0, bodyRy = 7.5, bodyRot = 0.03
        var shoulder = V(35, 13.5), hip = V(15, 13)
        var frontNear = V(0, 0), frontFar = V(0, 0), hindNear = V(0, 0), hindFar = V(0, 0) // (avancée, levée)
        var frontReach = V(1.5, 0)  // décalage horizontal de base des pattes avant
        var hindReach = V(0, 0)     // décalage horizontal de base des pattes arrière
        var head = V(41, 25)
        var tail: [V] = []
        var closed = false
    }

    static func walk(_ t: Double) -> Quad {
        let p = t * 2 * .pi
        var q = Quad()
        let bob = 0.45 * cos(2 * p)
        q.body.y += bob
        q.shoulder.y += bob; q.hip.y += bob
        func leg(_ ph: Double) -> V { V(3.2 * sin(p + ph), max(0, cos(p + ph)) * 1.6) }
        q.frontNear = leg(0); q.hindFar = leg(0.15)
        q.frontFar = leg(.pi); q.hindNear = leg(.pi + 0.15)
        q.head = V(41, 25 + bob * 0.6)
        let sw = sin(p) * 1.2
        q.tail = [V(12.5, 18 + bob), V(9, 21), V(6.6 + sw * 0.4, 25.5), V(6.2 + sw, 30.3), V(8.3 + sw * 1.4, 33.2)]
        return q
    }

    static func run(_ t: Double) -> Quad {
        let p = t * 2 * .pi
        var q = Quad()
        let s = sin(p)
        q.bodyRx = 13.5 + 1.6 * s
        q.bodyRot = 0.09 * cos(p)
        q.body = V(25, 15.5 + 1.1 * max(0, s))
        q.shoulder = V(35.5 + 1.2 * s, q.body.y - 1.5); q.hip = V(14.5 - 1.2 * s, q.body.y - 1.5)
        q.frontNear = V(5.5 * s, 1 + 2.2 * max(0, cos(p))); q.frontFar = V(5.5 * sin(p - 0.5), 1 + 2 * max(0, cos(p - 0.5)))
        q.hindNear = V(-5.5 * s, 1 + 2 * max(0, -cos(p))); q.hindFar = V(-5.5 * sin(p - 0.5), 1 + 2 * max(0, -cos(p - 0.5)))
        q.head = V(42.5 + 1.2 * s, 23 + 0.8 * max(0, s))
        let w = sin(p * 2) * 0.8
        q.tail = [V(12.5, q.body.y + 3), V(8.5, q.body.y + 5), V(4.5, 22 + w), V(1.8, 23.5 - w)]
        return q
    }

    /// Étirement : le corps s'allonge et s'abaisse, pattes avant tendues vers l'avant,
    /// pattes arrière tendues vers l'arrière.
    static func bow(_ b: Double) -> Quad {
        func mix(_ a: Double, _ c: Double) -> Double { a + (c - a) * b }
        func mixV(_ a: V, _ c: V) -> V { V(mix(a.x, c.x), mix(a.y, c.y)) }
        var q = Quad()
        q.body = mixV(V(25, 14.5), V(26, 11.5))
        q.bodyRx = mix(13, 15.5)
        q.bodyRy = mix(7.5, 6.3)
        q.bodyRot = mix(0.03, 0)
        q.shoulder = mixV(V(35, 13.5), V(37.5, 10.5))
        q.hip = mixV(V(15, 13), V(14, 10.5))
        q.frontReach = mixV(V(1.5, 0), V(10, 0))
        q.hindReach = mixV(V(0, 0), V(-9, 0))
        q.frontNear = V(0.8 * b, 0); q.frontFar = V(-0.8 * b, 0)
        q.hindNear = V(-0.8 * b, 0); q.hindFar = V(0.8 * b, 0)
        q.head = mixV(V(41, 25), V(45, 20))
        q.tail = [mixV(V(12.5, 18), V(11, 14)), mixV(V(9, 21), V(7, 16)),
                  mixV(V(6.6, 25.5), V(3.5, 19)), mixV(V(6.2, 30.3), V(1.8, 23.5)), mixV(V(8.3, 33.2), V(2.5, 27))]
        q.closed = b > 0.9
        return q
    }

    static func quadruped(_ q: Quad) -> Scene {
        var s = Scene()
        s.shadow = (q.body.x + 1, 15)
        let ground = 1.8
        // Queue (derrière tout)
        s.parts += tail(q.tail, r0: 2.6, r1: 2.4, peak: 3.3)

        func frontLeg(_ off: V, x: Double, mat paw: Mat, bias: Int, group: Int) -> [Part] {
            let top = V(x, q.shoulder.y + 0.5)
            let foot = V(x + q.frontReach.x + off.x, ground + off.y)
            return [Part(shape: .capsule(top, foot, 2.7, 2.0), mat: .coat, group: group, bias: bias, fluff: 0.1, separate: true),
                    Part(shape: .ellipse(foot + V(0.9, -0.5), 2.4, 1.35, 0), mat: paw, group: group, bias: bias, fluff: 0, separate: true)]
        }
        func hindLeg(_ off: V, x: Double, bias: Int, group: Int) -> [Part] {
            let thigh = V(x + 0.5, q.hip.y - 1.5)
            let knee = V(x - 1.3 + off.x * 0.3 + q.hindReach.x * 0.45, q.hip.y - 5.5 + off.y * 0.4)
            let foot = V(x - 1.6 + off.x + q.hindReach.x, ground + off.y)
            return [Part(shape: .ellipse(thigh, 5.2, 6.2, 0.15), mat: .coat, group: group, bias: bias, fluff: 0.18, separate: true),
                    Part(shape: .capsule(knee, foot, 2.3, 1.9), mat: .coat, group: group, bias: bias, fluff: 0.08, separate: true),
                    Part(shape: .ellipse(foot + V(0.8, -0.5), 2.3, 1.3, 0), mat: .coat, group: group, bias: bias, fluff: 0, separate: true)]
        }
        // Pattes du fond
        s.parts += hindLeg(q.hindFar, x: q.hip.x + 3, bias: -1, group: 11)
        s.parts += frontLeg(q.frontFar, x: q.shoulder.x - 2.5, mat: .coat, bias: -1, group: 12)
        // Corps, ventre touffu, collerette, plastron crème
        let b = q.body
        s.parts.append(Part(shape: .ellipse(b, q.bodyRx, q.bodyRy, q.bodyRot), mat: .coat, fluff: 0.12))
        s.parts.append(Part(shape: .ellipse(b + V(-1, -3.8), q.bodyRx - 3, 3.6, q.bodyRot), mat: .coat, fluff: 0.3))
        let neck = V((b.x + q.head.x) / 2 + 3, (b.y + q.head.y) / 2 + 0.5)
        s.parts.append(Part(shape: .ellipse(neck, 6.2, 6.2, 0), mat: .coat, fluff: 0.22))
        s.parts.append(Part(shape: .ellipse(neck + V(2.5, -2.5), 3.4, 5, 0.2), mat: .cream, fluff: 0.25))
        // Pattes du devant
        s.parts += hindLeg(q.hindNear, x: q.hip.x, bias: 0, group: 13)
        s.parts += frontLeg(q.frontNear, x: q.shoulder.x, mat: .cream, bias: 0, group: 14)
        // Tête
        let (head, face) = headParts(q.head, front: style.view != .profile, turn: style.view == .threeQuarter ? 1 : 0, closed: q.closed)
        s.parts += head
        s.face = face
        return s
    }

    // MARK: Assise

    static func sit(tail phase: Double, closed: Bool, pawReach: Double = 0) -> Scene {
        var s = Scene()
        s.shadow = (28, 13)
        let sw = sin(phase)
        s.parts += tail([V(20, 3.2), V(13, 2.6), V(8, 3.4 + sw * 0.6), V(4.2 + sw * 0.8, 5.8 + sw * 1.4)], r0: 2.6, r1: 2.3, peak: 3)
        s.parts.append(Part(shape: .capsule(V(34, 14), V(35.2, 2), 2.5, 2.0), mat: .coat, group: 11, bias: -1, separate: true))
        s.parts.append(Part(shape: .ellipse(V(36, 1.4), 2.3, 1.3, 0), mat: .coat, group: 11, bias: -1, fluff: 0, separate: true))
        s.parts.append(Part(shape: .ellipse(V(27, 9), 10, 7.8, 0), mat: .coat, fluff: 0.2))
        s.parts.append(Part(shape: .ellipse(V(32, 1.8), 3.8, 1.6, 0), mat: .coat, group: 12, fluff: 0, separate: true))
        s.parts.append(Part(shape: .ellipse(V(32, 16.5), 7.4, 9.8, -0.25), mat: .coat, fluff: 0.14))
        s.parts.append(Part(shape: .ellipse(V(34.5, 22.5), 6.5, 5, 0), mat: .coat, fluff: 0.22))
        s.parts.append(Part(shape: .ellipse(V(36.2, 16), 3.3, 6.5, -0.1), mat: .cream, fluff: 0.25))
        let paw = V(38 - 0.4 * pawReach, 2 + 9 * pawReach)
        s.parts.append(Part(shape: .capsule(V(37.5, 13), paw, 2.6, 2.1), mat: .coat, group: 13, separate: true))
        s.parts.append(Part(shape: .ellipse(paw + V(0.9, -0.6), 2.4, 1.35, 0), mat: .cream, group: 13, fluff: 0, separate: true))
        let (head, face) = headParts(V(38.5, 29.5), front: style.view != .profile, turn: style.view == .threeQuarter ? 1 : 0, closed: closed)
        s.parts += head
        s.face = face
        return s
    }

    // MARK: Sieste en boule

    static func sleep(breath: Double) -> Scene {
        var s = Scene()
        s.shadow = (26, 16)
        s.parts.append(Part(shape: .ellipse(V(25, 8.6), 15, 8 + 0.4 * breath, 0), mat: .coat, fluff: 0.18))
        s.parts.append(Part(shape: .ellipse(V(20, 12.5 + 0.3 * breath), 9, 4.5, 0.1), mat: .coat, fluff: 0.25))
        s.parts += tail([V(11, 4), V(18, 2), V(28, 1.8), V(35, 2.6)], r0: 2.5, r1: 2.1, peak: 2.8)
        s.parts.append(Part(shape: .ellipse(V(37.5, 2.6), 3.8, 1.8, 0), mat: .cream, group: 12, fluff: 0, separate: true))
        let (head, face) = headParts(V(38.5, 11 + 0.25 * breath), front: true, closed: true)
        s.parts += head
        s.face = face
        return s
    }

    // MARK: Debout sur les pattes arrière

    static func rear(_ t: Double) -> Scene {
        var s = Scene()
        s.shadow = (27, 12)
        let p = sin(t * 2 * .pi) * 1.3
        s.parts += tail([V(31, 4), V(38, 2.2), V(44, 3), V(48, 6 - p * 0.6)], r0: 2.4, r1: 2.4, peak: 3)
        s.parts.append(Part(shape: .ellipse(V(26, 8.5), 9, 7, 0), mat: .coat, fluff: 0.2))
        s.parts.append(Part(shape: .ellipse(V(21, 1.8), 3.6, 1.6, 0), mat: .coat, group: 11, fluff: 0, separate: true))
        s.parts.append(Part(shape: .ellipse(V(31, 1.8), 3.6, 1.6, 0), mat: .coat, group: 12, fluff: 0, separate: true))
        s.parts.append(Part(shape: .ellipse(V(26, 18.5), 6.8, 10, 0), mat: .coat, fluff: 0.14))
        s.parts.append(Part(shape: .ellipse(V(26.5, 18.5), 3.4, 7.5, 0), mat: .cream, fluff: 0.3))
        s.parts.append(Part(shape: .ellipse(V(26, 26.5), 7.2, 4.4, 0), mat: .coat, fluff: 0.25))
        // Pattes avant le long du corps, qui se balancent à peine
        let sway = p * 0.25
        s.parts.append(Part(shape: .capsule(V(21.8, 24.5), V(21.4 + sway, 14.5), 2.2, 1.9), mat: .coat, group: 13, separate: true))
        s.parts.append(Part(shape: .ellipse(V(21.6 + sway, 13.3), 1.9, 1.7, 0), mat: .coat, group: 13, fluff: 0, separate: true))
        s.parts.append(Part(shape: .capsule(V(30.2, 24.5), V(30.6 - sway, 14.5), 2.2, 1.9), mat: .coat, group: 14, separate: true))
        s.parts.append(Part(shape: .ellipse(V(30.4 - sway, 13.3), 1.9, 1.7, 0), mat: .cream, group: 14, fluff: 0, separate: true))
        let (head, face) = headParts(V(26, 34), front: true, closed: false)
        s.parts += head
        s.face = face
        return s
    }

    // MARK: Sur le dos, pattes tendues

    /// Sur le dos, comme sur les genoux : pattes avant tendues loin devant (au-dessus de la tête),
    /// pattes arrière tendues loin derrière. Elle s'étire, seul le ventre respire.
    static func onBack(_ t: Double) -> Scene {
        var s = Scene()
        s.shadow = (27, 20)
        let br = sin(t * 2 * .pi) * 0.3
        s.parts += tail([V(13, 3.2), V(8, 2.2), V(3.5, 2.8)], r0: 2.4, r1: 2.1, peak: 2.7)
        // Pattes du fond
        s.parts.append(Part(shape: .capsule(V(15, 9.5), V(3.5, 12.5), 2.4, 1.8), mat: .coat, group: 11, bias: -1, separate: true))
        s.parts.append(Part(shape: .ellipse(V(2.6, 12.8), 1.9, 1.5, 0.3), mat: .coat, group: 11, bias: -1, fluff: 0, separate: true))
        s.parts.append(Part(shape: .capsule(V(34, 11.5), V(51, 17.5), 2.3, 1.8), mat: .coat, group: 12, bias: -1, separate: true))
        s.parts.append(Part(shape: .ellipse(V(52, 17.9), 1.9, 1.5, 0.35), mat: .coat, group: 12, bias: -1, fluff: 0, separate: true))
        // Corps et ventre crème
        s.parts.append(Part(shape: .ellipse(V(25, 6.6), 14.5, 6 + br * 0.5, 0), mat: .coat, fluff: 0.14))
        s.parts.append(Part(shape: .ellipse(V(25, 9.4 + br), 10.5, 3.4, 0), mat: .cream, fluff: 0.3))
        // Pattes de devant
        s.parts.append(Part(shape: .capsule(V(14, 8.5), V(2.5, 9), 2.5, 1.9), mat: .coat, group: 13, separate: true))
        s.parts.append(Part(shape: .ellipse(V(1.8, 9), 1.9, 1.6, 0), mat: .coat, group: 13, fluff: 0, separate: true))
        s.parts.append(Part(shape: .capsule(V(35, 10), V(52.5, 14), 2.4, 1.9), mat: .coat, group: 14, separate: true))
        s.parts.append(Part(shape: .ellipse(V(53.4, 14.1), 1.9, 1.6, 0.2), mat: .cream, group: 14, fluff: 0, separate: true))
        let (head, face) = headParts(V(44, 7.6), front: true, closed: true, upsideDown: true)
        s.parts += head
        s.face = face
        return s
    }

    // MARK: Pièces communes

    static func tail(_ pts: [V], r0: Double, r1: Double, peak: Double) -> [Part] {
        var parts: [Part] = []
        let n = pts.count - 1
        for i in 0..<n {
            let t0 = Double(i) / Double(n), t1 = Double(i + 1) / Double(n)
            func r(_ t: Double) -> Double { t < 0.6 ? r0 + (peak - r0) * t / 0.6 : peak + (r1 - peak) * (t - 0.6) / 0.4 }
            parts.append(Part(shape: .capsule(pts[i], pts[i + 1], r(t0), r(t1)), mat: .tail, group: 20, fluff: 0.38))
        }
        return parts
    }

    /// Tête d'après les photos : crâne arrondi, grandes oreilles pointues bien écartées,
    /// joues à peine plus larges que le front, menton étroit, poil court autour du visage.
    /// turn : 0 = de face, 1 = trois-quarts (le visage glisse vers le museau).
    static func headParts(_ c: V, front: Bool, turn: Double = 0, closed: Bool, upsideDown: Bool = false) -> ([Part], Face) {
        let fy: Double = upsideDown ? -1 : 1
        func p(_ dx: Double, _ dy: Double) -> V { V(c.x + dx, c.y + dy * fy) }
        var parts: [Part] = []
        let g = 1
        if front {
            let t = turn * 1.3   // décalage du bas du visage en trois-quarts
            let farEar = 1 - turn * 0.25
            parts.append(Part(shape: .poly([p(-6.6 + turn * 0.8, 1.8), p((-6.8 + turn * 1.2) * farEar, 9.9 * farEar + 0.6 * turn), p(-1.4 + turn * 0.6, 5.6)]), mat: .face, group: g, fluff: 0.05, separate: true))
            parts.append(Part(shape: .poly([p(1.6 + t * 0.5, 5.6), p(6.6 + t * 0.4, 10.1), p(6.8 + t * 0.3, 1.8)]), mat: .face, group: g, fluff: 0.05, separate: true))
            parts.append(Part(shape: .poly([p(-5.4 + turn * 0.8, 3.6), p((-5.8 + turn * 1.1) * farEar, 8.4 * farEar), p(-2.6 + turn * 0.6, 5.6)]), mat: .pink, group: g, bias: -1, fluff: 0))
            parts.append(Part(shape: .poly([p(2.8 + t * 0.5, 5.6), p(5.6 + t * 0.4, 8.5), p(5.7 + t * 0.3, 3.6)]), mat: .pink, group: g, bias: -1, fluff: 0))
            parts.append(Part(shape: .ellipse(p(t * 0.3, 0.4), 6.8, 5.8, 0), mat: .face, group: g, fluff: 0.05, separate: true))
            parts.append(Part(shape: .ellipse(p(t * 0.6, -2.6), 6.9, 3.2, 0), mat: .face, group: g, fluff: 0.1, separate: true))
            parts.append(Part(shape: .ellipse(p(t, -4.6), 3.4, 2.0, 0), mat: .face, group: g, fluff: 0.03, separate: true))
            parts.append(Part(shape: .ellipse(p(t, -4.3), 1.7, 1.0, 0), mat: .cream, group: g, fluff: 0))
        } else {
            parts.append(Part(shape: .poly([p(-4.6, 2.6), p(-3.8, 9.6), p(-0.4, 5)]), mat: .face, group: g, bias: -1, fluff: 0.05, separate: true))
            parts.append(Part(shape: .poly([p(0.4, 5), p(4.2, 9.9), p(5.2, 3)]), mat: .face, group: g, fluff: 0.05, separate: true))
            parts.append(Part(shape: .poly([p(1.6, 5.1), p(4, 8.3), p(4.3, 4.2)]), mat: .pink, group: g, bias: -1, fluff: 0))
            parts.append(Part(shape: .ellipse(c, 6.4, 5.8, 0), mat: .face, group: g, fluff: 0.05, separate: true))
            parts.append(Part(shape: .ellipse(p(-0.6, -2.6), 5.8, 3.0, 0), mat: .face, group: g, fluff: 0.1, separate: true))
            parts.append(Part(shape: .ellipse(p(4.6, -2.3), 2.5, 1.9, 0), mat: .face, group: g, fluff: 0.03, separate: true))
            parts.append(Part(shape: .ellipse(p(4.4, -3.6), 1.8, 1.0, 0), mat: .cream, group: g, fluff: 0))
        }
        var face = Face(c: c, rx: front ? 6.8 : 6.4, ry: front ? 5.8 : 5.8, front: front, closed: closed, upsideDown: upsideDown)
        face.turn = turn
        return (parts, face)
    }

    // MARK: - Rendu

    static func render(_ scene: Scene) -> CGImage {
        let n = PW * PH
        var owner = [Int](repeating: -1, count: n)
        var light = [Double](repeating: 0, count: n)
        let L = normalize(-0.45, 0.62, 0.64)
        var faceSplit = -100.0
        if let f = scene.face { faceSplit = f.front ? f.c.x - 0.3 + f.turn * 1.3 : f.c.x + 1.2 }

        for (i, part) in scene.parts.enumerated() {
            let (x0, y0, x1, y1) = bounds(part.shape)
            guard x0 <= x1, y0 <= y1 else { continue }
            for y in y0...y1 {
                for x in x0...x1 {
                    if let nrm = sample(part, (Double(x) + 0.5) / Kd, (Double(y) + 0.5) / Kd, x, y) {
                        owner[y * PW + x] = i
                        light[y * PW + x] = max(0, nrm.0 * L.0 + nrm.1 * L.1 + nrm.2 * L.2)
                    }
                }
            }
        }

        var color = [UInt32](repeating: 0, count: n)
        var alpha = [UInt8](repeating: 0, count: n)
        func filled(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < PW && y < PH && owner[y * PW + x] >= 0 }

        for y in 0..<PH {
            for x in 0..<PW {
                let i = y * PW + x
                let o = owner[i]
                guard o >= 0 else { continue }
                let part = scene.parts[o]
                let ramp = rampFor(part.mat, x, y, faceSplit)
                var tone = Int(floor(light[i] * 3.4 - 0.3 + bayer(x, y))) + part.bias
                if part.mat == .coat || part.mat == .tail {
                    let s = hash(x, y / 3 + (x % 3), 11)
                    if s < 0.07 { tone -= 1 } else if s > 0.95 { tone += 1 }
                }
                // Trait de séparation devant une pièce d'un autre groupe
                if part.separate {
                    for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < PW, ny < PH else { continue }
                        let no = owner[ny * PW + nx]
                        if no >= 0, no < o, scene.parts[no].group != part.group { tone -= 2; break }
                    }
                }
                tone = min(3, max(0, tone))
                var c = ramp[tone]
                // Contour sélectif : noir côté ombre (bas, droite), ton foncé côté lumière
                let emptyShadowSide = !filled(x, y - 1) || !filled(x + 1, y)
                let emptyLightSide = !filled(x, y + 1) || !filled(x - 1, y)
                if emptyShadowSide { c = outline } else if emptyLightSide { c = ramp[0] }
                color[i] = c; alpha[i] = 255
            }
        }

        // Ombre portée au sol
        if let sh = scene.shadow {
            for row in 0..<K {
                for x in 0..<PW where owner[row * PW + x] < 0 {
                    let d = abs((Double(x) + 0.5) / Kd - sh.x) / sh.rx
                    if d < 1 { color[row * PW + x] = 0x000000; alpha[row * PW + x] = d < 0.6 ? 70 : 40 }
                }
            }
        }

        if let f = scene.face { drawFace(f, &color, &alpha) }
        return makeImage(color, alpha)
    }

    // Motifs des yeux (k contour, g reflet, a ambre, A ambre foncé, P pupille, . rien)
    /// Style de tête choisi (propositions en cours).
    enum EyeKind: String, CaseIterable { case round, almond, big, button }
    enum View { case profile, threeQuarter, front }
    struct Style { var view: View; var eyes: EyeKind }
    static var style = Style(view: .profile, eyes: .round)

    static func eyeShape(_ kind: EyeKind, near: Bool) -> [String] {
        switch (kind, near) {
        case (.round, true): return [".kkkk.", "kgaPak", "kaaPak", "kAaPAk", "kAAPAk", ".kkkk."]
        case (.round, false): return [".kk.", "kaPk", "kaPk", "kAPk", "kAPk", ".kk."]
        case (.almond, true): return ["..kkkk.", ".kgaPak", "kaaaPAk", ".kAAPk.", "..kkk.."]
        case (.almond, false): return [".kkk", "kaPk", "kAPk", ".kk."]
        case (.big, true): return ["..kkkk..", ".kgaPak.", "kggaPaak", "kaaaPaak", "kAaaPaAk", "kAAAPAAk", ".kAAPAk.", "..kkkk.."]
        case (.big, false): return [".kkk.", "kgPak", "kaPak", "kAPAk", "kAPAk", ".kkk."]
        case (.button, true): return [".kkk.", "kgkkk", "kkkkk", "kkkkk", ".kkk."]
        case (.button, false): return [".kk.", "kkkk", "kkkk", ".kk."]
        }
    }
    static var eyeNear: [String] { eyeShape(style.eyes, near: true) }
    static var eyeFar: [String] { eyeShape(style.eyes, near: false) }
    static let eyeClosed = ["k....k", ".kkkk."]
    static let eyeClosedFar = ["k..k", ".kk."]

    private static func drawFace(_ f: Face, _ color: inout [UInt32], _ alpha: inout [UInt8]) {
        let C = V(f.c.x * Kd, f.c.y * Kd)
        let cx = Int(C.x.rounded()), cy = Int(C.y.rounded())
        func put(_ x: Int, _ dy: Int, _ c: UInt32, _ a: UInt8 = 255) {
            let y = cy + (f.upsideDown ? -dy : dy)
            guard x >= 0, y >= 0, x < PW, y < PH else { return }
            // Les moustaches ne se dessinent que dans le vide, autour de la tête.
            if c == whisker && alpha[y * PW + x] > 80 { return }
            color[y * PW + x] = c; alpha[y * PW + x] = a
        }
        func stamp(_ rows: [String], x0: Int, top: Int) {
            for (r, row) in rows.enumerated() {
                for (i, ch) in row.enumerated() {
                    let c: UInt32
                    switch ch {
                    case "k", "P": c = outline
                    case "g": c = glint
                    case "a": c = amber
                    case "A": c = amberDark
                    case "p": c = pink[2]
                    case "q": c = pink[1]
                    default: continue
                    }
                    put(x0 + i, top - r, c)
                }
            }
        }
        func eye(_ x0: Int, near: Bool, mirror: Bool = false) {
            if f.closed { stamp(near ? eyeClosed : eyeClosedFar, x0: x0, top: 0); return }
            var rows = near ? eyeNear : eyeFar
            if mirror { rows = rows.map { String($0.reversed()) } }
            stamp(rows, x0: x0, top: rows.count / 2)
        }
        func whiskers(from x0: Int, dir: Int, dy0: Int, slopes: [Double], length: Int) {
            for (k, slope) in slopes.enumerated() {
                for j in 1...length {
                    let fade = UInt8(max(60, 190 - j * 18))
                    put(x0 + dir * j, dy0 - k * 2 + Int((Double(j) * slope).rounded()), whisker, fade)
                }
            }
        }
        if f.front {
            // En trois-quarts, les traits glissent vers le museau et l'œil du fond rétrécit.
            let ox = Int((f.turn * 1.5 * Kd).rounded())
            let mx = Int((f.turn * 1.3 * Kd).rounded())
            if f.turn > 0.5 {
                eye(cx + ox - 2 - eyeFar[0].count, near: false, mirror: true)
            } else {
                eye(cx - 3 - eyeNear[0].count, near: true, mirror: true)
            }
            eye(cx + ox + 3, near: true)
            stamp(["qppq", ".qq."], x0: cx + mx - 2, top: -5)
            stamp(["k..k", ".kk."], x0: cx + mx - 2, top: -7)
            whiskers(from: cx + mx - 6, dir: -1, dy0: -8, slopes: [-0.3, 0.1], length: 6)
            whiskers(from: cx + mx + 5, dir: 1, dy0: -8, slopes: [-0.3, 0.1], length: 6)
        } else {
            eye(cx - 2 - eyeFar[0].count, near: false)
            eye(cx + 3, near: true)
            let nx = Int((C.x + f.rx * Kd - 3.5).rounded())
            stamp(["pq", "qq"], x0: nx, top: -3)
            stamp(["k."], x0: nx - 1, top: -5)
            whiskers(from: nx + 1, dir: 1, dy0: -6, slopes: [-0.3, 0.05], length: 6)
        }
    }

    // MARK: - Outils de rastérisation

    private static func sample(_ p: Part, _ px: Double, _ py: Double, _ x: Int, _ y: Int) -> (Double, Double, Double)? {
        switch p.shape {
        case let .ellipse(c, rx, ry, rot):
            let dx = px - c.x, dy = py - c.y
            let cs = cos(rot), sn = sin(rot)
            let qx = dx * cs + dy * sn, qy = -dx * sn + dy * cs
            let u = qx / rx, v = qy / ry
            let d = (u * u + v * v).squareRoot()
            let ang = atan2(v, u)
            let tuft = (vnoise(ang * 3.0 + 20, 3, 5) - 0.5) * 2.4 * p.fluff + (hash(x / K, y / K, 7) - 0.5) * p.fluff * 0.35
            guard d < 1 + tuft else { return nil }
            let dd = min(d, 1)
            let nz = (1 - dd * dd).squareRoot()
            let nu = d > 0 ? u / d * dd : 0, nv = d > 0 ? v / d * dd : 0
            return normalize(nu * cs - nv * sn, nu * sn + nv * cs, nz + 0.15)
        case let .capsule(a, b, ra, rb):
            let ab = b - a
            let len2 = max(1e-6, ab.x * ab.x + ab.y * ab.y)
            let t = max(0, min(1, ((px - a.x) * ab.x + (py - a.y) * ab.y) / len2))
            let cp = a + ab * t
            let r = ra + (rb - ra) * t
            let ox = px - cp.x, oy = py - cp.y
            let dist = (ox * ox + oy * oy).squareRoot()
            let tuft = (hash(x / K, y / K, 9) - 0.5) * 1.4 * p.fluff
            guard dist < r * (1 + tuft) else { return nil }
            let s = min(1, dist / r)
            let nx = dist > 0 ? ox / dist * s : 0, ny = dist > 0 ? oy / dist * s : 0
            return normalize(nx, ny, (1 - s * s).squareRoot() + 0.15)
        case let .poly(pts):
            var inside = false
            var j = pts.count - 1
            for i in 0..<pts.count {
                let a = pts[i], b = pts[j]
                if (a.y > py) != (b.y > py), px < (b.x - a.x) * (py - a.y) / (b.y - a.y) + a.x { inside.toggle() }
                j = i
            }
            return inside ? normalize(-0.25, 0.45, 0.85) : nil
        }
    }

    private static func bounds(_ s: Shape) -> (Int, Int, Int, Int) {
        var minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9
        func add(_ v: V, _ r: Double) { minX = min(minX, v.x - r); maxX = max(maxX, v.x + r); minY = min(minY, v.y - r); maxY = max(maxY, v.y + r) }
        switch s {
        case let .ellipse(c, rx, ry, _): add(c, max(rx, ry) * 1.5)
        case let .capsule(a, b, ra, rb): add(a, ra * 1.5); add(b, rb * 1.5)
        case let .poly(pts): pts.forEach { add($0, 0) }
        }
        return (max(0, Int(floor(minX * Kd))), max(0, Int(floor(minY * Kd))), min(PW - 1, Int(ceil(maxX * Kd))), min(PH - 1, Int(ceil(maxY * Kd))))
    }

    private static func rampFor(_ m: Mat, _ x: Int, _ y: Int, _ split: Double) -> [UInt32] {
        switch m {
        case .coat: return tortie(x, y)
        case .tail: return fbm(Double(x) / Kd + 40, Double(y) / Kd) > 0.72 ? brown : grey
        case .cream: return fbm(Double(x) / Kd + 80, Double(y) / Kd) > 0.8 ? ginger : cream
        case .pink: return pink
        case .black: return black
        case .face:
            let fx = (Double(x) + 0.5) / Kd
            let ax = Double(x) / Kd, ay = Double(y) / Kd
            // Frontière irrégulière entre le côté noir et le côté roux, liste noire au milieu
            let jitter = (vnoise(0, ay * 0.8, 13) - 0.5) * 2.4
            if abs(fx - split - jitter) < 0.9 { return black }
            if fx < split + jitter { return fbm(ax, ay + 50) > 0.66 ? (fbm(ax + 3, ay) > 0.55 ? orange : brown) : black }
            return fbm(ax, ay + 50) > 0.72 ? brown : (fbm(ax + 9, ay) > 0.5 ? orange : ginger)
        }
    }

    private static func tortie(_ x: Int, _ y: Int) -> [UInt32] {
        let n = fbm(Double(x) / Kd, Double(y) / Kd)
        if n < 0.36 { return black }
        if n < 0.49 { return brown }
        if n < 0.76 { return orange }
        return ginger
    }

    private static func bayer(_ x: Int, _ y: Int) -> Double {
        let m: [[Double]] = [[0, 0.5], [0.75, 0.25]]
        return m[y & 1][x & 1] - 0.375
    }

    static func hash(_ x: Int, _ y: Int, _ s: Int) -> Double {
        var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263 &+ s &* 1_274_126_177)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Double(h & 0xFFFF) / 65535
    }

    static func vnoise(_ x: Double, _ y: Double, _ s: Int) -> Double {
        let xi = Int(floor(x)), yi = Int(floor(y))
        let fx = x - floor(x), fy = y - floor(y)
        let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)
        let a = hash(xi, yi, s), b = hash(xi + 1, yi, s), c = hash(xi, yi + 1, s), d = hash(xi + 1, yi + 1, s)
        let top = a + (b - a) * sx, bottom = c + (d - c) * sx
        return top + (bottom - top) * sy
    }

    static func fbm(_ x: Double, _ y: Double) -> Double {
        0.65 * vnoise(x / 6, y / 5, 1) + 0.35 * vnoise(x / 2.5, y / 2.5, 2)
    }

    private static func normalize(_ x: Double, _ y: Double, _ z: Double) -> (Double, Double, Double) {
        let l = max(1e-6, (x * x + y * y + z * z).squareRoot())
        return (x / l, y / l, z / l)
    }

    private static func makeImage(_ color: [UInt32], _ alpha: [UInt8]) -> CGImage {
        var bytes = [UInt8](repeating: 0, count: PW * PH * 4)
        for y in 0..<PH {
            for x in 0..<PW {
                let src = y * PW + x
                let dst = ((PH - 1 - y) * PW + x) * 4
                let a = alpha[src]
                guard a > 0 else { continue }
                let c = color[src]
                let f = Double(a) / 255
                bytes[dst] = UInt8(Double((c >> 16) & 0xFF) * f)
                bytes[dst + 1] = UInt8(Double((c >> 8) & 0xFF) * f)
                bytes[dst + 2] = UInt8(Double(c & 0xFF) * f)
                bytes[dst + 3] = a
            }
        }
        let ctx = CGContext(data: &bytes, width: PW, height: PH, bitsPerComponent: 8, bytesPerRow: PW * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }

    // MARK: - Pelote de laine

    static func yarnImage() -> CGImage {
        let size = 11 * K
        let red: [UInt32] = [0x1C3466, 0x2C55A3, 0x4A7FD0, 0x8DB5EE] // pelote bleue
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        let L = normalize(-0.45, 0.62, 0.64)
        for y in 0..<size {
            for x in 0..<size {
                let u = (Double(x) + 0.5 - 5.5 * Kd) / (5 * Kd), v = (Double(y) + 0.5 - 5.5 * Kd) / (5 * Kd)
                let d = (u * u + v * v).squareRoot()
                guard d <= 1 else { continue }
                let nz = (1 - d * d).squareRoot()
                let l = max(0, -u * L.0 - v * L.1 + nz * L.2) // v inversé : y du haut vers le bas
                var tone = Int(floor(l * 3.4 - 0.3 + bayer(x, y)))
                if (x + y) % (3 * K) < K { tone -= 1 }               // brins enroulés
                if (x - y + 40) % (5 * K) == 0 { tone -= 1 }
                tone = min(3, max(0, tone))
                let c = d > 0.92 ? outline : red[tone]
                let i = (y * size + x) * 4
                bytes[i] = UInt8((c >> 16) & 0xFF); bytes[i + 1] = UInt8((c >> 8) & 0xFF); bytes[i + 2] = UInt8(c & 0xFF); bytes[i + 3] = 255
            }
        }
        let ctx = CGContext(data: &bytes, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }
}
