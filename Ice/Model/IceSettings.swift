//
//  IceSettings.swift
//  Ice
//

import DragonKit
import Foundation

/// Every setting Ice 2 has, stored as one value in a `DragonSettingsStore` suite so that
/// Backup & Restore captures all of it.
struct IceSettings: Codable, Equatable, Sendable {
    /// Whether Ice opens at login. Applied to the system login item on launch and on change.
    var launchAtLogin = false

    /// The language chosen in Settings (a `DragonLanguage` raw value), or nil to follow the Mac.
    /// DragonKit keeps the live choice outside this suite; this copy is what a backup carries.
    var language: String?

    /// Whether the Ice icon is in the menu bar. With it hidden, Settings is the way back in.
    var showInMenuBar = true

    /// The ids of hidden items (see ``MenuBarItem/id``). Every other item is shown.
    var hidden: Set<String> = []

    /// One order of item ids, shared by the Ice Bar and the Settings list.
    var order: [String] = []

    /// The last name seen for each item, so an app that isn't running stays readable.
    var names: [String: String] = [:]

    /// Whether Ice stops hiding while an app in ``appsMacOSHides`` is running, so that app's
    /// icon shows (and every hidden item with it). On by default: an icon macOS drops is
    /// worse than hidden items showing for a while.
    var pausesHidingForAppsMacOSHides = true

    /// The apps whose icons macOS was seen to drop while Ice hid other items (see
    /// ``MacOSHiddenApps``): bundle identifier → the build that showed it (versions and code
    /// signature, see `MenuBarController.build(of:)`). Remembered across launches, because once
    /// Ice hides it can no longer see a newly launched one; forgotten when the build changes.
    var appsMacOSHides: [String: String] = [:]

    /// The ids of items that are completely hidden: hidden from both the menu bar and the Ice Bar,
    /// yet still searchable and openable via Quick Search.
    var alwaysHidden: Set<String> = []

    /// The global keyboard shortcut that opens the Quick Search panel, or nil when unassigned.
    var searchHotKey: HotKey? = nil

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = IceSettings()
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? defaults.launchAtLogin
        language = try container.decodeIfPresent(String.self, forKey: .language)
        showInMenuBar = try container.decodeIfPresent(Bool.self, forKey: .showInMenuBar) ?? defaults.showInMenuBar
        hidden = try container.decodeIfPresent(Set<String>.self, forKey: .hidden) ?? defaults.hidden
        order = try container.decodeIfPresent([String].self, forKey: .order) ?? defaults.order
        names = try container.decodeIfPresent([String: String].self, forKey: .names) ?? defaults.names
        pausesHidingForAppsMacOSHides = try container.decodeIfPresent(Bool.self, forKey: .pausesHidingForAppsMacOSHides)
            ?? defaults.pausesHidingForAppsMacOSHides
        appsMacOSHides = try container.decodeIfPresent([String: String].self, forKey: .appsMacOSHides) ?? defaults.appsMacOSHides
        alwaysHidden = try container.decodeIfPresent(Set<String>.self, forKey: .alwaysHidden) ?? defaults.alwaysHidden
        searchHotKey = try container.decodeIfPresent(HotKey.self, forKey: .searchHotKey)
    }
}

/// An item available in the Quick Search panel along with its current visibility status.
struct SearchableMenuBarItem: Identifiable, Equatable, Hashable, Sendable {
    enum Status: Equatable, Hashable, Sendable {
        case shown
        case hidden
        case alwaysHidden
        case hiddenByMacOS
    }

    let item: MenuBarItem
    let status: Status

    var id: String { item.id }
}

// MARK: Language

extension IceSettings {
    /// Settles the stored language with DragonKit's current one at launch, returning the
    /// language to switch to, if any. A stored choice wins, so a restored backup brings its
    /// language back. With none stored, the current choice (one made in 2.x, say) is kept.
    mutating func settleLanguage(current: DragonLanguage) -> DragonLanguage? {
        if let stored = language.flatMap(DragonLanguage.init(rawValue:)) {
            return stored == current ? nil : stored
        }
        language = current == .system ? nil : current.rawValue
        return nil
    }
}

// MARK: Items

