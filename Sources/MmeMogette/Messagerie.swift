import AppKit

/// Un message de la messagerie (gardée 7 jours côté serveur).
struct MessageChat: Codable, Equatable {
    let id: String
    let ts: Double
    let pseudo: String
    let texte: String
    let compagnon: String?
}

/// Messagerie entre utilisateurs de l'app, hébergée sur Netlify.
/// Coupée par défaut : tant qu'elle n'est pas activée, l'app ne se connecte à rien.
@MainActor
final class Messagerie {
    static let serveurParDefaut = "https://mme-mogette.netlify.app"
    private let defaults = UserDefaults.standard

    var actif: Bool {
        get { defaults.bool(forKey: "messagerieActive") }
        set { defaults.set(newValue, forKey: "messagerieActive"); newValue ? demarrer() : arreter() }
    }
    var pseudo: String {
        get { defaults.string(forKey: "messageriePseudo") ?? "" }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "messageriePseudo") }
    }
    var code: String {
        get { defaults.string(forKey: "messagerieCode") ?? "" }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "messagerieCode"); reinitialiser() }
    }
    /// Adresse du serveur, modifiable avec : defaults write app.mmemogette.desktop messagerieServeur https://…
    var serveur: String { defaults.string(forKey: "messagerieServeur") ?? Self.serveurParDefaut }

    private(set) var messages: [MessageChat] = []
    /// Messages des autres pas encore lus (affichés en bulles, un par un).
    var aLire: [MessageChat] { messages.filter { $0.pseudo != pseudo && $0.ts > vuJusqua } }
    var nonLus: Int { aLire.count }
    private var vuJusqua: Double {
        get { defaults.double(forKey: "messagerieVu") }
        set { defaults.set(newValue, forKey: "messagerieVu") }
    }
    func marquerLu(_ m: MessageChat) {
        vuJusqua = max(vuJusqua, m.ts)
        onChange?()
    }
    /// Une conversation est « en cours » pendant 2 minutes après une activité : relève rapide.
    private var derniereActivite = Date.distantPast
    func activite() {
        let lent = Date().timeIntervalSince(derniereActivite) > 120
        derniereActivite = Date()
        if lent && actif { relever(); programmer() }
    }
    private(set) var etat = ""            // dernier problème rencontré, affiché dans la fenêtre
    var fenetreOuverte = false { didSet { if fenetreOuverte { activite() }; if actif { programmer() } } }
    var onChange: (() -> Void)?

    private var timer: Timer?
    private var jour = ""
    private var dernier: Double = 0
    private var enCours = false

    init() { if actif { demarrer() } }

    // MARK: - Relève

    /// Fenêtre ouverte : relève toutes les 2 s (quasi instantané). Fermée : toutes les 20 s, pour le compteur de non-lus.
    private var intervalle: TimeInterval { fenetreOuverte || Date().timeIntervalSince(derniereActivite) < 120 ? 3 : 30 }

    private func demarrer() {
        relever()
        programmer()
    }

    private func programmer() {
        timer?.invalidate()
        let t = Timer(timeInterval: intervalle, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.relever()
                if self.timer?.timeInterval != self.intervalle { self.programmer() } // conversation finie : on ralentit
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func arreter() {
        timer?.invalidate(); timer = nil
        messages = []; dernier = 0; jour = ""
        onChange?()
    }

    private func reinitialiser() {
        messages = []; dernier = 0; jour = ""; etat = ""
        if actif { relever() }
        onChange?()
    }

    /// Demande au serveur les messages plus récents que le dernier reçu.
    func relever() {
        guard actif, !enCours, !code.isEmpty, var comps = URLComponents(string: serveur + "/api/messages") else { return }
        comps.queryItems = [URLQueryItem(name: "depuis", value: String(Int64(dernier)))]
        guard let url = comps.url else { return }
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue(code, forHTTPHeaderField: "X-Code")
        enCours = true
        Task {
            let resultat = await Self.envoyer(req)
            self.enCours = false
            switch resultat {
            case .failure(let e): self.etat = e.localizedDescription
            case .success(let data):
                struct Reponse: Decodable { let jour: String; let messages: [MessageChat] }
                guard let r = try? JSONDecoder().decode(Reponse.self, from: data) else { self.etat = "Réponse illisible du serveur."; break }
                self.etat = ""
                if r.jour != self.jour { self.jour = r.jour; self.messages = []; self.dernier = 0 } // nouveau jour : tout repart de zéro
                let nouveaux = r.messages.filter { m in !self.messages.contains { $0.id == m.id } }
                guard !nouveaux.isEmpty else { break }
                self.messages = (self.messages + nouveaux).sorted { $0.ts < $1.ts }.suffix(300)
                self.dernier = self.messages.last?.ts ?? self.dernier
                if nouveaux.contains(where: { $0.pseudo != self.pseudo }) { self.activite() }
            }
            self.onChange?()
        }
    }

    /// Envoie un message ; `fini` reçoit nil si tout s'est bien passé, sinon le problème.
    func publier(_ texte: String, compagnon: String, fini: @escaping (String?) -> Void) {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let url = URL(string: serveur + "/api/messages") else { fini(nil); return }
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.setValue(code, forHTTPHeaderField: "X-Code")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["pseudo": pseudo, "texte": t, "compagnon": compagnon])
        Task {
            switch await Self.envoyer(req) {
            case .failure(let e): fini(e.localizedDescription)
            case .success: fini(nil); self.relever()
            }
        }
    }

    private struct Probleme: LocalizedError { let errorDescription: String? }

    private static func envoyer(_ req: URLRequest) async -> Result<Data, Error> {
        // `URLSession.data(for:)` demande macOS 12 : on passe par la version classique, présente sur macOS 11.
        let (recu, rep): (Data?, URLResponse?) = await withCheckedContinuation { suite in
            URLSession.shared.dataTask(with: req) { data, rep, _ in suite.resume(returning: (data, rep)) }.resume()
        }
        if let data = recu, let rep {
            let status = (rep as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(status) { return .success(data) }
            struct Err: Decodable { let erreur: String }
            let msg = (try? JSONDecoder().decode(Err.self, from: data))?.erreur ?? "Le serveur a répondu \(status)."
            return .failure(Probleme(errorDescription: msg))
        }
        return .failure(Probleme(errorDescription: "Pas de connexion au serveur de messagerie."))
    }
}

/// Petite fenêtre de discussion.
@MainActor
final class FenetreMessagerie: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    private let messagerie: Messagerie
    private let compagnon: () -> String
    private var fenetre: NSWindow?
    private let texte = NSTextView()
    private let saisie = NSTextField()
    private let bouton = NSButton(title: "Envoyer", target: nil, action: nil)
    private let statut = NSTextField(labelWithString: "")

    init(messagerie: Messagerie, compagnon: @escaping () -> String) {
        self.messagerie = messagerie
        self.compagnon = compagnon
    }

    func montrer() {
        if fenetre == nil { construire() }
        messagerie.fenetreOuverte = true
        rafraichir()
        NSApp.activate(ignoringOtherApps: true)
        fenetre?.makeKeyAndOrderFront(nil)
        fenetre?.makeFirstResponder(saisie)
        messagerie.relever()
    }

    private func construire() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 440),
                         styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        w.title = "Messagerie 🐾"
        w.minSize = NSSize(width: 280, height: 260)
        w.level = .floating
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        texte.isEditable = false
        texte.isSelectable = true
        texte.textContainerInset = NSSize(width: 8, height: 8)
        texte.autoresizingMask = [.width]
        texte.isVerticallyResizable = true
        texte.textContainer?.widthTracksTextView = true
        scroll.documentView = texte

        saisie.placeholderString = "Écris un message…"
        saisie.delegate = self
        saisie.target = self
        saisie.action = #selector(envoyer)
        bouton.target = self
        bouton.action = #selector(envoyer)
        bouton.bezelStyle = .rounded
        bouton.keyEquivalent = "\r"
        statut.font = .systemFont(ofSize: 11)
        statut.textColor = .secondaryLabelColor
        statut.lineBreakMode = .byTruncatingTail
        statut.stringValue = " "
        statut.setContentCompressionResistancePriority(.required, for: .vertical)

        let bas = NSStackView(views: [saisie, bouton])
        bas.orientation = .horizontal
        bas.spacing = 8
        let pile = NSStackView(views: [scroll, statut, bas])
        pile.orientation = .vertical
        pile.alignment = .leading
        pile.spacing = 6
        pile.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 10, right: 0)
        pile.translatesAutoresizingMaskIntoConstraints = false
        w.contentView?.addSubview(pile)
        let cv = w.contentView!
        NSLayoutConstraint.activate([
            pile.topAnchor.constraint(equalTo: cv.topAnchor),
            pile.bottomAnchor.constraint(equalTo: cv.bottomAnchor),
            pile.leadingAnchor.constraint(equalTo: cv.leadingAnchor),
            pile.trailingAnchor.constraint(equalTo: cv.trailingAnchor),
            scroll.widthAnchor.constraint(equalTo: pile.widthAnchor),
            bas.leadingAnchor.constraint(equalTo: pile.leadingAnchor, constant: 10),
            bas.trailingAnchor.constraint(equalTo: pile.trailingAnchor, constant: -10),
            statut.leadingAnchor.constraint(equalTo: pile.leadingAnchor, constant: 12),
            statut.trailingAnchor.constraint(equalTo: pile.trailingAnchor, constant: -12),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 150),
        ])
        saisie.setContentHuggingPriority(.defaultLow, for: .horizontal)
        fenetre = w
    }

    /// Réaffiche la conversation (appelé à chaque nouvelle relève).
    func rafraichir() {
        guard let fenetre, fenetre.isVisible || messagerie.fenetreOuverte else { return }
        let heure = DateFormatter()
        heure.dateFormat = "HH:mm"
        let sortie = NSMutableAttributedString()
        let gris: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]
        if messagerie.messages.isEmpty {
            sortie.append(NSAttributedString(string: "Aucun message ces 7 derniers jours. Dis bonjour !\nLes messages sont effacés au bout de 7 jours.", attributes: gris))
        }
        for m in messagerie.messages {
            let moi = m.pseudo == messagerie.pseudo
            let emoji = m.compagnon == "maurice" ? "🐱" : "🐈"
            sortie.append(NSAttributedString(string: "\(emoji) \(m.pseudo)  ", attributes: [
                .font: NSFont.boldSystemFont(ofSize: 13),
                .foregroundColor: moi ? NSColor.systemOrange : NSColor.labelColor]))
            sortie.append(NSAttributedString(string: heure.string(from: Date(timeIntervalSince1970: m.ts / 1000)) + AppDelegate.quand(m.ts) + "\n", attributes: gris))
            sortie.append(NSAttributedString(string: m.texte + "\n\n", attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor]))
        }
        texte.textStorage?.setAttributedString(sortie)
        texte.scrollToEndOfDocument(nil)
        statut.stringValue = messagerie.etat.isEmpty ? "Connecté en tant que « \(messagerie.pseudo) »" : "⚠︎ " + messagerie.etat
    }

    @objc private func envoyer() {
        let t = saisie.stringValue
        guard !t.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        saisie.isEnabled = false
        messagerie.publier(t, compagnon: compagnon()) { [weak self] probleme in
            guard let self else { return }
            self.saisie.isEnabled = true
            if let probleme { self.statut.stringValue = "⚠︎ " + probleme } else { self.saisie.stringValue = "" }
            self.fenetre?.makeFirstResponder(self.saisie)
        }
    }

    func windowWillClose(_ notification: Notification) { messagerie.fenetreOuverte = false }

    /// Débogage : `MOGETTE_CHAT_SNAPSHOT=/fichier.png` ouvre la fenêtre et l'enregistre en image.
    func snapshotSiDemande() {
        guard let chemin = ProcessInfo.processInfo.environment["MOGETTE_CHAT_SNAPSHOT"] else { return }
        montrer()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let v = self?.fenetre?.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: chemin))
        }
    }
}
