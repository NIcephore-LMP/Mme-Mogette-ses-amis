import AppKit
import CoreText

/// Bulles de dialogue et texte en pixel art : tout est dessiné à 1 pixel = 1 « pixel d'art »,
/// sans lissage, puis agrandi au plus proche voisin, comme les chats.
enum PixelBubble {
    static let encre = NSColor(hex: 0x2C2925)
    static let fond = NSColor(hex: 0xF8F1E6)
    static let ombre = NSColor(hex: 0x000000).withAlphaComponent(0.22)
    static let pseudo = NSColor(hex: 0x855A39)
    static let discret = NSColor(hex: 0x726556)

    static var police: CTFont {
        CTFontCreateWithName("Geneva" as CFString, 10, nil)
    }

    /// Une ligne de texte : couleur et contenu.
    struct Ligne { var texte: String; var couleur: NSColor }

    /// Coupe un texte en lignes d'au plus `largeur` pixels.
    static func couper(_ texte: String, largeur: CGFloat) -> [String] {
        var lignes: [String] = []
        for paragraphe in texte.components(separatedBy: "\n") {
            var courante = ""
            for mot in paragraphe.split(separator: " ", omittingEmptySubsequences: false).map(String.init) {
                let essai = courante.isEmpty ? mot : courante + " " + mot
                if mesurer(essai) <= largeur { courante = essai; continue }
                if !courante.isEmpty { lignes.append(courante) }
                // Mot trop long : on le coupe à la lettre.
                var reste = mot
                while mesurer(reste) > largeur, reste.count > 1 {
                    var n = reste.count
                    while n > 1 && mesurer(String(reste.prefix(n))) > largeur { n -= 1 }
                    lignes.append(String(reste.prefix(n)))
                    reste = String(reste.dropFirst(n))
                }
                courante = reste
            }
            lignes.append(courante)
        }
        return lignes
    }

    /// Police bitmap fabriquée à la volée : chaque lettre est dessinée sans lissage, recadrée sur son encre,
    /// puis posée avec exactement 1 pixel d'écart. Espacement régulier, accents compris.
    private struct Glyphe { let image: CGImage?; let largeur: Int; let decalage: Int }
    private static var glyphes: [String: Glyphe] = [:]
    static let hauteurCellule = 16, ligneDeBase = 4

