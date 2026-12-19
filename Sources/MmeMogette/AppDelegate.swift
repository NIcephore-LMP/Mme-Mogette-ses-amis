import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let window = PlaygroundWindow()
    private var companion = Companion(rawValue: UserDefaults.standard.string(forKey: "companion") ?? "") ?? .mogette
    private lazy var mogette = SpriteLibrary()
    private lazy var maurice = SpriteLibrary(companion: .maurice)
    private var sprites: SpriteLibrary { companion == .maurice ? maurice : mogette }
    private var cat: CatController!
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var lastTick = CACurrentMediaTime()
    private var geometry: DockGeometry?
    private var geometryCheck: TimeInterval = 0
    private var catVisible = true

    /// Facteur de taille choisi dans le menu (0.75 petit, 1 normal, 1.4 grand).
    private var sizeFactor: CGFloat {
        get { let v = UserDefaults.standard.double(forKey: "sizeFactor"); return v > 0 ? v : 1 }
        set { UserDefaults.standard.set(Double(newValue), forKey: "sizeFactor") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        cat = CatController(root: window.playground.layer!, sprites: sprites)
        window.playground.onClick = { [weak self] in self?.cat.pet() }
        if let key = UserDefaults.standard.string(forKey: "lockedPose"), !key.isEmpty,
           let pose = Self.poses.first(where: { $0.key == key }) { cat.lock(pose.state) }
        setupStatusItem()
        relayout(force: true)
        window.orderFrontRegardless()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.relayout(force: true) }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.relayout(force: false) }
        }

        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        startDebugSnapshotsIfAsked()
    }

    /// Débogage : `MOGETTE_SNAPSHOT=/dossier` enregistre une image de la scène toutes les 1,5 s.
    private func startDebugSnapshotsIfAsked() {
        guard let dir = ProcessInfo.processInfo.environment["MOGETTE_SNAPSHOT"] else { return }
        var n = 0
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let layer = self.window.playground.layer else { return }
                let size = layer.bounds.size
                guard size.width > 0, let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                    bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                ctx.setFillColor(NSColor(hex: 0x3B4A63).cgColor)
                ctx.fill(CGRect(origin: .zero, size: size))
                layer.render(in: ctx)
                if let img = ctx.makeImage() {
                    PixelArt.writePNG(img, to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "snap%03d.png", n)))
                }
                n += 1
            }
        }
    }

    // MARK: - Boucle principale

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(now - lastTick, 0.1)
        lastTick = now

        // Le Dock peut changer (taille, masquage, position) : on vérifie toutes les 2 s.
        geometryCheck += dt
        if geometryCheck > 2 { geometryCheck = 0; relayout(force: false) }

        cat.tick(dt)

        // Le chat est cliquable ; le reste de la fenêtre laisse passer les clics.
        let mouse = NSEvent.mouseLocation
        let local = CGPoint(x: mouse.x - window.frame.minX, y: mouse.y - window.frame.minY)
        let overCat = catVisible && cat.hitRect.contains(local)
        if window.ignoresMouseEvents == overCat { window.ignoresMouseEvents = !overCat }
    }

    /// Recalcule la taille du chat et la position de la fenêtre selon l'écran et le Dock.
    private func relayout(force: Bool) {
        let g = DockGeometry.current()
        guard force || g != geometry else { return }
        geometry = g

        // Taille : environ 80 % de la hauteur du Dock, en multiple entier de pixels (pixel art net).
        let target = g.dockHeight * 0.7 * sizeFactor
        // Échelle = points par unité d'art.
        let backing = NSScreen.screens.first { $0.frame == g.screenFrame }?.backingScaleFactor ?? 2
        // Un pixel du dessin = un nombre entier de pixels physiques, pour rester net.
        let step = sprites.isCustom ? 0.25 / backing : CGFloat(CatRenderer.K) / backing
        var scale = ((target / CGFloat(sprites.artHeight)) / step).rounded() * step
        // Garde-fou pour les très petits / très grands écrans.
        let maxByWidth = (g.screenFrame.width / 8 / CGFloat(CatRenderer.W) / step).rounded(.down) * step
        scale = min(max(scale, step), max(step, min(6, maxByWidth)))

        let height = CGFloat(CatRenderer.H) * scale * 1.8
        let sink = g.onDock ? scale * 1.5 : 0 // les pattes posées sur le rebord du Dock
        let frame = CGRect(x: g.screenFrame.minX, y: g.floorY - sink, width: g.screenFrame.width, height: height)
        window.setFrame(frame, display: false)
        cat.configure(scale: scale, minX: g.minX - g.screenFrame.minX, maxX: g.maxX - g.screenFrame.minX)
    }

    // MARK: - Menu de la barre des menus

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let url = Bundle.main.url(forResource: "MenuPaw", withExtension: "png"),
           let paw = PixelArt.load(url) {
            let icon = NSImage(cgImage: PixelArt.upscale(paw, by: 2), size: NSSize(width: 16, height: 16))
            statusItem.button?.image = icon
        } else {
            statusItem.button?.image = NSApp.applicationIconImage
        }
        statusItem.button?.toolTip = "Mme Mogette et ses amis"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func item(_ title: String, _ action: Selector, checked: Bool = false, tag: Int = 0) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
            i.target = self
            i.state = checked ? .on : .off
            i.tag = tag
            return i
        }
        let companions = NSMenu()
        for candidate in Companion.allCases {
            let option = item(candidate.name, #selector(selectCompanion(_:)), checked: candidate == companion)
            option.representedObject = candidate.rawValue
            companions.addItem(option)
        }
        let choose = NSMenuItem(title: "Compagnon", action: nil, keyEquivalent: "")
        choose.submenu = companions
        menu.addItem(choose)
        menu.addItem(.separator())
        menu.addItem(item("Jouer à la ficelle", #selector(menuPlay)))
        menu.addItem(item("Faire une sieste", #selector(menuNap)))
        menu.addItem(item("S'étirer", #selector(menuStretch)))
        menu.addItem(item("Se promener", #selector(menuWalk)))
        menu.addItem(item("Se mettre debout", #selector(menuRear)))
        menu.addItem(item("Se rouler sur le dos", #selector(menuBack)))
        menu.addItem(item("Faire sa toilette", #selector(menuLick)))

        let lockMenu = NSMenu()
        for (idx, pose) in Self.poses.enumerated() {
            lockMenu.addItem(item(pose.name, #selector(menuLock(_:)), checked: cat.lockedPose == pose.state, tag: idx))
        }
        let lockItem = NSMenuItem(title: "Bloquer dans une position", action: nil, keyEquivalent: "")
        lockItem.submenu = lockMenu
        lockItem.state = cat.lockedPose != nil ? .on : .off
        menu.addItem(lockItem)
        menu.addItem(.separator())

        let sizeMenu = NSMenu()
        for (idx, (name, f)) in [("Petit", 0.75), ("Normal", 1.0), ("Grand", 1.4)].enumerated() {
            sizeMenu.addItem(item(name, #selector(menuSize(_:)), checked: abs(sizeFactor - f) < 0.01, tag: idx))
        }
        let sizeItem = NSMenuItem(title: "Taille", action: nil, keyEquivalent: "")
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)

        menu.addItem(item("Rester sur la largeur du Dock…", #selector(menuAccessibility),
                          checked: AXIsProcessTrusted()))
        menu.addItem(item("Ouvrir à l'ouverture de session", #selector(menuLogin),
                          checked: SMAppService.mainApp.status == .enabled))
        menu.addItem(item(catVisible ? "Cacher le chat" : "Montrer le chat", #selector(menuToggle)))
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quitter Mme Mogette et ses amis", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    @objc private func selectCompanion(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String,
              let next = Companion(rawValue: value), next != companion else { return }
        companion = next
        cat.useSprites(sprites)
        relayout(force: true)
        UserDefaults.standard.set(value, forKey: "companion")
    }

    static let poses: [(name: String, key: String, state: CatState?)] = [
        ("Libre (ne pas bloquer)", "", nil),
        ("Assis", "sitting", .sitting),
        ("Endormi", "sleeping", .sleeping),
        ("Debout", "rearing", .rearing),
        ("Sur le dos", "lounging", .lounging),
        ("En train de faire sa toilette", "grooming", .grooming),
        ("Étiré", "stretching", .stretching),
    ]

    @objc private func menuLock(_ sender: NSMenuItem) {
        let pose = Self.poses[sender.tag]
        cat.lock(pose.state)
        UserDefaults.standard.set(pose.key, forKey: "lockedPose")
    }

    /// Une action du menu libère le chat s'il était bloqué.
    private func unlocked(_ action: () -> Void) {
        if cat.lockedPose != nil { cat.lock(nil); UserDefaults.standard.set("", forKey: "lockedPose") }
        action()
    }

    @objc private func menuPlay() { unlocked { cat.play() } }
    @objc private func menuNap() { unlocked { cat.nap() } }
    @objc private func menuStretch() { unlocked { cat.stretchNow() } }
    @objc private func menuWalk() { unlocked { cat.stroll() } }
    @objc private func menuRear() { unlocked { cat.rearUp() } }
    @objc private func menuBack() { unlocked { cat.rollOver() } }
    @objc private func menuLick() { unlocked { cat.groom() } }

    @objc private func menuSize(_ sender: NSMenuItem) {
        sizeFactor = [0.75, 1.0, 1.4][sender.tag]
        relayout(force: true)
    }

    @objc private func menuAccessibility() {
        if AXIsProcessTrusted() { relayout(force: true); return }
        let alert = NSAlert()
        alert.messageText = "Garder le chat sur le Dock"
        alert.informativeText = "Pour connaître la largeur exacte du Dock, l’app Mme Mogette et ses amis a besoin de l'autorisation « Accessibilité ». Sans elle, le chat se promène sur toute la largeur de l'écran."
        alert.addButton(withTitle: "Autoriser…")
        alert.addButton(withTitle: "Plus tard")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { DockGeometry.requestAccessibility() }
    }

    @objc private func menuLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert(error: error)
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func menuToggle() {
        catVisible.toggle()
        if catVisible { window.orderFrontRegardless() } else { window.orderOut(nil) }
    }
}
