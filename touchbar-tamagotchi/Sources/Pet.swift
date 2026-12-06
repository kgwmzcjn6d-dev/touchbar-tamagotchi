import Foundation

/// Состояние питомца. Значения 0…100, тикают по реальному времени,
/// поэтому питомец «живёт», даже когда приложение закрыто.
final class Pet {
    enum Mood { case happy, ok, sad, hungry, tired, sleeping }

    var satiety: Double = 80    // сытость
    var happiness: Double = 80  // радость
    var energy: Double = 90     // энергия
    var affection: Double = 80  // ласка (гладить)
    var isSleeping = false
    var bestScore = 0
    var species: Species = .sprout
    var name: String = ""
    /// true, если питомец только что появился (первый запуск)
    private(set) var isNew = true
    var bornAt = Date()
    private var lastUpdate = Date()

    private static let storageKey = "TouchBarTamagotchi.state.v1"

    // Скорость изменения в час
    private static let satietyLoss = 600.0
    private static let happinessLoss = 4.0
    private static let happinessLossHungry = 10.0
    private static let energyLoss = 5.0
    private static let energyGainSleeping = 4000.0
    private static let affectionLoss = 6.0

    static func load() -> Pet {
        let pet = Pet()
        if let d = UserDefaults.standard.dictionary(forKey: storageKey) {
            pet.satiety = d["satiety"] as? Double ?? pet.satiety
            pet.happiness = d["happiness"] as? Double ?? pet.happiness
            pet.energy = d["energy"] as? Double ?? pet.energy
            pet.affection = d["affection"] as? Double ?? pet.affection
            pet.isSleeping = d["isSleeping"] as? Bool ?? false
            pet.bestScore = d["bestScore"] as? Int ?? 0
            pet.species = Species(rawValue: d["species"] as? Int ?? 0) ?? .sprout
            pet.name = d["name"] as? String ?? ""
            pet.isNew = false
            if let t = d["lastUpdate"] as? Double { pet.lastUpdate = Date(timeIntervalSince1970: t) }
            if let t = d["bornAt"] as? Double { pet.bornAt = Date(timeIntervalSince1970: t) }
        }
        pet.tick()
        return pet
    }

    func save() {
        let d: [String: Any] = [
            "satiety": satiety,
            "happiness": happiness,
            "energy": energy,
            "affection": affection,
            "isSleeping": isSleeping,
            "bestScore": bestScore,
            "species": species.rawValue,
            "name": name,
            "lastUpdate": lastUpdate.timeIntervalSince1970,
            "bornAt": bornAt.timeIntervalSince1970
        ]
        UserDefaults.standard.set(d, forKey: Pet.storageKey)
    }

    func reset() {
        satiety = 80
        happiness = 80
        energy = 90
        affection = 80
        isSleeping = false
        bestScore = 0
        bornAt = Date()
        lastUpdate = Date()
        save()
    }

    /// Применить прошедшее время.
    func tick(now: Date = Date()) {
        let hours = min(24 * 7, now.timeIntervalSince(lastUpdate) / 3600)
        lastUpdate = now
        guard hours > 0 else { return }

        satiety -= Pet.satietyLoss * hours
        happiness -= (satiety < 25 ? Pet.happinessLossHungry : Pet.happinessLoss) * hours
        affection -= Pet.affectionLoss * hours
        if isSleeping {
            energy += Pet.energyGainSleeping * hours
            if energy >= 100 { isSleeping = false }
        } else {
            energy -= Pet.energyLoss * hours
            if energy <= 2 { isSleeping = true }   // вырубился от усталости
        }
        clamp()
    }

    var mood: Mood {
        if isSleeping { return .sleeping }
        if satiety < 25 { return .hungry }
        if energy < 20 { return .tired }
        if happiness < 30 || affection < 25 { return .sad }
        if happiness >= 70 && satiety >= 50 { return .happy }
        return .ok
    }

    /// Имя, а если его нет — название вида.
    var displayName: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? species.title : n
    }

    var canPlay: Bool { !isSleeping && energy >= 15 }
    var isFull: Bool { satiety >= 92 }

    var ageDays: Int { max(0, Int(Date().timeIntervalSince(bornAt) / 86400)) }

    func feed() {
        satiety += 20
        happiness += 3
        clamp()
        save()
    }

    func stroke(_ amount: Double = 3) {
        affection += amount
        happiness += amount / 3
        clamp()
    }

    func applyGame(score: Int) {
        guard score > 0 else { return }
        happiness += min(35, 6 + Double(score) / 8)
        energy -= min(25, 6 + Double(score) / 40)
        satiety -= 4
        bestScore = max(bestScore, score)
        clamp()
        save()
    }

    private func clamp() {
        satiety = min(100, max(0, satiety))
        happiness = min(100, max(0, happiness))
        energy = min(100, max(0, energy))
        affection = min(100, max(0, affection))
    }
}
