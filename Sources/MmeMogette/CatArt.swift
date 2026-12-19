import Foundation

/// Sprites de Mme Mogette dessinés en ASCII (32 px de large, chat tourné vers la droite).
/// Inspirés des photos : écaille de tortue (noir / roux marbré), poil long, liste noire
/// au milieu du visage, nez rose, yeux ambre, queue touffue grise, une patte avant crème.
///
/// Légende :
///   k contour        b pelage marbré écaille (noir / roux / brun, tiré au hasard mais stable)
///   B noir           O roux            c crème (poitrail, patte)    w blanc
///   g queue grise touffue (marbrée)    p rose          e yeux ambre  . transparent
enum CatArt {

    // MARK: Tête de profil (lignes 0 à 7), commune à la marche et à la course

    static let head: [String] = [
        "......................k.......k.",
        ".....................kpk.....kpk",
        "..kk.................kBpkkkkkpOk",
        ".kggk................kBBBBBOOOOk",
        ".kggk................kBBeBBOOeOk",
        "kgggk................kBBBBBBOOOk",
        "kggk.................kBBBBBOOpOk",
        "kggk.......kkkkkkkkkkkcBBBOOOk..",
    ]

    static let body: [String] = [
        ".kgk....kkbbbbbbbbbbbbcccBBk....",
        ".kggkkkkbbbbbbbbbbbbbbbcccbk....",
        "..kgggbbbbbbbbbbbbbbbbbbccbk....",
        "...kkbbbbbbbbbbbbbbbbbbbbbbk....",
        "....kbbbbbbbbbbbbbbbbbbbbbbk....",
        "....kbbbbbbcccccccbbbbbbbbbk....",
    ]

    static let belly = "....kbbbbkkkkkkkkkkkkkkbbbbk...."
    static let bellyRun = "...kbbbbbkkkkkkkkkkkkkbbbbbk...."

    static let legsStand: [String] = [
        belly,
        "....kbbk.kbbk......kbbk.kbck....",
        "....kbbk.kbbk......kbbk.kbck....",
        "....kbbk.kbbk......kbbk.kbck....",
        "....kbbk.kbbk......kbbk.kbck....",
        "....kkkk.kkkk......kkkk.kkkk....",
    ]
    static let legsWalkA: [String] = [
        belly,
        "...kbbk..kbbk......kbbk..kbck...",
        "..kbbk....kbbk....kbbk....kbck..",
        ".kbbk......kbbk..kbbk......kbck.",
        ".kbbk......kbbk..kbbk......kbck.",
        ".kkkk......kkkk..kkkk......kkkk.",
    ]
    static let legsWalkB: [String] = [
        belly,
        "......kbbkbbk......kbbkbck......",
        "......kbbkbbk......kbbkbck......",
        "......kbbkbbk......kbbkbck......",
        "......kbbkbbk......kbbkbck......",
        "......kkkkkkk......kkkkkkk......",
    ]
    static let legsRunA: [String] = [
        bellyRun,
        "..kbbk..................kbbk....",
        ".kbbk....................kbck...",
        "kbbk......................kbck..",
        "kkk........................kkk..",
        "................................",
    ]
    static let legsRunB: [String] = [
        belly,
        ".......kbbkbbk....kbbkbck.......",
        ".......kbbkbbk....kbbkbck.......",
        ".......kkkkkkk....kkkkkkk.......",
        "................................",
        "................................",
    ]

    // MARK: Assise (comme sur la chaise)

    static let sit: [String] = [
        "......................k.......k.",
        ".....................kpk.....kpk",
        ".....................kBpkkkkkpOk",
        ".....................kBBBBBOOOOk",
        ".....................kBBeBBOOeOk",
        ".....................kBBBBBBOOOk",
        ".....................kBBBBBOOpOk",
        "......................kcBBBOOOk.",
        "...................kkkbcccBBbk..",
        ".................kkbbbbcccbbbk..",
        "................kbbbbbbbcccbbk..",
        "...............kbbbbbbbbbccbbk..",
        "..............kbbbbbbbbbbbcbbk..",
        "..............kbbbbbbbbbbbbbbk..",
        ".............kbbbbbbbbbbbbbbbk..",
        ".............kbbbbbbbbbkbckbck..",
        "..kkkk.......kbbbbbbbbbkbckbck..",
        ".kggggkkkkkkkbbbbbbbbbbkbckbck..",
        "..kgggggggggkbbbbbbbbbbkcckcck..",
        "...kkkkkkkkkkkkkkkkkkkkkkkkkkk..",
    ]

    static var sitBlink: [String] {
        var f = sit
        f[4] = ".....................kBBkBBOOkOk"
        return f
    }

    // MARK: Étirement (fesses en l'air, pattes avant allongées)

