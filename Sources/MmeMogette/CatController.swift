import AppKit
import QuartzCore

enum CatState {
    case sitting, walking, stretching, sleeping, chasing, petted, rearing, lounging, grooming, offeringPaw
}

/// Petite particule qui flotte (cœur, Z de sommeil).
private struct Floater {
    let layer: CALayer
    var velocity: CGPoint
    var life: TimeInterval
    let maxLife: TimeInterval
}

/// Le cerveau du chat : machine à états + rendu de ses calques.
/// Toutes les distances sont en « pixels d'art » multipliés par `scale` (points par pixel d'art).
@MainActor
final class CatController {
    let root: CALayer
    private(set) var sprites: SpriteLibrary
    private let cat = CALayer()

    private(set) var scale: CGFloat = 4
    private var walkRange: ClosedRange<CGFloat> = 0...800 // centre du chat, coordonnées locales

    private(set) var x: CGFloat = 300
    private var hop: CGFloat = 0
    private var hopVelocity: CGFloat = 0
    private var facingRight = true

    private(set) var state: CatState = .sitting
    private var stateElapsed: TimeInterval = 0
    private var stateDuration: TimeInterval = 3
    private var afterStretch: CatState = .sitting
    private var targetX: CGFloat = 0
    private var animClock: TimeInterval = 0
    private var blinkCountdown: TimeInterval = 3
    private var blinking: TimeInterval = 0
    private var zCountdown: TimeInterval = 0
    private var awakeFor: TimeInterval = 0

    /// Pose bloquée depuis le menu : le chat y reste jusqu'à ce qu'on le libère.
    private(set) var lockedPose: CatState?

    private var yarn: YarnToy?
    private var crouch: TimeInterval = 0 // temps restant accroupie avant de bondir
    private var floaters: [Floater] = []

    // Vitesses en pixels d'art par seconde
    private let walkSpeed: CGFloat = 21
    private var walkDistance: CGFloat = 0
    private let strideLength: CGFloat = 14  // 84 pixels sur la planche de marche à 6×
    private let runSpeed: CGFloat = 130

    init(root: CALayer, sprites: SpriteLibrary) {
        self.root = root
        self.sprites = sprites
        cat.anchorPoint = CGPoint(x: 0.5, y: 0)
        root.addSublayer(cat)
        useSprites(sprites)
        enter(.sitting)
    }

    func useSprites(_ sprites: SpriteLibrary) {
        self.sprites = sprites
        let smooth = sprites.isCustom && !sprites.pixelMode
        cat.magnificationFilter = smooth ? .linear : .nearest
        cat.minificationFilter = smooth ? .trilinear : .nearest
    }

    /// Rectangle du chat dans les coordonnées du calque racine (pour le clic).
    var hitRect: CGRect { cat.frame.insetBy(dx: -scale, dy: -scale) }

    func configure(scale: CGFloat, minX: CGFloat, maxX: CGFloat) {
        self.scale = scale
        let half = CGFloat(sprites.frame(.sit, 0).width) / CGFloat(sprites.unitPixels) * scale / 2
        let lo = minX + half, hi = max(lo, maxX - half)
        walkRange = lo...hi
        x = min(max(x, lo), hi)
        targetX = min(max(targetX, lo), hi)
        yarn?.scale = scale
        render()
    }

    // MARK: - Commandes (menu, clic)

    func lock(_ pose: CatState?) {
        lockedPose = pose
        if let pose { enter(pose) } else { enter(.sitting) }
    }

    func play() { enter(.chasing) }
    func nap() { enter(.sleeping) }
    func stretchNow() { afterStretch = .sitting; enter(.stretching) }
    func stroll() { enter(.walking) }
    func rearUp() { enter(.rearing) }
    func rollOver() { enter(.lounging) }
    func givePaw() { enter(.offeringPaw) }
    func groom() { enter(.grooming) }

    func pet() {
        spawnFloater(sprites.heart, rising: true)
        if lockedPose != nil { return } // bloqué : il accepte la caresse sans bouger
        switch state {
        case .sleeping:
            afterStretch = .sitting
            enter(.stretching)
        case .lounging:
            stateDuration = max(stateDuration, stateElapsed + 4) // elle adore les grattouilles
        case .chasing:
            break
        default:
            Double.random(in: 0..<1) < 0.3 ? enter(.lounging) : enter(.petted)
        }
    }

    // MARK: - Machine à états

