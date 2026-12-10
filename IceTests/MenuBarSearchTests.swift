//
//  MenuBarSearchTests.swift
//  IceTests
//
//  Tests for Quick Search filtering, ranking, and 3-state visibility inclusion.
//

import Testing
@testable import Ice_2

struct MenuBarSearchTests {
    private func entry(id: String, name: String, status: SearchableMenuBarItem.Status = .shown) -> SearchableMenuBarItem {
        SearchableMenuBarItem(item: MenuBarItem(id: id, name: name)!, status: status)
    }

    @Test func emptyOrWhitespaceQueryPreservesOrder() {
        let items = [
            entry(id: "bundle:eu.exelban.Stats", name: "Stats", status: .hidden),
            entry(id: "system:6", name: "Wi-Fi", status: .shown),
            entry(id: "bundle:com.getdropbox.dropbox", name: "Dropbox", status: .alwaysHidden),
        ]

        #expect(MenuBarSearch.filter(items, query: "", displayName: \.name) == items)
        #expect(MenuBarSearch.filter(items, query: "   ", displayName: \.name) == items)
    }

    @Test func ranksPrefixAheadOfSubstringFuzzyAndBundleMatch() {
        let bundleMatch = entry(id: "bundle:com.st.helper", name: "Helper")
        let fuzzyMatch = entry(id: "bundle:com.example.screentime", name: "Screen Time")
        let substringMatch = entry(id: "bundle:com.example.mystats", name: "MyStats")
        let prefixMatch = entry(id: "bundle:eu.exelban.Stats", name: "Stats", status: .hidden)

        let filtered = MenuBarSearch.filter(
            [bundleMatch, fuzzyMatch, substringMatch, prefixMatch],
            query: "st",
            displayName: \.name
        )

        #expect(filtered.map(\.id) == [prefixMatch.id, substringMatch.id, fuzzyMatch.id, bundleMatch.id])
    }

    @Test func fuzzyMatchesSubsequenceIgnoringCase() {
        let mirroring = entry(id: "system:7", name: "Screen Mirroring")
        let bluetooth = entry(id: "system:1", name: "Bluetooth")

        let filtered = MenuBarSearch.filter([bluetooth, mirroring], query: "sm", displayName: \.name)
        #expect(filtered.map(\.id) == [mirroring.id])
    }

    @Test func searchableItemsIncludesAlwaysHiddenAndExcludesNonRunningApps() {
        var settings = IceSettings()
        let stats = MenuBarItem(id: "bundle:eu.exelban.Stats", name: "Stats")!
        let dropbox = MenuBarItem(id: "bundle:com.getdropbox.dropbox", name: "Dropbox")!
        let quitApp = MenuBarItem(id: "bundle:com.example.quit", name: "QuitApp")!
        let wifi = MenuBarItem(id: "system:6", name: "Wi-Fi")!

        settings.merge(discovered: [stats, dropbox, quitApp, wifi])
        settings.setVisibility(.hide, for: stats.id)
        settings.setVisibility(.alwaysHide, for: dropbox.id)
        settings.setVisibility(.alwaysHide, for: quitApp.id)

        let searchable = settings.searchableItems(
            discovered: [wifi],
            runningBundles: ["eu.exelban.Stats", "com.getdropbox.dropbox"],
            hiddenByMacOS: []
        )

        #expect(searchable.map(\.id) == [stats.id, dropbox.id, wifi.id])
        #expect(searchable[0].status == .hidden)
        #expect(searchable[1].status == .alwaysHidden)
        #expect(searchable[2].status == .shown)
    }
}
