//
//  HotKeyTests.swift
//  IceTests
//

import AppKit
import Carbon.HIToolbox
import Foundation
import Testing
@testable import Ice_2

struct HotKeyTests {
    @Test func validHotKeyRequiresModifiersUnlessFunctionKey() {
        let bareLetter = HotKey(keyCode: UInt32(kVK_ANSI_A), modifiers: 0)
        #expect(!bareLetter.isValid)

        let bareCommand = HotKey(keyCode: UInt32(kVK_Command), modifiers: UInt32(cmdKey))
        #expect(!bareCommand.isValid)

        let optionSpace = HotKey(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey))
        #expect(optionSpace.isValid)

        let f5Only = HotKey(keyCode: UInt32(kVK_F5), modifiers: 0)
        #expect(f5Only.isValid)
    }

    @Test func displayStringFormatsModifiersInStandardOrder() {
        let modifiers = UInt32(cmdKey | shiftKey | optionKey | controlKey)
        let hotKey = HotKey(keyCode: UInt32(kVK_Space), modifiers: modifiers)
        #expect(hotKey.displayString == "⌃⌥⇧⌘Space")
    }

    @Test func modifierConversionRoundTripsWithNSEventFlags() {
        let flags: NSEvent.ModifierFlags = [.command, .option, .control]
        let carbon = HotKey.carbonModifiers(from: flags)
        let hotKey = HotKey(keyCode: UInt32(kVK_ANSI_K), modifiers: carbon)
        #expect(hotKey.eventModifierFlags == flags)
        #expect(hotKey.displayString == "⌃⌥⌘K")
    }

    @Test func codableRoundTripPreservesKeyAndModifiers() throws {
        let original = HotKey(keyCode: UInt32(kVK_ANSI_I), modifiers: UInt32(cmdKey | shiftKey))
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(HotKey.self, from: data)
        #expect(decoded == original)
    }
}