    private func enter(_ new: CatState) {
        if state == .chasing && new != .chasing { yarn?.leave() }
        state = new
        stateElapsed = 0
        animClock = 0
        switch new {
        case .sitting:
            stateDuration = .random(in: 3...8)
        case .walking:
            walkDistance = 0
            let span = walkRange.upperBound - walkRange.lowerBound
            var t = CGFloat.random(in: walkRange)
            if abs(t - x) < min(110 * scale, span / 3) { // éviter les micro-promenades
                t = x < walkRange.lowerBound + span / 2 ? walkRange.upperBound - CGFloat.random(in: 0...span / 4)
                                                       : walkRange.lowerBound + CGFloat.random(in: 0...span / 4)
            }
            targetX = t
            facingRight = targetX > x
            stateDuration = .infinity
        case .stretching:
            stateDuration = sprites.isCustom ? 3.4 : 2.2
        case .offeringPaw:
            stateDuration = 1.8
        case .grooming:
            stateDuration = .random(in: 3...6)
        case .sleeping:
            stateDuration = .random(in: 25...70)
            zCountdown = 1
        case .chasing:
            stateDuration = .random(in: 12...18)
            if yarn == nil || yarn?.isLeaving == true {
                yarn?.remove()
                let dir: CGFloat = facingRight ? 1 : -1
                var start = x + dir * 160 * scale
                if !walkRange.contains(start) { start = x - dir * 160 * scale }
                start = min(max(start, walkRange.lowerBound), walkRange.upperBound)
                yarn = YarnToy(root: root, image: sprites.yarn, scale: scale, x: start)
            }
        case .petted:
            stateDuration = 1.8
        case .rearing:
            stateDuration = .random(in: 2.2...3.5)
        case .lounging:
            stateDuration = .random(in: 6...14)
        }
        if lockedPose == new { stateDuration = .infinity }
    }

    private func decideNext() {
        let r = Double.random(in: 0..<1)
        if awakeFor > 150 && r < 0.4 { enter(.sleeping); return }
        switch r {
        case ..<0.50: enter(.walking)
        case ..<0.62: afterStretch = .walking; enter(.stretching)
        case ..<0.67: enter(.chasing)
        case ..<0.73: enter(.sleeping)
        case ..<0.79: enter(.rearing)
        case ..<0.85: enter(.lounging)
        case ..<0.92: enter(.grooming)
        case ..<0.96: enter(.offeringPaw)
        default: enter(.sitting)
        }
    }

    // MARK: - Boucle

    func tick(_ dt: TimeInterval) {
        stateElapsed += dt
        animClock += dt
        awakeFor = state == .sleeping ? 0 : awakeFor + dt

        switch state {
        case .sitting:
            if stateElapsed > stateDuration { decideNext() }
        case .walking:
            let remaining = abs(targetX - x) / scale
            let start = min(1, 0.3 + CGFloat(stateElapsed) / 0.22)
            let stop = min(1, max(0.3, (remaining / 3).squareRoot()))
            let step = walkSpeed * min(start, stop) * scale * CGFloat(dt)
            walkDistance += min(remaining, step / scale)
            if abs(targetX - x) <= step { x = targetX; enter(.sitting) }
            else { x += targetX > x ? step : -step }
        case .stretching:
            if stateElapsed > stateDuration { enter(afterStretch) }
        case .sleeping:
            zCountdown -= dt
            if zCountdown <= 0 { spawnFloater(sprites.zee, rising: true); zCountdown = 1.8 }
            if stateElapsed > stateDuration { afterStretch = .sitting; enter(.stretching) }
        case .chasing:
            tickChase(dt)
        case .petted, .rearing, .grooming, .offeringPaw:
            if stateElapsed > stateDuration { enter(.sitting) }
        case .lounging:
            if stateElapsed > stateDuration { afterStretch = .sitting; enter(.stretching) }
        }

        // Saut (bond sur la pelote)
        if hop > 0 || hopVelocity > 0 {
            hopVelocity -= 600 * scale * CGFloat(dt)
            hop += hopVelocity * CGFloat(dt)
            if hop <= 0 { hop = 0; hopVelocity = 0 }
        }

        // Clignement des yeux
        blinkCountdown -= dt
        if blinkCountdown <= 0 { blinking = 0.15; blinkCountdown = .random(in: 2.5...6) }
        blinking = max(0, blinking - dt)

        yarn?.update(dt, range: walkRange, catX: x)
        if let y = yarn, y.isGone { yarn = nil }
        updateFloaters(dt)
        render()
    }

