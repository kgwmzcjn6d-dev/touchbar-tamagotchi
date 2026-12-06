import AppKit

@main
struct TamagotchiApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)   // без иконки в Dock, только тачбар и строка меню
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
