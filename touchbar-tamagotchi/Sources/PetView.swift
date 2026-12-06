import AppKit

private func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
private func rnd(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a < b ? CGFloat.random(in: a...b) : a }

/// Весь тачбар — одна вьюха: сама рисует питомца, кнопки и игру
/// и сама разбирает касания пальцем.
final class PetView: NSView {
    private enum Mode { case home, game, gameOver }
    private enum ButtonID { case feed, play, sleep, pet, home }

    private struct Button {
        let id: ButtonID
        let rect: CGRect
        let icon: [[Character]]
        let value: Double?       // если есть — иконка работает как индикатор 0…100
    }

    private struct Food {
        var grid: [[Character]]
        var x: CGFloat
        var y: CGFloat
        var vy: CGFloat
        var landed: Bool
    }

    private struct Particle {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var age: Double
        var life: Double
        var isHeart: Bool
    }

    private struct Obstacle {
        var x: CGFloat
        var grid: [[Character]]
    }

    private struct Game {
        var jumpY: CGFloat = 0
        var vy: CGFloat = 0
        var jumpQueuedUntil: Double = -1
        var score: Double = 0
        var obstacles: [Obstacle] = []
        var spawnIn: CGFloat = 260
        var scroll: CGFloat = 0
        var clouds: [CGPoint] = []
        var elapsed: Double = 0
        var newRecord = false
        var speed: CGFloat { 110 + min(170, CGFloat(score) * 0.5) }
    }

    // Физика прыжка (pt, pt/s, pt/s²)
    private static let jumpVelocity: CGFloat = 135
    private static let gravity: CGFloat = 650

    private static let iconPx: CGFloat = 2
    private static let foodPx: CGFloat = 2
    private static let speechFont = NSFont.systemFont(ofSize: 10, weight: .semibold)
    private static let scoreFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
    private static let hintFont = NSFont.systemFont(ofSize: 11, weight: .medium)

    private static let dayColor = NSColor(srgbRed: 0.10, green: 0.14, blue: 0.21, alpha: 1)
    private static let nightColor = NSColor(srgbRed: 0.03, green: 0.04, blue: 0.10, alpha: 1)
    private static let grassColor = NSColor(srgbRed: 0.25, green: 0.50, blue: 0.32, alpha: 1)
    private static let skyColor = NSColor(srgbRed: 0.07, green: 0.09, blue: 0.15, alpha: 1)

    let pet: Pet
    /// Вызывается, когда меняется что-то, что видно снаружи (иконка, меню).
    var onChange: (@MainActor () -> Void)?

    private var mode: Mode = .home
    private var timer: Timer?
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var time: Double = 0
    private var lastMood: Pet.Mood?

    // Дом
    private var petX: CGFloat = 0
    private var targetX: CGFloat?
    private var facingLeft = false
    private var walkPhase: Double = 0
    private var idleUntil: Double = 1
    private var nextBlink: Double = 2
    private var blinkUntil: Double = 0
    private var hopT: Double = -1
    private var happyUntil: Double = 0
    private var pettingUntil: Double = 0
    private var eatUntil: Double = 0
    private var petAccum: CGFloat = 0
    private var food: Food?
    private var particles: [Particle] = []
    private var speech: String?
    private var speechUntil: Double = 0
    private var nextTalk: Double = 12
    private var nextZ: Double = 0
    private var flapUntil: Double = 0
    private var nextFlap: Double = 5
    private let stars: [CGPoint] = (0..<28).map { _ in
        CGPoint(x: CGFloat.random(in: 0...1), y: CGFloat.random(in: 0.08...0.7))
    }

    // Подсветка нажатой кнопки
    private var flashButton: ButtonID?
    private var flashUntil: Double = 0

    // Игра
    private var game = Game()
    private var gameOverAt: Double = 0

    init(pet: Pet) {
        self.pet = pet
        super.init(frame: NSRect(x: 0, y: 0, width: PetView.usableWidth, height: 30))
        allowedTouchTypes = [.direct]
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        let t = Timer(timeInterval: 1.0 / 30.0, target: self, selector: #selector(step),
                      userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: PetView.usableWidth, height: 30) }