extension IceSettings {
    /// How a menu bar item is displayed.
    enum ItemVisibility: Int, CaseIterable, Equatable, Hashable, Sendable {
        /// Visible in the menu bar.
        case show
        /// Hidden from the menu bar, shown in the Ice Bar.
        case hide
        /// Hidden from both the menu bar and the Ice Bar; accessible via Quick Search.
        case alwaysHide
    }

    /// Every item id hidden from the menu bar (`hidden` plus `alwaysHidden`).
    var allHidden: Set<String> {
        hidden.union(alwaysHidden)
    }

    /// Adds newly discovered items to the end of the order (they start as Show) and records
    /// each app's current name.
    mutating func merge(discovered: [MenuBarItem]) {
        var known = Set(order)
        for item in discovered {
            if known.insert(item.id).inserted {
                order.append(item.id)
            }
            if item.bundleIdentifier != nil, !item.name.isEmpty, names[item.id] != item.name {
                names[item.id] = item.name
            }
        }
    }

    /// The items Settings lists, in order: everything on screen now, plus hidden or always-hidden
    /// items whose app isn't running so they can still be shown again, plus the items macOS hides
    /// on its own (`hiddenByMacOS`, see ``MacOSHiddenApps``). A shown app that quit drops out of
    /// the list but keeps its place in the order for when it returns.
    func listedItems(discovered: [MenuBarItem], hiddenByMacOS: Set<String> = []) -> [MenuBarItem] {
        let present = Dictionary(discovered.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // An app macOS hides may never have been on screen for Ice to order it.
        let unordered = hiddenByMacOS.subtracting(order).sorted()
        return (order + unordered).compactMap { id in
            if let item = present[id] {
                return item
            }
            guard hidden.contains(id) || alwaysHidden.contains(id) || hiddenByMacOS.contains(id) else {
                return nil
            }
            return MenuBarItem(id: id, name: names[id] ?? "")
        }
    }

    /// What the Ice Bar shows: the hidden items (excluding always-hidden items), in order, that
    /// still have something to open. Hidden items are absent from MenuBarAgent's tree, so for an
    /// app the sign is that it is running; a system item is always there.
    func iceBarItems(discovered: [MenuBarItem], runningBundles: Set<String>) -> [MenuBarItem] {
        listedItems(discovered: discovered).filter { item in
            hidden.contains(item.id)
                && !alwaysHidden.contains(item.id)
                && item.bundleIdentifier.map(runningBundles.contains) ?? true
        }
    }

    /// Every active menu bar item available to Quick Search: items on screen right now plus
    /// running hidden, always-hidden, and macOS-hidden items (and all system items).
    func searchableItems(
        discovered: [MenuBarItem],
        runningBundles: Set<String>,
        hiddenByMacOS: Set<String> = []
    ) -> [SearchableMenuBarItem] {
        let presentIDs = Set(discovered.map(\.id))
        return listedItems(discovered: discovered, hiddenByMacOS: hiddenByMacOS).compactMap { item in
            let isAvailable = presentIDs.contains(item.id)
                || item.bundleIdentifier.map(runningBundles.contains) ?? true
            guard isAvailable else {
                return nil
            }
            let status: SearchableMenuBarItem.Status
            if alwaysHidden.contains(item.id) {
                status = .alwaysHidden
            } else if hidden.contains(item.id) {
                status = .hidden
            } else if hiddenByMacOS.contains(item.id) {
                status = .hiddenByMacOS
            } else {
                status = .shown
            }
            return SearchableMenuBarItem(item: item, status: status)
        }
    }

    func visibility(for id: String) -> ItemVisibility {
        if alwaysHidden.contains(id) {
            return .alwaysHide
        }
        if hidden.contains(id) {
            return .hide
        }
        return .show
    }

    mutating func setVisibility(_ visibility: ItemVisibility, for id: String) {
        switch visibility {
        case .show:
            hidden.remove(id)
            alwaysHidden.remove(id)
        case .hide:
            hidden.insert(id)
            alwaysHidden.remove(id)
        case .alwaysHide:
            alwaysHidden.insert(id)
            hidden.remove(id)
        }
    }

    func isHidden(_ id: String) -> Bool {
        allHidden.contains(id)
    }

    mutating func setHidden(_ isHidden: Bool, for id: String) {
        setVisibility(isHidden ? .hide : .show, for: id)
    }
}

// MARK: Apps macOS hides

extension IceSettings {
    /// Applies one read's verdict: `learned` maps each newly proven app to its build, and
    /// `forgotten` lists apps to drop.
    mutating func recordAppsMacOSHides(learned: [String: String], forgotten: Set<String> = []) {
        // A learned app joins the order (if it isn't there yet) so Settings can list and move it.
        for bundle in learned.keys.sorted() where !order.contains("bundle:\(bundle)") {
            order.append("bundle:\(bundle)")
        }
        // Ice itself is never kept, also when an older build saved it.
        var updated = appsMacOSHides.merging(learned) { _, new in new }.filter { !MacOSHiddenApps.isIce($0.key) }
        for bundle in forgotten {
            updated[bundle] = nil
        }
        if updated != appsMacOSHides {
            appsMacOSHides = updated
        }
    }

