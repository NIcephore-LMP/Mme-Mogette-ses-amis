import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let window = PlaygroundWindow()
    private var companion = Companion(rawValue: UserDefaults.standard.string(forKey: "companion") ?? "") ?? .mogette
    /// Réglages de travail d'Antoine (mode pixel art, palette) : invisibles dans l'app publique.
    /// Sur son Mac : `defaults write app.mmemogette.desktop optionsDeveloppeur -bool true`.
    private static let optionsDeveloppeur = UserDefaults.standard.bool(forKey: "optionsDeveloppeur")
    private var pixelMode = optionsDeveloppeur ? UserDefaults.standard.bool(forKey: "companionPixelMode") : true
    private var colorVersion = optionsDeveloppeur ? PixelColorVersion.saved(in: .standard) : .v2
    private var libraries: [Companion: SpriteLibrary] = [:]
    private var sprites: SpriteLibrary {
        if let library = libraries[companion] { return library }
        let library = SpriteLibrary(companion: companion, pixelMode: pixelMode, colorVersion: colorVersion)
        libraries[companion] = library
        return library
    }
    private var cat: CatController!
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var lastTick = CACurrentMediaTime()
    private var geometry: DockGeometry?
    private var geometryCheck: TimeInterval = 0
    private var catVisible = true
    private let messagerie = Messagerie()
    private let bulleMessage = FenetreBulle()
    private let bulleSaisie = BulleSaisie()
    private var bulleAffichee: MessageChat?        // message reçu affiché en bulle
    private var bullePerso: (texte: String, jusqua: Date)?  // ce que notre chat vient de dire
    private var reponseA: String?
    private lazy var fenetreMessagerie = FenetreMessagerie(messagerie: messagerie) { [weak self] in self?.companion.rawValue ?? "" }

    /// Facteur de taille choisi dans le menu (0.75 petit, 1 normal, 1.4 grand).
    private var sizeFactor: CGFloat {
        get { let v = UserDefaults.standard.double(forKey: "sizeFactor"); return v > 0 ? v : 1 }
        set { UserDefaults.standard.set(Double(newValue), forKey: "sizeFactor") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        cat = CatController(root: window.playground.layer!, sprites: sprites)
        window.playground.onClick = { [weak self] in self?.cat.pet() }
        window.playground.onDoubleClick = { [weak self] in self?.ouvrirSaisie() }
        bulleMessage.onClic = { [weak self] in self?.fermerBulle() }
        bulleSaisie.onClic = { }
        bulleSaisie.onChange = { [weak self] in self?.dessinerSaisie() }
        bulleSaisie.onFermer = { [weak self] in self?.bulleSaisie.orderOut(nil) }
        bulleSaisie.onEnvoi = { [weak self] t in self?.envoyerDepuisBulle(t) }
        if let key = UserDefaults.standard.string(forKey: "lockedPose"), !key.isEmpty,
           let pose = Self.poses.first(where: { $0.key == key }) { cat.lock(pose.state) }
        setupStatusItem()
        messagerie.onChange = { [weak self] in self?.messagerieChange() }
        fenetreMessagerie.snapshotSiDemande()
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
        placerBulles()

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
        if Self.optionsDeveloppeur {
            menu.addItem(item("Mode pixel art", #selector(togglePixelMode), checked: pixelMode))
        }
        if Self.optionsDeveloppeur && pixelMode && companion != .maurice {
            let palettes = NSMenu()
            for version in PixelColorVersion.allCases {
                let option = item(version.rawValue, #selector(selectPalette(_:)), checked: version == colorVersion)
                option.representedObject = version.rawValue
                palettes.addItem(option)
            }
            let paletteItem = NSMenuItem(title: "Palette", action: nil, keyEquivalent: "")
            paletteItem.submenu = palettes
            menu.addItem(paletteItem)
        }
        menu.addItem(.separator())
        menu.addItem(item("Jouer à la ficelle", #selector(menuPlay)))
        menu.addItem(item("Faire une sieste", #selector(menuNap)))
        menu.addItem(item("S'étirer", #selector(menuStretch)))
        menu.addItem(item("Se promener", #selector(menuWalk)))
        menu.addItem(item("Se mettre debout", #selector(menuRear)))
        menu.addItem(item("Se rouler sur le dos", #selector(menuBack)))
        menu.addItem(item("Donner la patte", #selector(menuPaw)))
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

        let chat = NSMenu()
        chat.addItem(item("Activer la messagerie", #selector(menuMessagerieActive), checked: messagerie.actif))
        if messagerie.actif {
            let n = messagerie.nonLus
            chat.addItem(item("Écrire un message… (double-clic sur le chat)", #selector(menuEcrire)))
            chat.addItem(item(n > 0 ? "Historique (\(n) non lu\(n > 1 ? "s" : ""))…" : "Historique des 7 derniers jours…", #selector(menuMessagerieOuvrir)))
            chat.addItem(.separator())
            chat.addItem(item("Pseudo : \(messagerie.pseudo)…", #selector(menuMessageriePseudo)))
            chat.addItem(item("Code d'accès…", #selector(menuMessagerieCode)))
        }
        let chatItem = NSMenuItem(title: messagerie.nonLus > 0 ? "Messagerie (\(messagerie.nonLus))" : "Messagerie", action: nil, keyEquivalent: "")
        chatItem.submenu = chat
        menu.addItem(chatItem)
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

    @objc private func togglePixelMode() {
        pixelMode.toggle()
        UserDefaults.standard.set(pixelMode, forKey: "companionPixelMode")
        refreshSprites()
    }

    @objc private func selectPalette(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String,
              let version = PixelColorVersion(rawValue: key), version != colorVersion else { return }
        colorVersion = version
        UserDefaults.standard.set(version.rawValue, forKey: "pixelColorVersion")
        refreshSprites()
    }

    private func refreshSprites() {
        libraries.removeAll()
        cat.useSprites(sprites)
        relayout(force: true)
    }

    static let poses: [(name: String, key: String, state: CatState?)] = [
        ("Libre (ne pas bloquer)", "", nil),
        ("Assis", "sitting", .sitting),
        ("Endormi", "sleeping", .sleeping),
        ("Debout", "rearing", .rearing),
        ("Sur le dos", "lounging", .lounging),
        ("En train de faire sa toilette", "grooming", .grooming),
        ("Patte tendue", "offeringPaw", .offeringPaw),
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
    @objc private func menuPaw() { unlocked { cat.givePaw() } }
    @objc private func menuLick() { unlocked { cat.groom() } }

    // MARK: - Messagerie

    private func messagerieChange() {
        fenetreMessagerie.rafraichir()
        montrerProchaineBulle()
        let n = messagerie.nonLus
        statusItem.button?.title = n > 0 ? " \(n)" : ""
        statusItem.button?.imagePosition = .imageLeading
    }

    /// Petite fenêtre de saisie ; renvoie nil si l'utilisateur annule.
    private func demander(_ titre: String, _ info: String, valeur: String, placeholder: String) -> String? {
        let alerte = NSAlert()
        alerte.messageText = titre
        alerte.informativeText = info
        alerte.addButton(withTitle: "OK")
        alerte.addButton(withTitle: "Annuler")
        let champ = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        champ.stringValue = valeur
        champ.placeholderString = placeholder
        alerte.accessoryView = champ
        alerte.window.initialFirstResponder = champ
        NSApp.activate(ignoringOtherApps: true)
        guard alerte.runModal() == .alertFirstButtonReturn else { return nil }
        let v = champ.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? nil : v
    }

    @objc private func menuMessagerieActive() {
        if messagerie.actif { messagerie.actif = false; return }
        if messagerie.pseudo.isEmpty {
            guard let p = demander("Ton pseudo", "Le nom que verront les autres utilisateurs de Mme Mogette.",
                                   valeur: NSFullUserName().components(separatedBy: " ").first ?? "", placeholder: "Pseudo") else { return }
            messagerie.pseudo = String(p.prefix(24))
        }
        if messagerie.code.isEmpty {
            guard let c = demander("Code d'accès", "Le code de la messagerie, que t'a donné la personne qui t'a envoyé l'app.",
                                   valeur: "", placeholder: "Code") else { return }
            messagerie.code = c
        }
        messagerie.actif = true
        ouvrirSaisie()
    }

    @objc private func menuMessagerieOuvrir() { fenetreMessagerie.montrer() }
    @objc private func menuEcrire() { ouvrirSaisie() }

    // MARK: - Bulles au-dessus du chat

    private let largeurTexte: CGFloat = 150

    /// Affiche le prochain message non lu (s'il n'y en a pas déjà un à l'écran).
    private func montrerProchaineBulle() {
        guard messagerie.actif, catVisible else { bulleMessage.orderOut(nil); bulleAffichee = nil; return }
        if let m = bulleAffichee, messagerie.aLire.contains(m) { return }
        guard let m = messagerie.aLire.first else {
            bulleAffichee = nil
            if bullePerso == nil { bulleMessage.orderOut(nil) }
            return
        }
        bulleAffichee = m
        bullePerso = nil
        var lignes: [PixelBubble.Ligne] = [.init(texte: m.pseudo + Self.quand(m.ts), couleur: PixelBubble.pseudo)]
        lignes += PixelBubble.couper(m.texte, largeur: largeurTexte).map { .init(texte: $0, couleur: PixelBubble.encre) }
        let reste = messagerie.aLire.count - 1
        lignes.append(.init(texte: reste > 0 ? "clic : suivant (\(reste))" : "clic : fermer", couleur: PixelBubble.discret))
        bulleMessage.afficher(PixelBubble.bulle(lignes), facteur: 2)
        placerBulles()
        bulleMessage.orderFrontRegardless()
        NSSound(named: "Pop")?.play()
    }

    /// « · hier 18:42 » ou « · lun. 14 déc. » pour un message qui n'est pas d'aujourd'hui.
    static func quand(_ ts: Double) -> String {
        let d = Date(timeIntervalSince1970: ts / 1000)
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        if cal.isDateInYesterday(d) { f.dateFormat = "HH:mm"; return " · hier " + f.string(from: d) }
        f.dateFormat = "EEE d MMM"
        return " · " + f.string(from: d)
    }

    private func fermerBulle() {
        if let m = bulleAffichee {
            reponseA = m.pseudo
            messagerie.marquerLu(m)   // déclenche montrerProchaineBulle via onChange
        } else {
            bullePerso = nil
            bulleMessage.orderOut(nil)
        }
    }

    private func ouvrirSaisie() {
        guard catVisible else { return }
        guard messagerie.actif else { menuMessagerieActive(); return }
        if let m = bulleAffichee { reponseA = m.pseudo; messagerie.marquerLu(m) }
        bulleMessage.orderOut(nil)
        bullePerso = nil
        messagerie.activite()
        bulleSaisie.ouvrir()
        dessinerSaisie()
    }

    private func dessinerSaisie() {
        let t = bulleSaisie.texte
        var lignes: [PixelBubble.Ligne] = []
        if let r = reponseA { lignes.append(.init(texte: "→ \(r)", couleur: PixelBubble.discret)) }
        if t.isEmpty {
            lignes.append(.init(texte: "Écris ton message_", couleur: PixelBubble.discret))
        } else {
            lignes += PixelBubble.couper(t + "_", largeur: largeurTexte).map { .init(texte: $0, couleur: PixelBubble.encre) }
        }
        lignes.append(.init(texte: "Entrée : envoyer  Échap : fermer", couleur: PixelBubble.discret))
        bulleSaisie.afficher(PixelBubble.bulle(lignes, largeurMin: 120), facteur: 2)
        placerBulles()
    }

    private func envoyerDepuisBulle(_ t: String) {
        bulleSaisie.orderOut(nil)
        reponseA = nil
        messagerie.publier(t, compagnon: companion.rawValue) { [weak self] probleme in
            guard let self else { return }
            // Notre chat « dit » le message pendant quelques secondes (ou le problème rencontré).
            let lignes: [PixelBubble.Ligne] = probleme.map { [.init(texte: "Pas envoyé :", couleur: PixelBubble.pseudo)]
                + PixelBubble.couper($0, largeur: self.largeurTexte).map { .init(texte: $0, couleur: PixelBubble.encre) } }
                ?? PixelBubble.couper(t, largeur: self.largeurTexte).map { .init(texte: $0, couleur: PixelBubble.encre) }
            guard self.bulleAffichee == nil else { return }
            self.bullePerso = (t, Date().addingTimeInterval(5))
            self.bulleMessage.afficher(PixelBubble.bulle(lignes), facteur: 2)
            self.placerBulles()
            self.bulleMessage.orderFrontRegardless()
        }
    }

    /// Garde les bulles au-dessus de la tête du chat, qui se déplace.
    private func placerBulles() {
        if let p = bullePerso, Date() > p.jusqua, bulleAffichee == nil { bullePerso = nil; bulleMessage.orderOut(nil) }
        let r = cat.hitRect
        let pointe = CGPoint(x: window.frame.minX + r.midX, y: window.frame.minY + r.maxY - 6)
        if bulleMessage.isVisible { bulleMessage.placer(au: pointe) }
        if bulleSaisie.isVisible { bulleSaisie.placer(au: pointe) }
    }

    @objc private func menuMessageriePseudo() {
        if let p = demander("Ton pseudo", "Le nom que verront les autres utilisateurs.", valeur: messagerie.pseudo, placeholder: "Pseudo") {
            messagerie.pseudo = String(p.prefix(24)); fenetreMessagerie.rafraichir()
        }
    }

    @objc private func menuMessagerieCode() {
        if let c = demander("Code d'accès", "Le code de la messagerie.", valeur: messagerie.code, placeholder: "Code") { messagerie.code = c }
    }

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
        if catVisible { window.orderFrontRegardless() } else { window.orderOut(nil); bulleSaisie.orderOut(nil) }
        montrerProchaineBulle()
    }
}