    private func tickChase(_ dt: TimeInterval) {
        guard let yarn else { enter(.sitting); return }
        if stateElapsed > stateDuration { enter(.sitting); return }
        let dx = yarn.x - x
        let reach = 26 * scale
        if abs(dx) > reach {
            facingRight = dx > 0
            let step = runSpeed * scale * CGFloat(dt)
            x += dx > 0 ? min(step, dx - reach) : max(-step, dx + reach)
        } else if hop == 0 && crouch <= 0 {
            facingRight = dx > 0
            crouch = 0.55                       // se ramasse, dandine… puis bondit
        } else if crouch > 0 {
            crouch -= dt
            if crouch > 0 { return }
            hopVelocity = 85 * scale
            hop = 0.01
            yarn.flee(from: x)
        }
        x = min(max(x, walkRange.lowerBound), walkRange.upperBound)
    }

    // MARK: - Particules

    private func spawnFloater(_ image: CGImage, rising: Bool) {
        let l = CALayer()
        l.contents = image
        l.magnificationFilter = .nearest
        let s = scale * 1.4
        l.bounds = CGRect(x: 0, y: 0, width: CGFloat(image.width) * s, height: CGFloat(image.height) * s)
        let headX = x + (facingRight ? 1 : -1) * CGFloat(CatRenderer.W) * scale * 0.3
        l.position = CGPoint(x: headX, y: CGFloat(sprites.artHeight) * scale + hop)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        root.addSublayer(l)
        CATransaction.commit()
        floaters.append(Floater(layer: l, velocity: CGPoint(x: (facingRight ? 1 : -1) * 4 * scale, y: 12 * scale),
                                life: 0, maxLife: 1.6))
    }

    private func updateFloaters(_ dt: TimeInterval) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for i in floaters.indices {
            floaters[i].life += dt
            let f = floaters[i]
            f.layer.position.x += f.velocity.x * CGFloat(dt) + sin(f.life * 6) * scale * 0.2
            f.layer.position.y += f.velocity.y * CGFloat(dt)
            f.layer.opacity = Float(max(0, 1 - f.life / f.maxLife))
        }
        floaters.removeAll { f in
            if f.life >= f.maxLife { f.layer.removeFromSuperlayer(); return true }
            return false
        }
        CATransaction.commit()
    }

    // MARK: - Rendu

    private func currentFrame() -> CGImage {
        switch state {
        case .sitting: return blinking > 0 ? sprites.frame(.blink, 0) : sprites.frame(.sit, Int(animClock / 0.22))
        case .petted: return sprites.frame(.blink, 0)
        case .walking: return sprites.frame(.walk, Int(walkDistance / strideLength * CGFloat(sprites.count(.walk))))
        case .offeringPaw:
            let count = sprites.count(.paw)
            // Lever, tenir la patte, puis rejouer les dessins en sens inverse.
            // Le temps de levée reste fini même si la pose est verrouillée.
            let lift = min(stateElapsed / 0.60, (stateDuration - stateElapsed) / 0.60)
            let step = Int(max(0, min(1, lift)) * Double(count))
            return step == 0 ? sprites.frame(.sit, 0) : sprites.frame(.paw, step - 1)
        case .grooming: return sprites.frame(.lick, Int(animClock / 0.16))
        case .stretching:
            let n = sprites.count(.stretch)
            if lockedPose == .stretching { return sprites.frame(.stretch, n / 2) }
            return sprites.frame(.stretch, min(n - 1, Int(stateElapsed / stateDuration * Double(n))))
        case .sleeping: return sprites.frame(.sleep, Int(animClock / 0.45))
        case .rearing: return sprites.frame(.rear, Int(animClock / (sprites.isCustom ? 0.16 : 0.35)))
        case .lounging: return sprites.frame(.back, Int(animClock / 0.3))
        case .chasing:
            if hop > 0 { return sprites.frame(.run, sprites.isCustom ? 0 : 2) }
            if crouch > 0 { return sprites.frame(.crouch, Int(animClock / 0.09)) }
            if let yarn, abs(yarn.x - x) <= 26 * scale + 1 { return sprites.frame(.sit, Int(animClock / 0.22)) }
            return sprites.frame(.run, Int(animClock / (sprites.isCustom ? 0.09 : 0.07)))
        }
    }

    private func render() {
        let img = currentFrame()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        cat.contents = img
        let k = CGFloat(sprites.unitPixels)
        cat.bounds = CGRect(x: 0, y: 0, width: CGFloat(img.width) / k * scale, height: CGFloat(img.height) / k * scale)
        cat.position = CGPoint(x: x.rounded(), y: hop.rounded())
        cat.transform = CATransform3DMakeScale(facingRight ? 1 : -1, 1, 1)
        CATransaction.commit()
    }
}
