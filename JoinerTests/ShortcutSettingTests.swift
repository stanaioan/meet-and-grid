import Carbon.HIToolbox
import Foundation
import Testing
@testable import Joiner

struct ShortcutSettingTests {
    private func freshDefaults() -> UserDefaults { .temporary() }

    @Test func defaultIsControlOptionM() {
        let s = ShortcutSetting.load(from: freshDefaults())
        #expect(s == .default)
        #expect(s.displayString == "⌃⌥M")
    }

    @Test func roundTripsThroughUserDefaults() {
        let d = freshDefaults()
        let custom = ShortcutSetting(keyCode: UInt32(kVK_ANSI_U), modifiers: UInt32(cmdKey | shiftKey))
        custom.save(to: d)
        #expect(ShortcutSetting.load(from: d) == custom)
        #expect(custom.displayString == "⇧⌘U")
    }

    @Test func invalidStoredValuesFallBackToTheDefault() {
        let d = freshDefaults()
        d.set(Int(kVK_ANSI_M), forKey: "joiner.shortcut.keyCode")
        d.set(0, forKey: "joiner.shortcut.modifiers")              // bare key: would swallow typing
        #expect(ShortcutSetting.load(from: d) == .default)
        d.set(999, forKey: "joiner.shortcut.keyCode")
        d.set(Int(controlKey), forKey: "joiner.shortcut.modifiers")
        #expect(ShortcutSetting.load(from: d) == .default)
        d.set(Int(kVK_ANSI_M), forKey: "joiner.shortcut.keyCode")
        d.set(1 << 20, forKey: "joiner.shortcut.modifiers")        // unknown modifier bits
        #expect(ShortcutSetting.load(from: d) == .default)
    }
}
