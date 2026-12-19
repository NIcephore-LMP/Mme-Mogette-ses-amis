import AppKit

/// Découpe une planche de sprites (grille régulière, fond uni) en images pour l'app.
/// Usage : `MmeMogette --import-sheet planche.png [dossier] [--grid 4x4] [--map walk:0-3,run:4-7,...]`
enum SheetImporter {
    /// Correspondance par défaut avec le prompt fourni (4×4, lecture ligne par ligne).
    static let defaultMap = "walk:0-3,run:4-7,sit:8,blink:9,stretch:10,sleep:11,rear:12,back:13,lick:14,crouch:15"
    /// Résolution de sortie : pixels par unité d'art.
    static let unit = 6

    struct Cell { var pixels: [UInt8]; var w: Int; var h: Int; var box: (x0: Int, y0: Int, x1: Int, y1: Int) }

    static func run(sheet: URL, out: URL, cols: Int, rows: Int, map: String, matchHeightOf: String? = nil) throws {
        guard let img = PixelArt.load(sheet) else { throw NSError(domain: "import", code: 1, userInfo: [NSLocalizedDescriptionKey: "Image illisible : \(sheet.path)"]) }
        let W = img.width, H = img.height
        var rgba = [UInt8](repeating: 0, count: W * H * 4)
        let ctx = CGContext(data: &rgba, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H)) // rangée 0 = haut de l'image

        // Couleur de fond : moyenne des coins.
        func px(_ x: Int, _ y: Int) -> (Int, Int, Int, Int) { let i = (y * W + x) * 4; return (Int(rgba[i]), Int(rgba[i+1]), Int(rgba[i+2]), Int(rgba[i+3])) }
        // Couleur de fond : la teinte la plus fréquente sur les bords de chaque case.
        var hist: [Int: Int] = [:]
        func vote(_ x: Int, _ y: Int) { let c = px(x, y); hist[(c.0 >> 3) << 10 | (c.1 >> 3) << 5 | (c.2 >> 3), default: 0] += 1 }
        for x in stride(from: 0, to: W, by: 2) { vote(x, 1); vote(x, H - 2) }
        for y in stride(from: 0, to: H, by: 2) { vote(1, y); vote(W - 2, y) }
        let mode = hist.max { $0.value < $1.value }!.key
        let bg = (((mode >> 10) & 31) << 3 + 4, ((mode >> 5) & 31) << 3 + 4, (mode & 31) << 3 + 4)

        // Détourage de toute la planche, puis découpe par « taches » : chaque pose est
        // un groupe de pixels connectés, rangé dans la case où tombe son centre.
        // (Une pose qui déborde sur la case voisine reste entière et ne pollue pas l'autre.)
        removeBackground(&rgba, w: W, h: H, bg: bg)
        var label = [Int32](repeating: -1, count: W * H)
        var comps: [(area: Int, x0: Int, y0: Int, x1: Int, y1: Int, sx: Double, sy: Double)] = []
        for start in 0..<(W * H) where label[start] < 0 && rgba[start * 4 + 3] > 24 {
            let id = Int32(comps.count)
            var c = (area: 0, x0: W, y0: H, x1: 0, y1: 0, sx: 0.0, sy: 0.0)
            var stack = [start]; label[start] = id
            while let j = stack.popLast() {
                let x = j % W, y = j / W
                c.area += 1; c.x0 = min(c.x0, x); c.x1 = max(c.x1, x + 1); c.y0 = min(c.y0, y); c.y1 = max(c.y1, y + 1)
                c.sx += Double(x); c.sy += Double(y)
                for dy in -1...1 { for dx in -1...1 where dx != 0 || dy != 0 {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, ny >= 0, nx < W, ny < H else { continue }
                    let n = ny * W + nx
                    if label[n] < 0 && rgba[n * 4 + 3] > 24 { label[n] = id; stack.append(n) }
                }}
            }
            comps.append(c)
        }
        let maxArea = comps.map(\.area).max() ?? 1
        let big = comps.indices.filter { comps[$0].area >= maxArea / 12 }
        // Les miettes (poils, moustaches) rejoignent la grande tache la plus proche, si elle est tout près.
        var owner = [Int](repeating: -1, count: comps.count)
        for i in comps.indices {
            if big.contains(i) { owner[i] = i; continue }
            let c = comps[i]
            var best = -1, bestD = Double(max(W, H)) * 0.02
            for b in big {
                let o = comps[b]
                let dx = Double(max(0, max(o.x0 - c.x1, c.x0 - o.x1))), dy = Double(max(0, max(o.y0 - c.y1, c.y0 - o.y1)))
                let d = (dx * dx + dy * dy).squareRoot()
                if d < bestD { bestD = d; best = b }
            }
            owner[i] = best
        }
        let cw = W / cols, ch = H / rows
        var cellOf: [Int: Int] = [:]   // tache → case
        for b in big {
            let c = comps[b]
            let col = min(cols - 1, Int(c.sx / Double(c.area)) / cw), row = min(rows - 1, Int(c.sy / Double(c.area)) / ch)
            let cell = row * cols + col
            // Une seule tache par case : on garde la plus grosse.
            if let prev = cellOf.first(where: { $0.value == cell })?.key, comps[prev].area >= c.area { continue }
            cellOf = cellOf.filter { $0.value != cell }
            cellOf[b] = cell
        }
        var cells: [Cell] = []
        for cell in 0..<(cols * rows) {
            var p = [UInt8](repeating: 0, count: W * H * 4)
            var any = false
            if let b = cellOf.first(where: { $0.value == cell })?.key {
                for j in 0..<(W * H) where label[j] >= 0 && owner[Int(label[j])] == b {
                    let i = j * 4; p[i] = rgba[i]; p[i+1] = rgba[i+1]; p[i+2] = rgba[i+2]; p[i+3] = rgba[i+3]; any = true
                }
            }
            cells.append(Cell(pixels: p, w: W, h: H, box: any ? bbox(p, w: W, h: H) : (0, 0, 1, 1)))
        }

