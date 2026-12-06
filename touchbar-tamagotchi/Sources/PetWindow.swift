import AppKit

/// Карточка с питомцем в окне выбора.
final class SpeciesCard: NSView {
    let species: Species
    var isSelected = false { didSet { needsDisplay = true } }
    var onClick: (@MainActor (Species) -> Void)?

    init(species: Species) {
        self.species = species
        super.init(frame: NSRect(x: 0, y: 0, width: 100, height: 124))
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 100).isActive = true
        heightAnchor.constraint(equalToConstant: 124).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let bg = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 12, yRadius: 12)
        if isSelected {
            NSColor.controlAccentColor.withAlphaComponent(0.16).setFill()
            bg.fill()
            NSColor.controlAccentColor.setStroke()
            bg.lineWidth = 2
            bg.stroke()
        } else {
            NSColor(white: 0.5, alpha: 0.10).setFill()
            bg.fill()
        }

        let px: CGFloat = 5
        let w = CGFloat(Sprites.petWidth) * px
        let grid = Sprites.petGrid(species, face: isSelected ? .happy : .normal, step: false)
        Sprites.draw(grid, x: ((bounds.width - w) / 2).rounded(), y: 14, px: px,
                     palette: Sprites.palette(for: species))

        let title = species.title as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.labelColor
        ]
        let size = title.size(withAttributes: attrs)
        title.draw(at: CGPoint(x: (bounds.width - size.width) / 2, y: bounds.height - size.height - 10),
                   withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        onClick?(species)
    }
}

/// Окно «Мой тамагочик»: выбор вида, имя, состояние.
final class PetWindowController: NSWindowController, NSTextFieldDelegate {
    private let pet: Pet
    private var cards: [SpeciesCard] = []
    private let nameField = NSTextField()
    private let statsLabel = NSTextField(labelWithString: "")

    var onSpeciesChange: (@MainActor () -> Void)?
    var onNameChange: (@MainActor () -> Void)?
    var onShowTouchBar: (@MainActor () -> Void)?

    init(pet: Pet) {
        self.pet = pet
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 460),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Мой тамагочик"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        buildUI()
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func buildUI() {
        guard let content = window?.contentView else { return }

        let title = NSTextField(labelWithString: "Выбери питомца")
        title.font = NSFont.systemFont(ofSize: 15, weight: .semibold)

        // Карточки в два ряда по три
        let cardsRow = NSStackView()
        cardsRow.orientation = .vertical
        cardsRow.alignment = .leading
        cardsRow.spacing = 12
        var row: NSStackView?
        for (i, sp) in Species.allCases.enumerated() {
            if i % 3 == 0 {
                let r = NSStackView()
                r.orientation = .horizontal
                r.spacing = 12
                cardsRow.addArrangedSubview(r)
                row = r
            }
            let card = SpeciesCard(species: sp)
            card.onClick = { [weak self] s in self?.select(s) }
            cards.append(card)
            row?.addArrangedSubview(card)
        }

        let nameTitle = NSTextField(labelWithString: "Имя")
        nameTitle.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        nameField.placeholderString = "Как зовут твоего питомца?"
        nameField.stringValue = pet.name
        nameField.delegate = self
        nameField.font = NSFont.systemFont(ofSize: 14)
        nameField.translatesAutoresizingMaskIntoConstraints = false
        nameField.widthAnchor.constraint(equalToConstant: 300).isActive = true

        statsLabel.font = NSFont.systemFont(ofSize: 12)
        statsLabel.textColor = NSColor.secondaryLabelColor

        let showButton = NSButton(title: "Показать на Touch Bar", target: self, action: #selector(showTouchBar))
        showButton.bezelStyle = .rounded
        showButton.keyEquivalent = "\r"

        let stack = NSStackView(views: [title, cardsRow, nameTitle, nameField, statsLabel, showButton])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.setCustomSpacing(24, after: cardsRow)
        stack.setCustomSpacing(20, after: statsLabel)
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        refresh()
    }

    func show() {
        nameField.stringValue = pet.name
        refresh()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func refresh() {
        for card in cards { card.isSelected = card.species == pet.species }
        pet.tick()
        statsLabel.stringValue = "Сытость \(Int(pet.satiety))%  ·  Радость \(Int(pet.happiness))%  ·  "
            + "Энергия \(Int(pet.energy))%  ·  Ласка \(Int(pet.affection))%"
            + (pet.isSleeping ? "  ·  спит" : "")
    }

    private func select(_ species: Species) {
        guard species != pet.species else { return }
        pet.species = species
        pet.save()
        refresh()
        onSpeciesChange?()
    }

    func controlTextDidChange(_ obj: Notification) {
        pet.name = String(nameField.stringValue.prefix(20))
        pet.save()
        onNameChange?()
    }

    @objc private func showTouchBar() {
        window?.close()
        onShowTouchBar?()
    }
}
