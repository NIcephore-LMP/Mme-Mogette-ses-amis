import AppKit
import QuartzCore

/// Une pelote rouge qui roule sur le Dock en traînant sa ficelle.
@MainActor
final class YarnToy {
    private let ball = CALayer()
    private let string = CAShapeLayer()
    var scale: CGFloat
    private(set) var x: CGFloat
    private var vx: CGFloat = 0
    private var clock: TimeInterval = 0
    private var changeIn: TimeInterval = 0
    private(set) var isLeaving = false
    private(set) var isGone = false
    private var fade: Float = 1

    init(root: CALayer, image: CGImage, scale: CGFloat, x: CGFloat) {
        self.scale = scale
        self.x = x
        ball.contents = image
        ball.magnificationFilter = .nearest
        ball.anchorPoint = CGPoint(x: 0.5, y: 0)
        string.fillColor = nil
        string.strokeColor = NSColor(hex: 0xD94A4A).cgColor
        string.lineJoin = .miter
        CATransaction.begin(); CATransaction.setDisableActions(true)
        root.addSublayer(string)
        root.addSublayer(ball)
        CATransaction.commit()
    }

    func flee(from catX: CGFloat) {
        let dir: CGFloat = x >= catX ? 1 : -1
        vx = dir * CGFloat.random(in: 80...120) * scale
        changeIn = .random(in: 0.5...1.0)
    }

    func leave() { isLeaving = true }

    func remove() {
        ball.removeFromSuperlayer()
        string.removeFromSuperlayer()
        isGone = true
    }

    func update(_ dt: TimeInterval, range: ClosedRange<CGFloat>, catX: CGFloat) {
        guard !isGone else { return }
        clock += dt
        changeIn -= dt
        if !isLeaving && changeIn <= 0 {
            // Change d'avis : avance, recule ou s'arrête, comme tirée par une main invisible.
            let r = Double.random(in: 0..<1)
            let speed = CGFloat.random(in: 25...85) * scale
            vx = r < 0.2 ? 0 : (r < 0.6 ? speed : -speed)
            changeIn = .random(in: 0.5...1.6)
        }
        x += vx * CGFloat(dt)
        if !isLeaving {
            if x < range.lowerBound { x = range.lowerBound; vx = abs(vx) }
            if x > range.upperBound { x = range.upperBound; vx = -abs(vx) }
        } else {
            fade -= Float(dt) * 1.5
            if fade <= 0 { remove(); return }
        }
        render()
    }

    private func render() {
        let w = CGFloat(8) * scale * 0.75
        let moving = abs(vx) > 1
        let bounce = moving ? abs(sin(clock * 9)) * scale * 1.5 : 0
        CATransaction.begin(); CATransaction.setDisableActions(true)
        ball.bounds = CGRect(x: 0, y: 0, width: w, height: w)
        ball.position = CGPoint(x: x.rounded(), y: bounce.rounded())
        ball.opacity = fade
        string.opacity = fade

        // La ficelle traîne derrière la pelote, en ondulant.
        let back: CGFloat = vx >= 0 ? -1 : 1
        let path = CGMutablePath()
        let startX = x + back * w * 0.4
        path.move(to: CGPoint(x: startX, y: bounce + w * 0.3))
        let segments = 14
        for i in 1...segments {
            let t = CGFloat(i) / CGFloat(segments)
            let px = startX + back * t * 40 * scale
            let py = scale * 0.5 + abs(sin(t * 7 + CGFloat(clock) * 6)) * scale * 1.5 * (1 - t * 0.5)
            path.addLine(to: CGPoint(x: px, y: py))
        }
        string.lineWidth = max(1, scale * 0.5)
        string.path = path
        CATransaction.commit()
    }
}