        // Échelle commune : la chatte assise fait `artHeight` unités de haut.
        let assignments = parse(map)
        let sitIndex = assignments.first { $0.0 == "sit" }?.1.first ?? 0
        let sitBox = cells[sitIndex].box
        let target = Double(CatRenderer.artHeight * unit)
        var k = target / Double(max(1, sitBox.y1 - sitBox.y0))
        // Planche complémentaire (ex. une ligne de marche) : même taille que les images déjà importées.
        if let ref = matchHeightOf, let refImg = PixelArt.load(out.appendingPathComponent("\(ref)_0.png")) {
            let rb = SpriteFX.Bitmap(refImg).box
            let refH = Double(rb.3 - rb.1)
            let idx = assignments.first { $0.0 == ref }?.1 ?? []
            let hs = idx.filter { $0 < cells.count }.map { Double(cells[$0].box.y1 - cells[$0].box.y0) }.sorted()
            if !hs.isEmpty { k = refH / hs[hs.count / 2] }
        }
        let canvasW = CatRenderer.W * unit, canvasH = CatRenderer.H * unit

        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        // Supprime les anciens fichiers des animations remplacées
        for (anim, _) in assignments {
            var n = 0
            while FileManager.default.fileExists(atPath: out.appendingPathComponent("\(anim)_\(n).png").path) {
                try? FileManager.default.removeItem(at: out.appendingPathComponent("\(anim)_\(n).png")); n += 1
            }
        }
        for (anim, indices) in assignments {
            // Les oreilles servent de repère fixe pendant la marche. Réserver la place
            // nécessaire de chaque côté sur tout le cycle, y compris pour la queue.
            let margin = Double(unit)
            var walkScale = k
            var walkAnchor = 0.0
            if anim == "walk" {
                var left = 0.0, right = 0.0, height = 1.0
                for idx in indices where cells.indices.contains(idx) {
                    let cell = cells[idx]
                    let anchor = upperCentroidX(cell, percent: 18)
                    left = max(left, anchor - Double(cell.box.x0))
                    right = max(right, Double(cell.box.x1) - anchor)
                    height = max(height, Double(cell.box.y1 - cell.box.y0))
                }
                walkScale = min(k, (Double(canvasW) - 2 * margin) / max(1, left + right),
                                (Double(canvasH) - 2 * margin) / height)
                walkAnchor = (Double(canvasW) + (left - right) * walkScale) / 2
            }
            for (n, idx) in indices.enumerated() where idx < cells.count {
                let cell = cells[idx]
                let bw = Double(cell.box.x1 - cell.box.x0), bh = Double(cell.box.y1 - cell.box.y0)
                let fit = anim == "walk" ? walkScale : min(k, Double(canvasW - 2 * unit) / max(1, bw), Double(canvasH - 2 * unit) / max(1, bh))
                let img = makeImage(cell)
                let crop = img.cropping(to: CGRect(x: cell.box.x0, y: cell.box.y0, width: cell.box.x1 - cell.box.x0, height: cell.box.y1 - cell.box.y0))!
                let c2 = CGContext(data: nil, width: canvasW, height: canvasH, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                c2.interpolationQuality = .high
                let dw = bw * fit, dh = bh * fit
                // Centrage sur le corps (centre de masse de la moitié haute), pas sur la boîte :
                // les pattes qui avancent ne font plus glisser le chat d'une image à l'autre.
                let cx = upperCentroidX(cell) - Double(cell.box.x0)
                let origin = anim == "walk"
                    ? walkAnchor - (upperCentroidX(cell, percent: 18) - Double(cell.box.x0)) * fit
                    : Double(canvasW) / 2 - cx * fit
                // Ne jamais couper la pose : on la décale vers l'intérieur si elle déborde de la toile.
                let inset = Double(unit) * 0.5
                let safeOrigin = anim == "walk" ? origin : min(max(origin, inset), Double(canvasW) - inset - dw)
                c2.draw(crop, in: CGRect(x: safeOrigin, y: Double(unit) * 0.5, width: dw, height: dh))
                PixelArt.writePNG(c2.makeImage()!, to: out.appendingPathComponent("\(anim)_\(n).png"))
            }
            print("  \(anim) : \(indices.count) image(s)")
        }
        print("Sprites écrits dans \(out.path)")
    }