    /// The remembered apps Ice acts on: ``appsMacOSHides`` without Ice itself, which an older
    /// build may have saved.
    var rememberedAppsMacOSHides: [String: String] {
        appsMacOSHides.filter { !MacOSHiddenApps.isIce($0.key) }
    }

    /// The learned apps whose running build differs from the one that showed the bug: that
    /// evidence says nothing about the new build. `runningBuilds` maps a running app to its build.
    func staleAppsMacOSHides(runningBuilds: [String: String]) -> Set<String> {
        Set(rememberedAppsMacOSHides.compactMap { bundle, build in
            runningBuilds[bundle].flatMap { $0 == build ? nil : bundle }
        })
    }

    /// The running apps that pause hiding: none unless the setting is on, only learned apps
    /// running the build that showed the bug, and never an app set to Hide, since hiding that
    /// one is what the user asked for. `suspects` (see ``MacOSHiddenApps/suspects``) pause too,
    /// so Ice can check that their icon comes back.
    func appsThatPauseHiding(runningBuilds: [String: String], suspects: Set<String> = []) -> Set<String> {
        guard pausesHidingForAppsMacOSHides else {
            return []
        }
        let learned = rememberedAppsMacOSHides.compactMap { bundle, build in runningBuilds[bundle] == build ? bundle : nil }
        return Set(learned).union(suspects.intersection(runningBuilds.keys))
            .filter { !allHidden.contains("bundle:\($0)") && !MacOSHiddenApps.isIce($0) }
    }
}

// MARK: Order

extension IceSettings {
    /// Applies a new arrangement of part of the order (the Settings list or the Ice Bar's
    /// hidden items): the part's items are rearranged within the places they already hold, and
    /// every other item stays where it was. Ignored unless `arrangement` rearranges exactly the
    /// items of a part.
    mutating func reorder(_ arrangement: [String]) {
        let part = Set(arrangement)
        let slots = order.indices.filter { part.contains(order[$0]) }
        guard part.count == arrangement.count, slots.count == arrangement.count else {
            return
        }
        for (slot, id) in zip(slots, arrangement) {
            order[slot] = id
        }
    }

    /// Moves `id` into `target`'s place within the part `visible` (in its current order), as a
    /// drop onto `target` does: items between them shift one place toward where `id` was.
    mutating func move(_ id: String, onto target: String, within visible: [String]) {
        guard
            id != target,
            let from = visible.firstIndex(of: id),
            let to = visible.firstIndex(of: target)
        else {
            return
        }
        var arrangement = visible
        arrangement.remove(at: from)
        arrangement.insert(id, at: to)
        reorder(arrangement)
    }
}

// MARK: Backup

extension IceSettings {
    /// What a backup holds, one line per stored setting, listed in Backup & Restore under
    /// "A backup saves". A test keeps this in step with the stored properties.
    static let backupContentKeys: [(property: String, key: String)] = [
        ("launchAtLogin", "app.backup.contents.launchAtLogin"),
        ("language", "app.backup.contents.language"),
        ("showInMenuBar", "app.backup.contents.showInMenuBar"),
        ("hidden", "app.backup.contents.hidden"),
        ("order", "app.backup.contents.order"),
        ("pausesHidingForAppsMacOSHides", "app.backup.contents.pausesHidingForAppsMacOSHides"),
        ("alwaysHidden", "app.backup.contents.alwaysHidden"),
        ("searchHotKey", "app.backup.contents.searchHotKey"),
    ]
}
