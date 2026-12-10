//
//  RevealPolicyTests.swift
//  IceTests
//
//  Tests for single-item vs multi-item reveal session lifetimes and hover keep-alive.
//

import Testing
@testable import Ice_2

struct RevealPolicyTests {
    @Test func singleItemTimesOutAfterInitialWindowWhenNoMenuOpens() {
        let start = ContinuousClock.now
        var state = RevealSessionState(isMultiItem: false, startedAt: start)

        let beforeTimeout = state.shouldDismiss(
            now: start + .seconds(2),
            menuOpen: false,
            mouseInMenuBar: false,
            outsideClickOrEscape: false
        )
        #expect(!beforeTimeout)

        let atTimeout = state.shouldDismiss(
            now: start + .milliseconds(2500),
            menuOpen: false,
            mouseInMenuBar: false,
            outsideClickOrEscape: false
        )
        #expect(atTimeout)
    }

    @Test func multiItemGetsLongerInitialWindowAndStaysOpenWhileHoveringMenuBar() {
        let start = ContinuousClock.now
        var state = RevealSessionState(isMultiItem: true, startedAt: start)

        // Before 8s initial timeout, stays open even outside menu bar.
        let beforeInitial = state.shouldDismiss(
            now: start + .seconds(7),
            menuOpen: false,
            mouseInMenuBar: false,
            outsideClickOrEscape: false
        )
        #expect(!beforeInitial)

        // Mouse enters menu bar at 7.5s: pauses idle timer indefinitely.
        let enteredMenuBar = state.shouldDismiss(
            now: start + .milliseconds(7500),
            menuOpen: false,
            mouseInMenuBar: true,
            outsideClickOrEscape: false
        )
        #expect(!enteredMenuBar)

        let stillHovering = state.shouldDismiss(
            now: start + .seconds(20),
            menuOpen: false,
            mouseInMenuBar: true,
            outsideClickOrEscape: false
        )
        #expect(!stillHovering)

        // Mouse leaves menu bar without opening a menu: dismisses after menuBarExitGrace (1s).
        let justLeft = state.shouldDismiss(
            now: start + .seconds(21),
            menuOpen: false,
            mouseInMenuBar: false,
            outsideClickOrEscape: false
        )
        #expect(!justLeft)

        let afterExitGrace = state.shouldDismiss(
            now: start + .seconds(22),
            menuOpen: false,
            mouseInMenuBar: false,
            outsideClickOrEscape: false
        )
        #expect(afterExitGrace)
    }

    @Test func multiItemGivesSwitchGraceBetweenPopovers() {
        let start = ContinuousClock.now
        var state = RevealSessionState(isMultiItem: true, startedAt: start)

        // First popover opens, then closes.
        let whileOpen = state.shouldDismiss(
            now: start + .seconds(1),
            menuOpen: true,
            mouseInMenuBar: true,
            outsideClickOrEscape: false
        )
        #expect(!whileOpen)

        let justClosed = state.shouldDismiss(
            now: start + .seconds(3),
            menuOpen: false,
            mouseInMenuBar: false,
            outsideClickOrEscape: false
        )
        #expect(!justClosed)

        // Still within 2.5s post-close switch grace at 5.0s -> stays visible.
        let withinGrace = state.shouldDismiss(
            now: start + .seconds(5),
            menuOpen: false,
            mouseInMenuBar: false,
            outsideClickOrEscape: false
        )
        #expect(!withinGrace)

        // At 5.5s (2.5s after close) -> dismisses.
        let afterGrace = state.shouldDismiss(
            now: start + .milliseconds(5500),
            menuOpen: false,
            mouseInMenuBar: false,
            outsideClickOrEscape: false
        )
        #expect(afterGrace)
    }

    @Test func outsideClickOrEscapeDismissesImmediatelyOnlyWhenMenuIsClosed() {
        let start = ContinuousClock.now
        var state = RevealSessionState(isMultiItem: true, startedAt: start)

        // Ignored while a menu/popover is still open.
        let whileOpen = state.shouldDismiss(
            now: start + .seconds(1),
            menuOpen: true,
            mouseInMenuBar: false,
            outsideClickOrEscape: true
        )
        #expect(!whileOpen)

        // Dismisses right away once menu is closed.
        let onceClosed = state.shouldDismiss(
            now: start + .seconds(1) + .milliseconds(100),
            menuOpen: false,
            mouseInMenuBar: false,
            outsideClickOrEscape: true
        )
        #expect(onceClosed)
    }

    @Test func maxDurationEnforcesHardCap() {
        let start = ContinuousClock.now
        var state = RevealSessionState(isMultiItem: true, startedAt: start)

        let atCap = state.shouldDismiss(
            now: start + .seconds(120),
            menuOpen: true,
            mouseInMenuBar: true,
            outsideClickOrEscape: false
        )
        #expect(atCap)
    }
}