    /// Сбросить сцену (после «Начать заново» или смены питомца).
    func resetScene(greeting: String = "Привет! 👋") {
        mode = .home
        food = nil
        eatUntil = 0
        particles.removeAll()
        targetX = nil
        hopT = 0
        happyUntil = time + 2
        say(greeting)
        needsDisplay = true
    }

    // MARK: - Раскладка

    private var groundY: CGFloat { bounds.height - 3 }   // земля в игре

    private func textSize(_ s: String, _ font: NSFont) -> NSSize {
        (s as NSString).size(withAttributes: [.font: font])
    }

    private static let buttonWidth: CGFloat = 34
    /// Сколько точек тачбара точно видно. Правый край система может закрывать
    /// своими кнопками, поэтому дальше этой ширины ничего не рисуем.
    private static let usableWidth: CGFloat = 680
    private var right: CGFloat { min(bounds.maxX, PetView.usableWidth) }

    /// Четыре кнопки-индикатора: еда, игра, сон, ласка.
    private func homeButtons() -> [Button] {
        let specs: [(ButtonID, [[Character]], Double)] = [
            (.feed, Sprites.iconFood, pet.satiety),
            (.play, Sprites.iconGame, pet.happiness),
            (.sleep, pet.isSleeping ? Sprites.iconSun : Sprites.iconMoon, pet.energy),
            (.pet, Sprites.iconHeart, pet.affection)
        ]
        // Кнопки слева: правый край тачбара может обрезаться системой
        var x: CGFloat = 0
        var result: [Button] = []
        for (id, icon, value) in specs {
            result.append(Button(id: id, rect: CGRect(x: x, y: 0, width: PetView.buttonWidth, height: bounds.height),
                                 icon: icon, value: value))
            x += PetView.buttonWidth + 4
        }
        return result
    }

    private func playgroundRect(_ buttons: [Button]) -> CGRect {
        let left = (buttons.last?.rect.maxX ?? 0) + 6
        return CGRect(x: left, y: 0, width: max(60, right - 4 - left), height: bounds.height)
    }

    private func homeButton() -> Button {
        Button(id: .home, rect: CGRect(x: 0, y: 0, width: PetView.buttonWidth, height: bounds.height),
               icon: Sprites.iconHome, value: nil)
    }

    private func gameRect() -> CGRect {
        let left = homeButton().rect.maxX + 6
        return CGRect(x: left, y: 0, width: max(100, right - 4 - left), height: bounds.height)
    }

    private func petGameX(_ area: CGRect) -> CGFloat { area.minX + 34 }

    /// На тачбаре важна только координата X — он всего 30 pt в высоту.
    private func hit(_ r: CGRect, _ p: CGPoint) -> Bool { p.x >= r.minX && p.x <= r.maxX }

    // MARK: - Цикл анимации

