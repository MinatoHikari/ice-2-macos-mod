//
//  RevealPolicy.swift
//  Ice
//
//  State machine governing how long a temporarily revealed item (or multi-item app)
//  remains visible in the menu bar before hiding again.
//

import Foundation

/// Tracks the lifecycle of a temporary reveal session for either a single menu bar item
/// or a multi-item app (such as Stats).
struct RevealSessionState: Equatable, Sendable {
    static let singleItemInitialTimeout: Duration = .milliseconds(2500)
    static let multiItemInitialTimeout: Duration = .seconds(8)
    static let singleItemPostCloseGrace: Duration = .milliseconds(300)
    static let multiItemPostCloseGrace: Duration = .milliseconds(2500)
    static let menuBarExitGrace: Duration = .seconds(1)
    static let maxDuration: Duration = .seconds(120)

    let isMultiItem: Bool
    let startedAt: ContinuousClock.Instant
    private(set) var hasOpenedMenu = false
    private(set) var wasInMenuBar = false
    private(set) var idleSince: ContinuousClock.Instant?

    init(isMultiItem: Bool, startedAt: ContinuousClock.Instant) {
        self.isMultiItem = isMultiItem
        self.startedAt = startedAt
        self.idleSince = startedAt
    }

    /// Evaluates whether the reveal session should end now and re-hide the item.
    mutating func shouldDismiss(
        now: ContinuousClock.Instant,
        menuOpen: Bool,
        mouseInMenuBar: Bool,
        outsideClickOrEscape: Bool
    ) -> Bool {
        if now - startedAt >= Self.maxDuration {
            return true
        }
        if outsideClickOrEscape && !menuOpen {
            return true
        }
        if menuOpen {
            hasOpenedMenu = true
            idleSince = nil
            return false
        }
        if mouseInMenuBar {
            wasInMenuBar = true
            idleSince = nil
            return false
        }
        let idleStart = idleSince ?? now
        idleSince = idleStart
        let requiredGrace: Duration
        if hasOpenedMenu {
            requiredGrace = isMultiItem ? Self.multiItemPostCloseGrace : Self.singleItemPostCloseGrace
        } else if wasInMenuBar {
            requiredGrace = Self.menuBarExitGrace
        } else {
            requiredGrace = isMultiItem ? Self.multiItemInitialTimeout : Self.singleItemInitialTimeout
        }
        return now - idleStart >= requiredGrace
    }
}
