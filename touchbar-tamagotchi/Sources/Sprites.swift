import AppKit

/// Выражения мордочки.
enum Face { case normal, content, blink, happy, sad, tired, sleep, eatOpen, eatClosed, dizzy }

/// Виды питомцев.
enum Species: Int, CaseIterable {
    case sprout, cat, bunny, chick, parrot, mouse

    var title: String {
        switch self {
        case .sprout: return "Росток"
        case .cat: return "Котик"
        case .bunny: return "Зайка"
        case .chick: return "Цыпа"
        case .parrot: return "Попугай"
        case .mouse: return "Мышонок"
        }
    }
}

/// Пиксель-арт. Каждый символ — пиксель, «.» — пусто.
enum Sprites {
    static let palette: [Character: NSColor] = [
        "o": rgb(0.24, 0.56, 0.37),  // контур
        "b": rgb(0.50, 0.86, 0.56),  // тело
        "l": rgb(0.85, 0.97, 0.77),  // животик
        "g": rgb(0.36, 0.82, 0.44),  // листик / уши / клюв
        "e": rgb(0.10, 0.10, 0.14),  // глаза, рот
        "p": rgb(1.00, 0.56, 0.67),  // щёчки
        "m": rgb(0.55, 0.18, 0.23),  // открытый рот
        "t": rgb(0.43, 0.78, 1.00),  // слеза
        "x": rgb(1.00, 0.36, 0.54),  // сердечко
        "c": rgb(0.36, 0.74, 0.40),  // кактус
        "r": rgb(0.55, 0.55, 0.60),  // камень
        "w": NSColor(white: 1, alpha: 0.22), // облако
        "k": rgb(0.86, 0.50, 0.25),  // мясо
        "n": rgb(0.96, 0.94, 0.89),  // косточка / белое
        "y": rgb(1.00, 0.84, 0.22),  // молния / солнце
        "a": rgb(0.95, 0.27, 0.30),  // яблоко
        "q": rgb(0.86, 0.64, 0.36),  // печенька
        "v": rgb(0.62, 0.64, 0.78),  // геймпад
        "u": rgb(0.98, 0.92, 0.62),  // луна
        "h": rgb(0.95, 0.42, 0.36),  // крыша
        "f": rgb(0.30, 0.60, 0.40)   // крылышки
    ]

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
    }

    static func grid(_ rows: [String]) -> [[Character]] { rows.map { Array($0) } }

    // MARK: - Питомцы (12 × 13, глаза и рот у всех в одних и тех же местах)

    private static let lowerBody: [String] = [
        "obbbbbbbbbbo",
        "obbbbbbbbbbo",
        "obbbbbbbbbbo",
        "obbllllllbbo",
        "obbllllllbbo",
        ".obbllllbbo.",
        "..oooooooo..",
        "..oo....oo.."
    ]

    private static func heads(_ species: Species) -> [String] {
        switch species {
        case .sprout: return [
            "......gg....",
            ".....gg.....",
            "....oooo....",
            "..oobbbboo..",
            ".obbbbbbbbo."
        ]
        case .cat: return [
            ".o........o.",
            ".oo......oo.",
            ".ogo....ogo.",
            ".oggooooggo.",
            ".obbbbbbbbo."
        ]
        case .bunny: return [
            "..oo....oo..",
            ".ogo....ogo.",
            ".ogo....ogo.",
            "..oobbbboo..",
            ".obbbbbbbbo."
        ]
        case .chick: return [
            ".....o.o....",
            "......o.....",
            "..oooooooo..",
            ".obbbbbbbbo.",
            ".obbbbbbbbo."
        ]
        case .parrot: return [
            ".....gg.....",
            "....ggg.....",
            "...oooooo...",
            "..obbbbbbo..",
            ".obbbbbbbbo."
        ]
        case .mouse: return [
            ".ooo....ooo.",
            "oggo....oggo",
            "oggooooooggo",
            ".oobbbbbboo.",
            ".obbbbbbbbo."
        ]
        }
    }

    private static let feetStep = "...oo..oo..."

    static let petWidth = 12
    static let petHeight = 13

    private static let speciesPalettes: [Species: [Character: NSColor]] = {
        var result: [Species: [Character: NSColor]] = [:]
        let overrides: [Species: [Character: NSColor]] = [
            .sprout: [:],
            .cat: ["o": rgb(0.70, 0.40, 0.16), "b": rgb(0.98, 0.68, 0.36),
                   "l": rgb(1.00, 0.89, 0.74), "g": rgb(1.00, 0.62, 0.70)],
            .bunny: ["o": rgb(0.58, 0.52, 0.74), "b": rgb(0.90, 0.88, 0.98),
                     "l": rgb(1.00, 1.00, 1.00), "g": rgb(1.00, 0.66, 0.77)],
            .chick: ["o": rgb(0.80, 0.58, 0.10), "b": rgb(1.00, 0.86, 0.30),
                     "l": rgb(1.00, 0.95, 0.72), "g": rgb(1.00, 0.58, 0.20),
                     "f": rgb(0.96, 0.70, 0.18)],
            .parrot: ["o": rgb(0.16, 0.42, 0.76), "b": rgb(0.44, 0.73, 1.00),
                      "l": rgb(0.84, 0.94, 1.00), "g": rgb(1.00, 0.84, 0.30),
                      "j": rgb(1.00, 0.58, 0.20), "f": rgb(0.24, 0.55, 0.95)],
            .mouse: ["o": rgb(0.62, 0.62, 0.70), "b": rgb(0.96, 0.96, 0.98),
                     "l": rgb(1.00, 0.90, 0.92), "g": rgb(1.00, 0.66, 0.76)]
        ]
        for s in Species.allCases {
            var p = palette
            for (k, v) in overrides[s] ?? [:] { p[k] = v }
            result[s] = p
        }
        return result
    }()

    static func palette(for species: Species) -> [Character: NSColor] {
        speciesPalettes[species] ?? palette
    }

    static func petGrid(_ species: Species, face: Face, step: Bool) -> [[Character]] {
        var g = grid(heads(species) + lowerBody)
        if step { g[12] = Array(feetStep) }
        if species == .chick { g[12] = g[12].map { $0 == "o" ? "g" : $0 } }   // оранжевые лапки
        func put(_ x: Int, _ y: Int, _ c: Character) { g[y][x] = c }

        func openEyes() { put(3, 6, "e"); put(3, 7, "e"); put(8, 6, "e"); put(8, 7, "e") }
        func lineEyes() { put(2, 7, "e"); put(3, 7, "e"); put(8, 7, "e"); put(9, 7, "e") }
        func happyEyes() {
            put(2, 7, "e"); put(3, 6, "e"); put(4, 7, "e")
            put(7, 7, "e"); put(8, 6, "e"); put(9, 7, "e")
        }
        func dizzyEyes() {
            put(2, 5, "e"); put(4, 5, "e"); put(3, 6, "e"); put(2, 7, "e"); put(4, 7, "e")
            put(7, 5, "e"); put(9, 5, "e"); put(8, 6, "e"); put(7, 7, "e"); put(9, 7, "e")
        }
        // У птиц вместо рта клюв
        let beak: Character? = species == .chick ? "g" : (species == .parrot ? "j" : nil)
        // Мышонок: носик и ротик-точка. Зайка: носик и ротик из двух точек. Котик: носик и улыбка.
        func snout() -> Bool {
            switch species {
            case .mouse: put(5, 8, "g"); put(6, 8, "g"); put(5, 9, "e"); put(6, 9, "e"); return true
            case .bunny: put(5, 8, "g"); put(6, 8, "g"); put(4, 9, "e"); put(7, 9, "e"); return true
            case .cat:
                put(5, 8, "g"); put(6, 8, "g")                                   // носик
                put(4, 9, "e"); put(5, 10, "e"); put(6, 10, "e"); put(7, 9, "e")  // улыбка под ним
                return true
            default: return false
            }
        }
        func smile() {
            if snout() { return }
            if let k = beak { put(5, 8, k); put(6, 8, k); put(5, 9, k); put(6, 9, k); return }
            put(4, 8, "e"); put(5, 9, "e"); put(6, 9, "e"); put(7, 8, "e")
        }
        func neutral() {
            if snout() { return }
            if let k = beak { put(5, 8, k); put(6, 8, k); return }
            put(5, 9, "e"); put(6, 9, "e")
        }
        func frown() { put(4, 9, "e"); put(5, 8, "e"); put(6, 8, "e"); put(7, 9, "e") }
        func openMouth() { put(5, 8, "m"); put(6, 8, "m"); put(5, 9, "m"); put(6, 9, "m") }
        func chew() { put(4, 9, "e"); put(5, 9, "e"); put(6, 9, "e"); put(7, 9, "e") }
        func cheeks() { put(2, 8, "p"); put(9, 8, "p") }
        func whiskers() {
            if species == .cat || species == .mouse { put(0, 8, "e"); put(11, 8, "e") }
        }

        switch face {
        case .normal: openEyes(); smile(); cheeks()
        case .content: openEyes(); neutral()
        case .blink: lineEyes(); smile(); cheeks()
        case .happy: happyEyes(); smile(); cheeks()
        case .sad: openEyes(); frown(); put(2, 8, "t")
        case .tired: lineEyes(); neutral()
        case .sleep: lineEyes(); neutral(); cheeks()
        case .eatOpen: happyEyes(); openMouth(); cheeks()
        case .eatClosed: happyEyes(); chew(); cheeks()
        case .dizzy: dizzyEyes(); openMouth()
        }
        whiskers()
        return g
    }

    // MARK: - Крылышки (только у птиц)

    static func hasWings(_ species: Species) -> Bool { species == .chick || species == .parrot }

    /// Наложение крылышек шириной 16 (на 2 пикселя шире питомца с каждой стороны).
    /// Рисовать по x = (x питомца − 2 × px). frame: 0 — сложены, 1 — в стороны, 2 — вверх.
    static func wings(frame: Int) -> [[Character]] {
        var g = Array(repeating: Array(repeating: Character("."), count: 16), count: petHeight)
        func both(_ x: Int, _ y: Int) { g[y][x] = "f"; g[y][15 - x] = "f" }
        switch frame {
        case 1:
            both(0, 7); both(1, 7); both(2, 7)
            both(1, 8); both(2, 8)
        case 2:
            both(0, 4); both(0, 5); both(1, 5); both(1, 6); both(2, 6); both(2, 7)
        default:
            both(3, 8); both(3, 9)
        }
        return g
    }

    static func face(for mood: Pet.Mood) -> Face {
        switch mood {
        case .happy: return .normal
        case .ok: return .content
        case .sad, .hungry: return .sad
        case .tired: return .tired
        case .sleeping: return .sleep
        }
    }

    // MARK: - Иконки и предметы

    static let heart = grid([
        "xx.xx",
        "xxxxx",
        ".xxx.",
        "..x.."
    ])

    static let iconFood = grid([
        "...kkk.",
        "..kkkkk",
        "..kkkkk",
        "...kkk.",
        "..n....",
        ".n.....",
        "nn....."
    ])

    static let iconHeart = grid([
        ".xx.xx.",
        "xxxxxxx",
        "xxxxxxx",
        ".xxxxx.",
        "..xxx..",
        "...x..."
    ])

    static let iconEnergy = grid([
        "..yyy",
        ".yyy.",
        ".yy..",
        "yyyyy",
        "..yy.",
        ".yy..",
        ".y..."
    ])

    static let iconGame = grid([
        ".vvvvvvv.",
        "vvevvvvxv",
        "veeevvxvx",
        "vvevvvvxv",
        ".vv...vv."
    ])

    static let iconMoon = grid([
        "..uuu.",
        ".uu...",
        "uu....",
        "uu....",
        "uu....",
        ".uu...",
        "..uuu."
    ])

    static let iconSun = grid([
        "...y...",
        ".y.y.y.",
        "..yyy..",
        "yyyyyyy",
        "..yyy..",
        ".y.y.y.",
        "...y..."
    ])

    static let iconHome = grid([
        "...h...",
        "..hhh..",
        ".hhhhh.",
        "hhhhhhh",
        ".nnnnn.",
        ".nnkkn.",
        ".nnkkn."
    ])

    static let apple = grid([
        "...c...",
        "..c....",
        ".aaaaa.",
        "aanaaaa",
        "aaaaaaa",
        "aaaaaaa",
        ".aa.aa."
    ])

    static let cookie = grid([
        "..qqq..",
        ".qqeqq.",
        "qqqqqeq",
        "qeqqqqq",
        "qqqqeqq",
        ".qqqqq.",
        "..qqq.."
    ])

    static let foods: [[[Character]]] = [iconFood, apple, cookie]

    static let cactusSmall = grid([
        "..c..",
        "..c.c",
        "c.c.c",
        "c.ccc",
        "ccc..",
        "..c..",
        "..c..",
        "..c.."
    ])

    static let cactusTall = grid([
        "..cc..",
        "..cc..",
        "c.cc..",
        "c.cc.c",
        "c.cc.c",
        "cccc.c",
        "..cccc",
        "..cc..",
        "..cc..",
        "..cc.."
    ])

    static let rock = grid([
        "..rr..",
        ".rrrr.",
        "rrrrrr"
    ])

    static let cloud = grid([
        "..www...",
        ".wwwwww.",
        "wwwwwwww"
    ])

    /// Нарисовать спрайт в текущем (перевёрнутом, y вниз) контексте.
    static func draw(_ grid: [[Character]], x: CGFloat, y: CGFloat, px: CGFloat,
                     flip: Bool = false, alpha: CGFloat = 1,
                     palette pal: [Character: NSColor] = Sprites.palette) {
        let w = grid.first?.count ?? 0
        let ox = (x * 2).rounded() / 2
        let oy = (y * 2).rounded() / 2
        for (row, line) in grid.enumerated() {
            for (col, ch) in line.enumerated() {
                guard ch != ".", let color = pal[ch] else { continue }
                let cx = flip ? (w - 1 - col) : col
                let rect = NSRect(x: ox + CGFloat(cx) * px, y: oy + CGFloat(row) * px, width: px, height: px)
                (alpha < 1 ? color.withAlphaComponent(color.alphaComponent * alpha) : color).setFill()
                rect.fill()
            }
        }
    }

    /// Иконка-индикатор: снизу закрашена цветом на `fraction` (0…1), сверху серая.
    static func drawFilled(_ grid: [[Character]], x: CGFloat, y: CGFloat, px: CGFloat,
                           fraction: Double, alpha: CGFloat = 1) {
        let h = grid.count
        let filledRows = Int((clampFraction(fraction) * Double(h)).rounded())
        let firstColoredRow = h - filledRows
        let empty = NSColor(white: 0.32, alpha: alpha)
        let ox = (x * 2).rounded() / 2
        let oy = (y * 2).rounded() / 2
        for (row, line) in grid.enumerated() {
            for (col, ch) in line.enumerated() {
                guard ch != ".", let color = palette[ch] else { continue }
                let fill = row >= firstColoredRow
                    ? (alpha < 1 ? color.withAlphaComponent(alpha) : color)
                    : empty
                fill.setFill()
                NSRect(x: ox + CGFloat(col) * px, y: oy + CGFloat(row) * px, width: px, height: px).fill()
            }
        }
    }

    private static func clampFraction(_ v: Double) -> Double { min(1, max(0, v)) }

    /// Иконка питомца для кнопки на тачбаре и строки меню.
    static func icon(_ species: Species, face: Face, px: CGFloat = 1.5) -> NSImage {
        let g = petGrid(species, face: face, step: false)
        let pal = palette(for: species)
        let size = NSSize(width: CGFloat(petWidth) * px, height: CGFloat(petHeight) * px)
        return NSImage(size: size, flipped: true) { _ in
            Sprites.draw(g, x: 0, y: 0, px: px, palette: pal)
            return true
        }
    }
}