    @objc private func step() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.1, max(0, now - lastTick))
        lastTick = now
        time += dt
        pet.tick()

        switch mode {
        case .home: updateHome(dt)
        case .game: updateGame(dt)
        case .gameOver: break
        }
        updateParticles(dt)

        let mood = pet.mood
        if mood != lastMood {
            lastMood = mood
            onChange?()
        }
        needsDisplay = true
    }

    private func updateHome(_ dt: Double) {
        let pg = playgroundRect(homeButtons())
        let minX = pg.minX + 16
        let maxX = max(minX, pg.maxX - 16)
        if petX == 0 { petX = pg.midX }
        petX = clamp(petX, minX, maxX)
        if let t = targetX { targetX = clamp(t, minX, maxX) }

        if hopT >= 0 {
            hopT += dt
            if hopT > 0.35 { hopT = -1 }
        }

        if pet.isSleeping {
            food = nil
            eatUntil = 0
            targetX = nil
            if time >= nextZ {
                nextZ = time + 1.1
                particles.append(Particle(x: petX + (facingLeft ? -10 : 8), y: 9, vx: 7, vy: -5,
                                          age: 0, life: 2.2, isHeart: false))
            }
            return
        }

        if time >= nextFlap {
            flapUntil = time + 1.0
            nextFlap = time + Double.random(in: 4...9)
        }

        if time >= nextBlink {
            blinkUntil = time + 0.14
            nextBlink = time + Double.random(in: 2...5)
        }

        // Еда падает, питомец идёт к ней и ест
        if var f = food {
            let fdt = CGFloat(dt)
            if !f.landed {
                f.vy += 260 * fdt
                f.y += f.vy * fdt
                let floorY = bounds.height - 2 - CGFloat(f.grid.count) * PetView.foodPx
                if f.y >= floorY {
                    f.y = floorY
                    f.landed = true
                }
            }
            if f.landed && eatUntil == 0 {
                let standX = clamp(f.x + (petX < f.x ? -17 : 17), minX, maxX)
                if abs(petX - standX) < 1.5 {
                    eatUntil = time + 1.4
                    facingLeft = f.x < petX
                    targetX = nil
                } else {
                    targetX = standX
                }
            }
            food = f
            if eatUntil > 0 && time >= eatUntil {
                food = nil
                eatUntil = 0
                pet.feed()
                say(["Ням! 😋", "Вкусно!", "Спасибо! ❤️"].randomElement() ?? "Ням!")
                happyUntil = time + 1.5
                flapUntil = time + 1.0
                spawnHearts(2)
                idleUntil = time + 2
                onChange?()
            }
        }

        // Прогулка
        if !isBusy {
            if let t = targetX {
                let d = t - petX
                if abs(d) < 0.5 {
                    petX = t
                    targetX = nil
                    if food == nil { idleUntil = time + Double.random(in: 1.5...4.5) }
                } else {
                    let speed: CGFloat = food != nil ? 45 : (pet.energy < 20 ? 9 : 18)
                    petX += (d > 0 ? 1 : -1) * min(abs(d), speed * CGFloat(dt))
                    facingLeft = d < 0
                    walkPhase += dt
                }
            } else if food == nil && time >= idleUntil {
                targetX = rnd(minX, maxX)
            }
        }

        // Иногда питомец что-нибудь говорит
        if time >= nextTalk {
            nextTalk = time + Double.random(in: 25...45)
            switch pet.mood {
            case .hungry: say("Хочу есть!")
            case .sad: say(pet.affection < 25 ? "Погладь меня…" : "Поиграй со мной…")
            case .tired: say("Я устал…")
            case .happy: if Bool.random() { say("♪ ♫") }
            default: break
            }
        }
    }

    private var isBusy: Bool { eatUntil > 0 || time < pettingUntil || hopT >= 0 }
    private var isWalking: Bool { mode == .home && targetX != nil && !isBusy && !pet.isSleeping }

    private func updateParticles(_ dt: Double) {
        let fdt = CGFloat(dt)
        for i in particles.indices {
            particles[i].age += dt
            particles[i].x += particles[i].vx * fdt
            particles[i].y += particles[i].vy * fdt
        }
        particles.removeAll { $0.age >= $0.life }
    }

    private func spawnHearts(_ n: Int) {
        for _ in 0..<n {
            particles.append(Particle(x: petX + rnd(-16, 12), y: rnd(11, 16),
                                      vx: rnd(-6, 6), vy: rnd(-16, -10),
                                      age: 0, life: 1.1, isHeart: true))
        }
        if particles.count > 30 { particles.removeFirst(particles.count - 30) }
    }

    private func say(_ text: String) {
        speech = text
        speechUntil = time + 2.5
    }

    // MARK: - Действия

    private func activate(_ id: ButtonID) {
        flashButton = id
        flashUntil = time + 0.18
        switch id {
        case .feed: feed()
        case .play: startGame()
        case .sleep: toggleSleep()
        case .pet: if mode == .home { tapPet(); pet.stroke(4) }
        case .home: leaveGame()
        }
        needsDisplay = true
    }

    private func feed() {
        guard mode == .home else { return }
        if food != nil {
            say("Сначала доем!")
            return
        }
        if pet.isSleeping {
            pet.isSleeping = false
            say("Ой, еда? Проснулся!")
        } else if pet.isFull {
            say("Я сыт!")
            return
        }
        let pg = playgroundRect(homeButtons())
        let grid = Sprites.cookie
        food = Food(grid: grid, x: rnd(pg.minX + 20, pg.maxX - 20), y: -16, vy: 0, landed: false)
        idleUntil = 0
        onChange?()
    }

    private func toggleSleep() {
        if pet.isSleeping {
            pet.isSleeping = false
            hopT = 0
            happyUntil = time + 1.5
            say("Доброе утро!")
        } else {
            pet.isSleeping = true
            food = nil
            eatUntil = 0
            speech = nil
        }
        pet.save()
        onChange?()
    }

    private func stroke() {
        pet.stroke()
        spawnHearts(1)
        pettingUntil = time + 0.8
        flapUntil = max(flapUntil, time + 0.5)
        if !pet.isSleeping {
            happyUntil = time + 1.2
            if Int.random(in: 0..<6) == 0 { say(["Мурр… ❤️", "Ещё!", "Приятно ☺️"].randomElement() ?? "❤️") }
        }
    }

    private func tapPet() {
        if pet.isSleeping {
            say("Zzz…")
            return
        }
        hopT = 0
        flapUntil = time + 0.6
        pet.stroke(1)
        spawnHearts(1)
        happyUntil = time + 0.8
    }

    private func startGame() {
        if pet.isSleeping {
            say("Zzz… сначала разбуди")
            return
        }
        if !pet.canPlay {
            say("Я устал… дай поспать")
            return
        }
        if food != nil {           // доедаем на бегу
            food = nil
            eatUntil = 0
            pet.feed()
        }
        game = Game()
        let area = gameRect()
        game.clouds = (0..<4).map { _ in CGPoint(x: rnd(area.minX, area.maxX), y: rnd(2, 10)) }
        speech = nil
        mode = .game
    }

    private func jump() {
        if game.jumpY <= 0 && game.vy <= 0 {
            game.vy = PetView.jumpVelocity
        } else {
            game.jumpQueuedUntil = game.elapsed + 0.12   // нажал чуть раньше приземления
        }
    }

    private func gameOver() {
        let score = Int(game.score)
        game.newRecord = score > pet.bestScore
        pet.applyGame(score: score)
        mode = .gameOver
        gameOverAt = time
        onChange?()
    }

    private func restartGame() {
        if pet.canPlay {
            startGame()
        } else {
            mode = .home
            say("Я устал… пора спать")
        }
    }

    private func leaveGame() {
        if mode == .game { pet.applyGame(score: Int(game.score)) }
        mode = .home
        hopT = 0
        happyUntil = time + 1.5
        say(pet.canPlay ? "Было весело! ❤️" : "Уф, я устал…")
        onChange?()
    }

    // MARK: - Игра

    private func updateGame(_ dt: Double) {
        let area = gameRect()
        let fdt = CGFloat(dt)
        game.elapsed += dt
        let speed = game.speed

        if game.jumpY > 0 || game.vy > 0 {
            game.vy -= PetView.gravity * fdt
            game.jumpY += game.vy * fdt
            if game.jumpY <= 0 {
                game.jumpY = 0
                game.vy = 0
                if game.elapsed < game.jumpQueuedUntil {
                    game.vy = PetView.jumpVelocity
                    game.jumpQueuedUntil = -1
                }
            }
        }

        game.scroll += speed * fdt
        game.score += Double(speed * fdt) / 12

        for i in game.obstacles.indices { game.obstacles[i].x -= speed * fdt }
        game.obstacles.removeAll { $0.x + 12 < area.minX }

        game.spawnIn -= speed * fdt
        if game.spawnIn <= 0 {
            spawnObstacle(at: area.maxX + 2)
            game.spawnIn = rnd(speed * 0.55 + 60, speed * 0.55 + 190)
        }

        for i in game.clouds.indices {
            game.clouds[i].x -= speed * 0.15 * fdt
            if game.clouds[i].x < area.minX - 10 {
                game.clouds[i] = CGPoint(x: area.maxX + rnd(0, 60), y: rnd(2, 10))
            }
        }

        // Столкновения (хитбоксы чуть меньше картинок — так честнее)
        let px = petGameX(area)
        let petMin = px + 3
        let petMax = px + 9
        for o in game.obstacles {
            let w = CGFloat(o.grid.first?.count ?? 0)
            let h = CGFloat(o.grid.count)
            if petMax > o.x + 1 && petMin < o.x + w - 1 && game.jumpY < h - 1 {
                gameOver()
                return
            }
        }
    }

    private func spawnObstacle(at x: CGFloat) {
        let r = Int.random(in: 0..<10)
        if game.score > 80 && r < 3 {
            game.obstacles.append(Obstacle(x: x, grid: Sprites.cactusTall))
        } else if game.score > 40 && r < 5 {
            game.obstacles.append(Obstacle(x: x, grid: Sprites.cactusSmall))
            game.obstacles.append(Obstacle(x: x + 7, grid: Sprites.cactusSmall))
        } else if r < 8 {
            game.obstacles.append(Obstacle(x: x, grid: Sprites.cactusSmall))
        } else {
            game.obstacles.append(Obstacle(x: x, grid: Sprites.rock))
        }
    }

    // MARK: - Касания
    //
    // Всё срабатывает в момент касания: событие «палец отпущен» на тачбаре
    // приходит ненадёжно, поэтому на него ничего не завязано.

    override func touchesBegan(with event: NSEvent) {
        for touch in event.touches(matching: .began, in: self) {
            touchDown(at: touch.location(in: self))
        }
    }

    override func touchesMoved(with event: NSEvent) {
        for touch in event.touches(matching: .moved, in: self) {
            let p = touch.location(in: self)
            let prev = touch.previousLocation(in: self)
            touchMoved(to: p, dx: p.x - prev.x)
        }
    }

    override func touchesEnded(with event: NSEvent) {}
    override func touchesCancelled(with event: NSEvent) {}

    private func touchDown(at p: CGPoint) {
        switch mode {
        case .game:
            if hit(homeButton().rect, p) { activate(.home) } else { jump() }
        case .gameOver:
            if hit(homeButton().rect, p) {
                activate(.home)
            } else if time - gameOverAt > 0.5 {
                restartGame()
            }
        case .home:
            let buttons = homeButtons()
            if let b = buttons.first(where: { hit($0.rect, p) }) {
                activate(b.id)
                return
            }
            let pg = playgroundRect(buttons)
            guard hit(pg, p) else { return }
            if abs(p.x - petX) < 16 {
                tapPet()
            } else if !pet.isSleeping && food == nil && eatUntil == 0 {
                targetX = clamp(p.x, pg.minX + 16, max(pg.minX + 16, pg.maxX - 16))   // «иди сюда»
                idleUntil = 0
            }
        }
    }

    private func touchMoved(to p: CGPoint, dx: CGFloat) {
        guard mode == .home else { return }
        // Гладим: водим пальцем по питомцу
        if abs(p.x - petX) < 20 {
            petAccum += abs(dx)
            if petAccum >= 14 {
                petAccum = 0
                stroke()
            }
        }
    }

    // MARK: - Рисование

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()
        switch mode {
        case .home: drawHome()
        case .game, .gameOver: drawGame()
        }
    }

    private func drawText(_ s: String, font: NSFont, color: NSColor = .white, at p: CGPoint) {
        (s as NSString).draw(at: p, withAttributes: [.font: font, .foregroundColor: color])
    }

    private func drawButton(_ b: Button) {
        let isPressed = flashButton == b.id && time < flashUntil
        NSColor(white: isPressed ? 0.45 : 0.2, alpha: 1).setFill()
        NSBezierPath(roundedRect: b.rect, xRadius: 6, yRadius: 6).fill()

        let iconW = CGFloat(b.icon.first?.count ?? 0) * PetView.iconPx
        let iconH = CGFloat(b.icon.count) * PetView.iconPx
        let x = (b.rect.midX - iconW / 2).rounded()
        let y = (b.rect.midY - iconH / 2).rounded()
        if let v = b.value {
            // Мигает, когда питомцу этого очень не хватает
            let low = v < 25 && Int(time * 3) % 2 == 0
            Sprites.drawFilled(b.icon, x: x, y: y, px: PetView.iconPx, fraction: v / 100, alpha: low ? 0.45 : 1)
        } else {
            Sprites.draw(b.icon, x: x, y: y, px: PetView.iconPx)
        }
    }

    private func currentFace() -> Face {
        if pet.isSleeping { return .sleep }
        if eatUntil > 0 { return Int(time * 6) % 2 == 0 ? .eatOpen : .eatClosed }
        if time < happyUntil { return .happy }
        let base = Sprites.face(for: pet.mood)
        if time < blinkUntil && (base == .normal || base == .content || base == .sad) { return .blink }
        return base
    }

    private func drawHome() {
        let buttons = homeButtons()
        let pg = playgroundRect(buttons)
        for b in buttons { drawButton(b) }

        NSGraphicsContext.saveGraphicsState()
        let clip = NSBezierPath(roundedRect: pg, xRadius: 6, yRadius: 6)
        (pet.isSleeping ? PetView.nightColor : PetView.dayColor).setFill()
        clip.fill()
        clip.addClip()

        if pet.isSleeping {
            for (i, s) in stars.enumerated() {
                let a = 0.35 + 0.35 * sin(time * 1.5 + Double(i))
                NSColor(white: 1, alpha: CGFloat(a)).setFill()
                CGRect(x: (pg.minX + s.x * pg.width).rounded(), y: (s.y * pg.height).rounded(),
                       width: 1, height: 1).fill()
            }
        }

        // Травка
        PetView.grassColor.setFill()
        CGRect(x: pg.minX, y: pg.maxY - 2, width: pg.width, height: 2).fill()

        // Еда (уменьшается, пока питомец ест)
        if let f = food {
            var px = PetView.foodPx
            if eatUntil > 0 {
                let left = max(0.25, (eatUntil - time) / 1.4)
                px = max(0.5, (PetView.foodPx * CGFloat(left) * 2).rounded() / 2)
            }
            let w = CGFloat(f.grid.first?.count ?? 0) * px
            let h = CGFloat(f.grid.count) * px
            let bottom = f.y + CGFloat(f.grid.count) * PetView.foodPx
            Sprites.draw(f.grid, x: f.x - w / 2, y: bottom - h, px: px)
        }

        // Питомец (24 × 26 pt)
        let walking = isWalking
        let grid = Sprites.petGrid(pet.species, face: currentFace(),
                                   step: walking && Int(walkPhase * 6) % 2 == 1)
        var y = bounds.height - 2 - CGFloat(Sprites.petHeight) * 2
        if hopT >= 0 {
            y -= CGFloat(sin(hopT / 0.35 * Double.pi)) * 2
        } else if !walking && !pet.isSleeping && Int(time * 2) % 2 == 1 {
            y -= 1
        }
        let pal = Sprites.palette(for: pet.species)
        Sprites.draw(grid, x: petX - 12, y: y, px: 2, flip: facingLeft, palette: pal)
        if Sprites.hasWings(pet.species) {
            let flapping = time < flapUntil && !pet.isSleeping
            let frame = flapping ? (Int(time * 10) % 2 == 0 ? 1 : 2) : 0
            Sprites.draw(Sprites.wings(frame: frame), x: petX - 16, y: y, px: 2, palette: pal)
        }

        // Сердечки и Zzz
        for p in particles {
            let a = CGFloat(max(0, 1 - p.age / p.life))
            if p.isHeart {
                Sprites.draw(Sprites.heart, x: p.x, y: p.y, px: 1.5, alpha: a)
            } else {
                let font = NSFont.systemFont(ofSize: 8 + CGFloat(p.age) * 2, weight: .bold)
                drawText("z", font: font, color: NSColor(white: 1, alpha: a * 0.85), at: CGPoint(x: p.x, y: p.y))
            }
        }

        // Реплика
        if let text = speech, time < speechUntil {
            let ts = textSize(text, PetView.speechFont)
            let w = ts.width + 12
            var x = petX + 16
            if x + w > pg.maxX - 2 { x = petX - 16 - w }
            x = max(pg.minX + 2, x)
            let r = CGRect(x: x, y: 3, width: w, height: 17)
            NSColor(white: 0.95, alpha: 1).setFill()
            NSBezierPath(roundedRect: r, xRadius: 7, yRadius: 7).fill()
            drawText(text, font: PetView.speechFont, color: .black,
                     at: CGPoint(x: r.minX + 6, y: r.midY - ts.height / 2))
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawGame() {
        let area = gameRect()
        NSGraphicsContext.saveGraphicsState()
        let clip = NSBezierPath(roundedRect: area, xRadius: 6, yRadius: 6)
        PetView.skyColor.setFill()
        clip.fill()
        clip.addClip()

        for c in game.clouds { Sprites.draw(Sprites.cloud, x: c.x, y: c.y, px: 1) }

        // Земля с камушками
        NSColor(white: 0.5, alpha: 1).setFill()
        CGRect(x: area.minX, y: groundY, width: area.width, height: 1).fill()
        NSColor(white: 0.32, alpha: 1).setFill()
        let spacing: CGFloat = 17
        var gx = area.minX - game.scroll.truncatingRemainder(dividingBy: spacing)
        var i = Int(game.scroll / spacing)
        while gx < area.maxX {
            CGRect(x: gx.rounded(), y: groundY + 1 + CGFloat(i % 2), width: CGFloat(1 + i % 3), height: 1).fill()
            gx += spacing
            i += 1
        }

        for o in game.obstacles {
            Sprites.draw(o.grid, x: o.x, y: groundY - CGFloat(o.grid.count), px: 1)
        }

        // Питомец (12 × 13 pt)
        let face: Face = mode == .gameOver ? .dizzy : (game.jumpY > 0 ? .happy : .normal)
        let running = mode == .game && game.jumpY == 0 && Int(game.elapsed * 10) % 2 == 1
        let grid = Sprites.petGrid(pet.species, face: face, step: running)
        let pal = Sprites.palette(for: pet.species)
        let petY = groundY - CGFloat(Sprites.petHeight) - game.jumpY
        Sprites.draw(grid, x: petGameX(area), y: petY, px: 1, palette: pal)
        if Sprites.hasWings(pet.species) {
            // В прыжке птички машут крылышками
            let frame = game.jumpY > 0 ? (Int(game.elapsed * 12) % 2 == 0 ? 1 : 2) : 0
            Sprites.draw(Sprites.wings(frame: frame), x: petGameX(area) - 2, y: petY, px: 1, palette: pal)
        }

        // Счёт
        let best = max(pet.bestScore, mode == .gameOver ? 0 : Int(game.score))
        let scoreText = "Рекорд \(best)   Счёт \(Int(game.score))"
        drawText(scoreText, font: PetView.scoreFont, color: NSColor(white: 0.85, alpha: 1),
                 at: CGPoint(x: area.minX + 70, y: 1))

        if mode == .game && game.elapsed < 2.5 {
            let hint = "Тапай по тачбару — прыжок!"
            let hs = textSize(hint, PetView.hintFont)
            let a = CGFloat(min(1, (2.5 - game.elapsed) * 2))
            drawText(hint, font: PetView.hintFont, color: NSColor(white: 1, alpha: 0.8 * a),
                     at: CGPoint(x: area.midX - hs.width / 2, y: (bounds.height - hs.height) / 2 - 3))
        }

        if mode == .gameOver {
            let score = Int(game.score)
            let text: String
            if !pet.canPlay {
                text = "Счёт: \(score) · питомец устал, пора спать"
            } else if game.newRecord {
                text = "Новый рекорд: \(score)! Тапни — ещё раз"
            } else {
                text = "Ой! Счёт: \(score) · тапни — ещё раз"
            }
            let ts = textSize(text, PetView.hintFont)
            let r = CGRect(x: area.midX - ts.width / 2 - 10, y: 4, width: ts.width + 20, height: bounds.height - 8)
            NSColor(white: 0.16, alpha: 0.95).setFill()
            NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill()
            drawText(text, font: PetView.hintFont, at: CGPoint(x: r.minX + 10, y: r.midY - ts.height / 2))
        }
        NSGraphicsContext.restoreGraphicsState()

        drawButton(homeButton())
    }
}