    static func upperCentroidX(_ c: Cell, percent: Int = 55) -> Double {
        let (x0, y0, x1, y1) = c.box
        let yEnd = y0 + (y1 - y0) * percent / 100
        var sum = 0.0, n = 0.0
        for y in y0..<max(y0 + 1, yEnd) { for x in x0..<x1 {
            let a = Double(c.pixels[(y * c.w + x) * 4 + 3]) / 255
            sum += Double(x) * a; n += a
        }}
        return n > 0 ? sum / n : Double(x0 + x1) / 2
    }

    static func parse(_ map: String) -> [(String, [Int])] {
        map.split(separator: ",").compactMap { item in
            let kv = item.split(separator: ":")
            guard kv.count == 2 else { return nil }
            var idx: [Int] = []
            for part in kv[1].split(separator: "+") {
                let ab = part.split(separator: "-").compactMap { Int($0) }
                if ab.count == 2 { idx += Array(ab[0]...ab[1]) } else if ab.count == 1 { idx.append(ab[0]) }
            }
            return (String(kv[0]), idx)
        }
    }

    /// Remplissage depuis les bords : tout pixel proche de la couleur de fond et connecté au bord devient transparent.
    static func removeBackground(_ p: inout [UInt8], w: Int, h: Int, bg: (Int, Int, Int)) {
        func dist(_ i: Int) -> Int { abs(Int(p[i]) - bg.0) + abs(Int(p[i+1]) - bg.1) + abs(Int(p[i+2]) - bg.2) }
        var seen = [Bool](repeating: false, count: w * h)
        var stack: [Int] = []
        for x in 0..<w { stack.append(x); stack.append((h - 1) * w + x) }
        for y in 0..<h { stack.append(y * w); stack.append(y * w + w - 1) }
        while let j = stack.popLast() {
            if seen[j] { continue }
            let i = j * 4
            if dist(i) > 60 { continue }
            seen[j] = true
            p[i+3] = 0; p[i] = 0; p[i+1] = 0; p[i+2] = 0
            let x = j % w, y = j / w
            if x > 0 { stack.append(j - 1) }; if x < w - 1 { stack.append(j + 1) }
            if y > 0 { stack.append(j - w) }; if y < h - 1 { stack.append(j + w) }
        }
        // Trous de fond enfermés (entre les pattes) : pixels quasi identiques au fond.
        for j in 0..<(w * h) where !seen[j] && dist(j * 4) < 24 {
            seen[j] = true; let i = j * 4; p[i] = 0; p[i+1] = 0; p[i+2] = 0; p[i+3] = 0
        }
        // Adoucit le liseré : pixels opaques voisins du fond et encore clairs → semi-transparents.
        var q = p
        for y in 1..<(h - 1) { for x in 1..<(w - 1) {
            let j = y * w + x, i = j * 4
            guard !seen[j] else { continue }
            let nearBg = seen[j - 1] || seen[j + 1] || seen[j - w] || seen[j + w]
            if nearBg {
                let d = dist(i)
                if d < 160 {
                    let a = max(0, min(255, (d - 40) * 255 / 120))
                    q[i+3] = UInt8(a)
                    for k in 0..<3 { q[i+k] = UInt8(Int(p[i+k]) * a / 255) }
                }
            }
        }}
        p = q
    }

    static func bbox(_ p: [UInt8], w: Int, h: Int) -> (Int, Int, Int, Int) {
        var x0 = w, y0 = h, x1 = 0, y1 = 0
        // Ignore les petites poussières : une rangée/colonne compte si elle a au moins 3 pixels opaques.
        for y in 0..<h { for x in 0..<w where p[(y * w + x) * 4 + 3] > 128 {
            x0 = min(x0, x); x1 = max(x1, x + 1); y0 = min(y0, y); y1 = max(y1, y + 1)
        }}
        if x1 <= x0 { return (0, 0, w, h) }
        return (x0, y0, x1, y1)
    }

    static func makeImage(_ c: Cell) -> CGImage {
        var p = c.pixels
        let ctx = CGContext(data: &p, width: c.w, height: c.h, bitsPerComponent: 8, bytesPerRow: c.w * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }
}
