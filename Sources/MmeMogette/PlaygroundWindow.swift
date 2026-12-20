import AppKit

/// Fenêtre transparente, sans bord, posée juste au-dessus du Dock, sur toute la largeur de l'écran.
/// Elle laisse passer les clics partout, sauf sur le chat lui-même.
final class PlaygroundWindow: NSPanel {
    let playground = PlaygroundView()

    init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 800, height: 200),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isMovable = false
        hidesOnDeactivate = false
        // Au-dessus du Dock, sur tous les Bureaux, mais pas par-dessus les apps en plein écran.
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        contentView = playground
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class PlaygroundView: NSView {
    var onClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer = CALayer()
        layer?.masksToBounds = false
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { event.clickCount >= 2 ? onDoubleClick?() : onClick?() }
}