    static let stretch: [String] = [
        "................................",
        "..kk............................",
        ".kggk...........................",
        ".kggk...........................",
        "kgggk..kkkkk....................",
        "kggk.kkbbbbbkkk.................",
        ".kgkkbbbbbbbbbbbkkk.............",
        "..kkbbbbbbbbbbbbbbbkk...........",
        "...kbbbbbbbbbbbbbbbbbkk.k.....k.",
        "...kbbbbbbbbbbbbbbbbbbbkpk...kpk",
        "...kbbbbbbbbbbbbbbbbbbkBpkkkkpOk",
        "....kbbbbbbbccccbbbbbbkBBBBBOOOk",
        "....kbbk.kkkkkkkkkkkkkBBeBBOOeOk",
        "....kbbk.........kccckBBBBBOpOk.",
        "....kbbk.......kcccckkcBBBOOk...",
        "....kbbk.....kbbbbbcck.kkkkk....",
        "....kbbk...kbbbbbbbck...........",
        "....kbbk..kbbbbbbbbck...........",
        "....kbbk..kbbbbbbbbck...........",
        "....kkkk..kkkkkkkkkkk...........",
    ]

    // MARK: Sieste en boule (comme sur le lit)

    static let sleep: [String] = [
        "................................",
        "................................",
        "................................",
        "................................",
        "................................",
        "................................",
        "................................",
        "................................",
        ".....................k.....k....",
        "....................kpk...kOk...",
        "..........kkkkkkkkkkBBpkkkpOOk..",
        "........kkbbbbbbbbbkBBBBBOOOOk..",
        "......kkbbbbbbbbbbbkBkkBBOkkOk..",
        ".....kbbbbbbbbbbbbbkBBBBBOpOOk..",
        "....kbbbbbbbbbbbbbbbkcBBBOOOk...",
        "....kbbbbbbbbbbbbbbbbkcccccck...",
        "...kbbbbbbbbbbbbbbbbbbbbbbbbk...",
        "...kgggggggggggggbbbbbbbbbbbk...",
        "....kggggggggggggggggggggggk....",
        ".....kkkkkkkkkkkkkkkkkkkkkk.....",
    ]

    // MARK: Debout sur les pattes arrière (comme sur l'étui de guitare)

    static let rear: [String] = [
        "...........k.....k..............",
        "..........kpk...kpk.............",
        "..........kBpkkkpOk.............",
        "..........kBBBBBOOk.............",
        "..........kBeBBBeOk.............",
        "..........kBBBpBOOk.............",
        "...........kBcccOk..............",
        "..........kbbcwcbbk.............",
        "........kkbbbcccbbbk............",
        ".......kcck.kbcccbk.kbck........",
        ".......kkk..kbcccbk..kkk........",
        "...........kbbcccbbk............",
        "...........kbbbcccbbk...........",
        "..........kbbbbcccbbbk..........",
        "..........kbbbbbccbbbk..........",
        "..........kbbbbbbbbbbk..........",
        ".........kbbbbbbbbbbbbk.........",
        ".........kbbbbbbbbbbbbkkk.......",
        ".........kbbbkbbbbkbbbkgggk.....",
        ".........kbbbkbbbbkbbbk.kggk....",
        "........kbbbbkkkkkkbbbbk.kggk...",
        "........kkkkkk....kkkkkk..kggk..",
    ]

    static var rearWave: [String] {
        var f = rear
        f[8] = "........kkbbbcccbbbk.kbck......."
        f[9] = ".......kcck.kbcccbk..kkk........"
        f[10] = ".......kkk..kbcccbk............."
        return f
    }

    // MARK: Sur le dos, pattes tendues (comme sur les genoux)

    static let onBack: [String] = [
        "....kk....kk.......kk....kk.....",
        "....kbk..kbk.......kbk..kck.....",
        ".....kbk.kbk........kbkkck......",
        "......kbkbk..........kbkbk......",
        "......kbbbkkkkkkkkkkkkbbbk......",
        ".....kbbcccccccccccccccbbbkkkkk.",
        "....kbbcccccccccccccccccbkBOOOBk",
        "kk..kbbbccccccccccccccccbkBkOkBk",
        "kgk.kbbbbcccccccccccccbbbkBBpBBk",
        "kggkkbbbbbbbbbbbbbbbbbbbbkkBBBk.",
        ".kgggbbbbbbbbbbbbbbbbbbbbbkkpk..",
        "..kgggkkkkkkkkkkkkkkkkkkkkkkkk..",
    ]

    static var onBackWiggle: [String] {
        var f = onBack
        f[0] = ".....kk..kk.........kk..kk......"
        f[1] = ".....kbk.kbk........kbk.kck....."
        return f
    }

    static func frames(_ anim: Anim) -> [[String]] {
        let top = head + body
        switch anim {
        case .sit: return [sit, sitBlink]
        case .walk: return [top + legsStand, top + legsWalkA, top + legsStand, top + legsWalkB]
        case .run: return [top + legsRunA, top + legsRunB]
        case .stretch: return [stretch]
        case .sleep: return [sleep]
        case .rear: return [rear, rearWave]
        case .back: return [onBack, onBackWiggle]
        }
    }

    // MARK: Accessoires

    static let yarn: [String] = [
        "..kkkk..",
        ".krrwrk.",
        "krrrrwrk",
        "krwrrrrk",
        "krrrwrrk",
        "krrrrrrk",
        ".krwrrk.",
        "..kkkk..",
    ]
    static let heart: [String] = [
        ".kk.kk.",
        "kppkppk",
        "kpppppk",
        ".kpppk.",
        "..kpk..",
        "...k...",
    ]
    static let zee: [String] = [
        "wwwww",
        "...w.",
        "..w..",
        ".w...",
        "wwwww",
    ]
}