    private static func glyphe(_ c: Character, _ couleur: NSColor) -> Glyphe {
        let cle = "\(c)|\(couleur.hashValue)"
        if let g = glyphes[cle] { return g }
        if c == " " { let g = Glyphe(image: nil, largeur: 3, decalage: 0); glyphes[cle] = g; return g }
        let W = 24, H = hauteurCellule
        var p = [UInt8](repeating: 0, count: W * H * 4)
        let ctx = CGContext(data: &p, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setShouldAntialias(false); ctx.setAllowsAntialiasing(false)
        ctx.textPosition = CGPoint(x: 4, y: ligneDeBase)
        CTLineDraw(CTLineCreateWithAttributedString(attribue(String(c), couleur)), ctx)
        var x0 = W, x1 = -1
        for y in 0..<H { for x in 0..<W where p[(y * W + x) * 4 + 3] > 0 { x0 = min(x0, x); x1 = max(x1, x) } }
        let g: Glyphe
        if x1 < x0 { g = Glyphe(image: nil, largeur: 3, decalage: 0) }
        else {
            // Pixels pleins uniquement.
            for i in stride(from: 0, to: p.count, by: 4) where p[i + 3] > 0 && p[i + 3] < 255 {
                if p[i + 3] < 128 { p[i] = 0; p[i + 1] = 0; p[i + 2] = 0; p[i + 3] = 0 }
                else { let k = 255.0 / Double(p[i + 3]); for n in 0..<3 { p[i + n] = UInt8(min(255, Double(p[i + n]) * k)) }; p[i + 3] = 255 }
            }
            let img = ctx.makeImage()!.cropping(to: CGRect(x: x0, y: 0, width: x1 - x0 + 1, height: H))
            g = Glyphe(image: img, largeur: x1 - x0 + 1, decalage: 0)
        }
        glyphes[cle] = g
        return g
    }

    /// Pour la version Windows : chaque lettre en blanc (à teinter) et sa largeur.
    static func exporterPolice(vers dossier: URL) -> [String: Int] {
        var largeurs: [String: Int] = [:]
        var codes = Array(32...126) + Array(160...255)
        codes += [0x152, 0x153, 0x178, 0x2018, 0x2019, 0x201C, 0x201D, 0x2026, 0x2013, 0x2014, 0x20AC, 0x2192, 0x2022]
        for u in codes {
            guard let scalar = Unicode.Scalar(u) else { continue }
            let c = Character(scalar)
            let g = glyphe(c, .white)
            largeurs[String(u)] = g.largeur
            if let img = g.image { PixelArt.writePNG(img, to: dossier.appendingPathComponent("\(u).png")) }
        }
        return largeurs
    }

    static func mesurer(_ s: String) -> CGFloat {
        CGFloat(s.reduce(0) { $0 + glyphe($1, encre).largeur + 1 } - (s.isEmpty ? 0 : 1))
    }

    /// Écrit une ligne ; `y` est la ligne de base.
    static func ecrire(_ s: String, x: CGFloat, y: CGFloat, couleur: NSColor, dans ctx: CGContext) {
        var cx = Int(x)
        for c in s {
            let g = glyphe(c, couleur)
            if let img = g.image {
                ctx.draw(img, in: CGRect(x: cx, y: Int(y) - ligneDeBase, width: g.largeur, height: hauteurCellule))
            }
            cx += g.largeur + 1
        }
    }

    private static func attribue(_ s: String, _ c: NSColor) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: police, .foregroundColor: c.cgColor,
                                                  NSAttributedString.Key(kCTForegroundColorAttributeName as String): c.cgColor])
    }

    /// Dessine une bulle (bord d'un pixel, coins arrondis en escalier, petite queue vers le bas).
    /// `queue` : position horizontale de la queue entre 0 et 1.
    static func bulle(_ lignes: [Ligne], largeurMin: Int = 40, queue: CGFloat = 0.5) -> CGImage {
        let interligne = 12
        let marge = 6
        let w = max(largeurMin, Int(lignes.map { mesurer($0.texte) }.max() ?? 0) + marge * 2)
        let corpsH = lignes.count * interligne + marge * 2 - 2
        let queueH = 5
        let W = w + 2, H = corpsH + queueH + 2   // +2 : ombre portée
        let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)
        ctx.interpolationQuality = .none
        // Repère : y vers le haut. Le corps occupe le haut, la queue le bas.
        let corps = CGRect(x: 0, y: H - corpsH, width: w, height: corpsH)
        func remplir(_ r: CGRect, _ c: NSColor) { ctx.setFillColor(c.cgColor); ctx.fill(r) }
        func forme(_ r: CGRect, _ c: NSColor) {
            // Rectangle aux coins taillés (2 pixels), façon pixel art.
            remplir(r.insetBy(dx: 2, dy: 0), c)
            remplir(r.insetBy(dx: 0, dy: 2), c)
            remplir(r.insetBy(dx: 1, dy: 1), c)
        }
        let qx = max(6, min(w - 9, Int(CGFloat(w) * queue) - 3))
        func pointe(_ dx: Int, _ dy: Int, _ c: NSColor, inset: Int) {
            for i in 0..<queueH {
                let largeur = max(1, 6 - i - inset * 2 + (inset > 0 ? 1 : 0))
                remplir(CGRect(x: qx + dx + i / 2 + inset, y: H - corpsH - 1 - i + dy, width: largeur - i / 2, height: 1), c)
            }
        }
        // Ombre, contour, intérieur.
        forme(corps.offsetBy(dx: 2, dy: -2), ombre)
        pointe(2, -2, ombre, inset: 0)
        forme(corps, encre)
        pointe(0, 0, encre, inset: 0)
        forme(corps.insetBy(dx: 1, dy: 1), fond)
        remplir(CGRect(x: qx + 1, y: H - corpsH - 1, width: 4, height: 2), fond)
        for i in 0..<(queueH - 2) {
            remplir(CGRect(x: qx + 1 + i / 2 + 1, y: H - corpsH - 2 - i, width: max(1, 3 - i), height: 1), fond)
        }

        // Texte, sans lissage, aligné sur la grille.
        ctx.setShouldSmoothFonts(false)
        ctx.setShouldSubpixelPositionFonts(false)
        ctx.setShouldSubpixelQuantizeFonts(false)
        for (i, l) in lignes.enumerated() {
            let base = H - marge - 9 - i * interligne
            ecrire(l.texte, x: CGFloat(marge), y: CGFloat(base), couleur: l.couleur, dans: ctx)
        }
        return ctx.makeImage()!
    }

    /// Supprime les demi-teintes laissées par la police : chaque pixel est plein ou vide.
    private static func seuil(_ img: CGImage) -> CGImage {
        let w = img.width, h = img.height
        var p = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &p, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        let f = fond.usingColorSpace(.sRGB)!
        let fr = UInt8(f.redComponent * 255), fg = UInt8(f.greenComponent * 255), fb = UInt8(f.blueComponent * 255)
        for i in stride(from: 0, to: p.count, by: 4) where p[i + 3] == 255 {
            // Pixel de texte à moitié couvert : soit encre pleine, soit fond.
            let lum = (Int(p[i]) + Int(p[i + 1]) + Int(p[i + 2])) / 3
            let fondLum = (Int(fr) + Int(fg) + Int(fb)) / 3
            if lum < fondLum - 10 && lum > 60 {
                if lum > (fondLum + 60) / 2 { p[i] = fr; p[i + 1] = fg; p[i + 2] = fb }
            }
        }
        return ctx.makeImage()!
    }
}

