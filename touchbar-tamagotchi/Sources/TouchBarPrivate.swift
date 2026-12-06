import AppKit
import Darwin

/// Приватные API macOS для кнопки в Control Strip и «системного» тачбара,
/// который остаётся на экране в любом приложении. Ими же пользуются MTMR, Pock
/// и похожие утилиты. Apple их не документирует, поэтому всё вызывается
/// динамически: если в какой-то версии macOS функции пропадут, приложение
/// не упадёт, а просто не покажет кнопку.
enum TouchBarPrivate {
    private static let dfr: UnsafeMutableRawPointer? =
        dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_NOW)

    private static func symbol(_ name: String) -> UnsafeMutableRawPointer? {
        guard let handle = dfr else { return nil }
        return dlsym(handle, name)
    }

    static var isAvailable: Bool {
        symbol("DFRElementSetControlStripPresenceForIdentifier") != nil
            && class_getClassMethod(NSTouchBarItem.self, NSSelectorFromString("addSystemTrayItem:")) != nil
    }

    /// Показать / спрятать нашу кнопку в Control Strip (правая часть тачбара).
    static func setControlStripPresence(_ id: NSTouchBarItem.Identifier, _ present: Bool) {
        typealias Fn = @convention(c) (CFString, Bool) -> Void
        guard let sym = symbol("DFRElementSetControlStripPresenceForIdentifier") else { return }
        let fn = unsafeBitCast(sym, to: Fn.self)
        fn(id.rawValue as CFString, present)
    }

    /// Крестик слева, которым закрывается наш тачбар.
    static func setShowsCloseBox(_ show: Bool) {
        typealias Fn = @convention(c) (Bool) -> Void
        guard let sym = symbol("DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        let fn = unsafeBitCast(sym, to: Fn.self)
        fn(show)
    }

    static func addSystemTrayItem(_ item: NSTouchBarItem) {
        callClassMethod(NSTouchBarItem.self, "addSystemTrayItem:", item)
    }

    static func removeSystemTrayItem(_ item: NSTouchBarItem) {
        callClassMethod(NSTouchBarItem.self, "removeSystemTrayItem:", item)
    }

    /// Развернуть наш тачбар поверх всего (работает в любом активном приложении).
    static func present(_ bar: NSTouchBar, trayItem id: NSTouchBarItem.Identifier) {
        let names = [
            "presentSystemModalTouchBar:systemTrayItemIdentifier:",   // macOS 10.14+
            "presentSystemModalFunctionBar:systemTrayItemIdentifier:" // macOS 10.13
        ]
        for name in names {
            let sel = NSSelectorFromString(name)
            guard let method = class_getClassMethod(NSTouchBar.self, sel) else { continue }
            typealias Fn = @convention(c) (AnyClass, Selector, AnyObject, AnyObject) -> Void
            let fn = unsafeBitCast(method_getImplementation(method), to: Fn.self)
            fn(NSTouchBar.self, sel, bar, id.rawValue as NSString)
            return
        }
        NSLog("TouchBarTamagotchi: system modal touch bar API not found")
    }

    /// Свернуть наш тачбар обратно в кнопку.
    static func minimize(_ bar: NSTouchBar) {
        for name in ["minimizeSystemModalTouchBar:", "minimizeSystemModalFunctionBar:"] {
            if class_getClassMethod(NSTouchBar.self, NSSelectorFromString(name)) != nil {
                callClassMethod(NSTouchBar.self, name, bar)
                return
            }
        }
    }

    private static func callClassMethod(_ cls: AnyClass, _ name: String, _ arg: AnyObject) {
        let sel = NSSelectorFromString(name)
        guard let method = class_getClassMethod(cls, sel) else {
            NSLog("TouchBarTamagotchi: +[%@ %@] not found", NSStringFromClass(cls), name)
            return
        }
        typealias Fn = @convention(c) (AnyClass, Selector, AnyObject) -> Void
        let fn = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        fn(cls, sel, arg)
    }
}
