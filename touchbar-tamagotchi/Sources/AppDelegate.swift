import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static let trayID = NSTouchBarItem.Identifier("local.touchbar-tamagotchi.tray")
    static let petID = NSTouchBarItem.Identifier("local.touchbar-tamagotchi.pet")

    private let pet = Pet.load()
    private var petView: PetView!
    private var touchBar: NSTouchBar!
    private var trayItem: NSCustomTouchBarItem!
    private var trayButton: NSButton!
    private var statusItem: NSStatusItem!
    private var petWindow: PetWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Тачбар с питомцем
        petView = PetView(pet: pet)
        petView.onChange = { [weak self] in self?.refreshIcons() }
        let petItem = NSCustomTouchBarItem(identifier: AppDelegate.petID)
        petItem.view = petView
        touchBar = NSTouchBar()
        touchBar.defaultItemIdentifiers = [AppDelegate.petID]
        touchBar.templateItems = [petItem]

        // Кнопка в Control Strip
        trayButton = NSButton(image: Sprites.icon(pet.species, face: Sprites.face(for: pet.mood)),
                              target: self, action: #selector(showPet))
        trayButton.imagePosition = .imageOnly
        trayItem = NSCustomTouchBarItem(identifier: AppDelegate.trayID)
        trayItem.view = trayButton
        installTrayItem()

        setupStatusItem()
        refreshIcons()

        Timer.scheduledTimer(timeInterval: 20, target: self, selector: #selector(periodic),
                             userInfo: nil, repeats: true)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)

        if !TouchBarPrivate.isAvailable {
            NSLog("TouchBarTamagotchi: Touch Bar private API is unavailable on this Mac")
        }
        perform(#selector(showPet), with: nil, afterDelay: 0.5)
        // Окно открывается при первом запуске и когда приложение запускают вручную
        // (а не автоматически сразу после включения Mac).
        if pet.isNew || ProcessInfo.processInfo.systemUptime > 180 {
            perform(#selector(openPetWindow), with: nil, afterDelay: 0.8)
        }
    }

    /// Повторный клик по иконке приложения (Launchpad, «Программы», Dock) открывает окно.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openPetWindow()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        pet.tick()
        pet.save()
        TouchBarPrivate.setControlStripPresence(AppDelegate.trayID, false)
        TouchBarPrivate.removeSystemTrayItem(trayItem)
    }

    private func installTrayItem() {
        TouchBarPrivate.addSystemTrayItem(trayItem)
        TouchBarPrivate.setControlStripPresence(AppDelegate.trayID, true)
    }

    @objc func showPet() {
        TouchBarPrivate.setShowsCloseBox(true)
        TouchBarPrivate.present(touchBar, trayItem: AppDelegate.trayID)
    }

    @objc private func periodic() {
        pet.tick()
        pet.save()
        refreshIcons()
        TouchBarPrivate.setControlStripPresence(AppDelegate.trayID, true)
    }

    @objc private func didWake() {
        installTrayItem()
    }

    private func refreshIcons() {
        let face = Sprites.face(for: pet.mood)
        trayButton?.image = Sprites.icon(pet.species, face: face)
        statusItem?.button?.image = Sprites.icon(pet.species, face: face, px: 1.25)
    }

    // MARK: - Строка меню

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.toolTip = "Тамагочи на Touch Bar"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        pet.tick()
        menu.removeAllItems()

        menu.addItem(info("\(pet.displayName) · возраст \(pet.ageDays) \(plural(pet.ageDays, "день", "дня", "дней"))"))
        menu.addItem(info("🍗 Сытость: \(Int(pet.satiety))%"))
        menu.addItem(info("🎮 Радость: \(Int(pet.happiness))%"))
        menu.addItem(info("❤️ Ласка: \(Int(pet.affection))%"))
        menu.addItem(info("⚡️ Энергия: \(Int(pet.energy))%\(pet.isSleeping ? " · спит" : "")"))
        menu.addItem(info("🏆 Рекорд в игре: \(pet.bestScore)"))
        menu.addItem(.separator())
        menu.addItem(action("Мой питомец…", #selector(openPetWindow), ","))
        menu.addItem(action("Показать на Touch Bar", #selector(showPet), "t"))

        let speciesItem = NSMenuItem(title: "Выбрать питомца", action: nil, keyEquivalent: "")
        let speciesMenu = NSMenu()
        for sp in Species.allCases {
            let item = action(sp.title, #selector(chooseSpecies(_:)), "")
            item.tag = sp.rawValue
            item.image = Sprites.icon(sp, face: .normal, px: 1.25)
            item.state = sp == pet.species ? .on : .off
            speciesMenu.addItem(item)
        }
        speciesItem.submenu = speciesMenu
        menu.addItem(speciesItem)
        if #available(macOS 13.0, *) {
            let login = action("Запускать при входе в систему", #selector(toggleLaunchAtLogin), "")
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
            menu.addItem(login)
        }
        menu.addItem(action("Начать заново…", #selector(resetPet), ""))
        menu.addItem(.separator())
        menu.addItem(action("Выйти", #selector(quit), "q"))
    }

    private func info(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func action(_ title: String, _ selector: Selector, _ key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        return item
    }

    private func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let n10 = n % 10, n100 = n % 100
        if n10 == 1 && n100 != 11 { return one }
        if (2...4).contains(n10) && !(12...14).contains(n100) { return few }
        return many
    }

    @objc private func toggleLaunchAtLogin() {
        guard #available(macOS 13.0, *) else { return }
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Не получилось включить автозапуск"
            alert.informativeText = "Положи приложение в папку «Программы» и попробуй ещё раз, "
                + "или добавь его вручную: Системные настройки → Основные → Объекты входа.\n\n"
                + error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func resetPet() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Начать заново?"
        alert.informativeText = "Питомец вернётся к начальным значениям, рекорд обнулится."
        alert.addButton(withTitle: "Начать заново")
        alert.addButton(withTitle: "Отмена")
        if alert.runModal() == .alertFirstButtonReturn {
            pet.reset()
            petView.resetScene()
            petWindow?.refresh()
            refreshIcons()
            showPet()
        }
    }

    @objc private func chooseSpecies(_ sender: NSMenuItem) {
        guard let sp = Species(rawValue: sender.tag), sp != pet.species else { return }
        pet.species = sp
        pet.save()
        speciesChanged()
        showPet()
    }

    private func speciesChanged() {
        petView.resetScene(greeting: "Я \(pet.displayName)! 👋")
        refreshIcons()
        petWindow?.refresh()
    }

    @objc private func openPetWindow() {
        if petWindow == nil {
            let w = PetWindowController(pet: pet)
            w.onSpeciesChange = { [weak self] in self?.speciesChanged() }
            w.onNameChange = { [weak self] in self?.statusItem?.button?.toolTip = self?.pet.displayName }
            w.onShowTouchBar = { [weak self] in
                guard let self = self else { return }
                self.petView.resetScene(greeting: "Я \(self.pet.displayName)! 👋")
                self.showPet()
            }
            petWindow = w
        }
        petWindow?.show()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