/// Petite fenêtre sans bord qui affiche une bulle au-dessus du chat.
@MainActor
class FenetreBulle: NSPanel {
    let vue = NSView()
    var onClic: (() -> Void)?
    private(set) var facteur: CGFloat = 2

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        vue.wantsLayer = true
        vue.layer?.magnificationFilter = .nearest
        contentView = ClicVue(parent: self)
        contentView?.addSubview(vue)
    }

    override var canBecomeKey: Bool { false }

    func afficher(_ image: CGImage, facteur: CGFloat) {
        self.facteur = facteur
        let size = NSSize(width: CGFloat(image.width) * facteur, height: CGFloat(image.height) * facteur)
        vue.layer?.contents = image
        vue.layer?.contentsGravity = .resize
        vue.frame = NSRect(origin: .zero, size: size)
        setContentSize(size)
    }

    /// Place la pointe de la bulle au-dessus du point donné (coordonnées écran), sans sortir de l'écran.
    func placer(au point: CGPoint) {
        let s = frame.size
        var x = point.x - s.width / 2
        if let ecran = screen ?? NSScreen.main {
            x = min(max(x, ecran.frame.minX + 4), ecran.frame.maxX - s.width - 4)
        }
        setFrameOrigin(CGPoint(x: x.rounded(), y: point.y.rounded()))
    }

    final class ClicVue: NSView {
        weak var parent: FenetreBulle?
        init(parent: FenetreBulle) { self.parent = parent; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError() }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { parent?.onClic?() }
    }
}

/// Bulle de saisie : on tape directement dans la bulle, Entrée envoie, Échap ferme.
@MainActor
final class BulleSaisie: FenetreBulle, NSTextFieldDelegate {
    private let champ = NSTextField()
    var reponseA: String?
    var onEnvoi: ((String) -> Void)?
    var onFermer: (() -> Void)?
    var onChange: (() -> Void)?

    override init() {
        super.init()
        // Le vrai champ de saisie est invisible : il gère le clavier (accents compris), la bulle affiche le texte.
        champ.alphaValue = 0.01
        champ.frame = NSRect(x: 0, y: 0, width: 2, height: 2)
        champ.delegate = self
        champ.focusRingType = .none
        contentView?.addSubview(champ)
        styleMask.remove(.nonactivatingPanel)
    }

    override var canBecomeKey: Bool { true }

    var texte: String { champ.stringValue }

    func ouvrir() {
        champ.stringValue = ""
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        makeFirstResponder(champ)
    }

    func controlTextDidChange(_ obj: Notification) {
        if champ.stringValue.count > 280 { champ.stringValue = String(champ.stringValue.prefix(280)) }
        onChange?()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.insertNewline(_:)) {
            let t = champ.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { onEnvoi?(t) } else { onFermer?() }
            return true
        }
        if sel == #selector(NSResponder.cancelOperation(_:)) { onFermer?(); return true }
        return false
    }

    override func resignKey() {
        super.resignKey()
        if champ.stringValue.isEmpty { onFermer?() }
    }
}
