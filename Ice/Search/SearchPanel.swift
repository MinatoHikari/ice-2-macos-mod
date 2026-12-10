//
//  SearchPanel.swift
//  Ice
//
//  A Raycast-style non-activating Liquid Glass launcher for searching and opening
//  any menu bar item (shown, hidden, always hidden, or hidden by macOS).
//

import AppKit
import DragonKit
import SwiftUI

/// Shared observable state between `SearchPanel` (AppKit event monitors) and `SearchPanelView`.
@MainActor
@Observable
final class SearchPanelState {
    var query = ""
    var selectedID: String?
    var session = 0
}

/// Raycast-style floating panel that searches all active menu bar items without activating Ice.
@MainActor
final class SearchPanel: NSPanel {
    private static let panelWidth: CGFloat = 520

    private let model: SettingsModel
    private let state = SearchPanelState()
    private let onSelect: (SearchableMenuBarItem) -> Void
    private let hostingView: NSHostingView<SearchPanelView>
    private var monitors = [Any]()
    private var anchorTopY: CGFloat?
    private var anchorMidX: CGFloat?
    private var minYBound: CGFloat = 16

    init(model: SettingsModel, onSelect: @escaping (SearchableMenuBarItem) -> Void) {
        self.model = model
        self.onSelect = onSelect
        var dismissAndSelect: (SearchableMenuBarItem) -> Void = { _ in }
        var layoutPanel: () -> Void = {}
        self.hostingView = NSHostingView(rootView: SearchPanelView(
            model: model,
            state: state,
            onSelect: { entry in dismissAndSelect(entry) },
            onLayoutChange: { layoutPanel() }
        ))
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: 120),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        dismissAndSelect = { [weak self] entry in
            self?.hide()
            onSelect(entry)
        }
        layoutPanel = { [weak self] in
            self?.layOut()
        }
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let glass = NSGlassEffectView()
        glass.cornerRadius = 16
        glass.contentView = hostingView
        contentView = glass
        setAccessibilityLabel(L("app.search.title"))
    }

    override var canBecomeKey: Bool { true }

    /// Shows the search panel when closed, or hides it when open.
    func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else {
            return
        }
        state.query = ""
        state.session += 1
        let items = filteredItems()
        state.selectedID = items.first?.id

        let visible = screen.visibleFrame
        anchorMidX = visible.midX
        anchorTopY = visible.maxY - visible.height * 0.20
        minYBound = visible.minY + 16
        layOut()
        makeKeyAndOrderFront(nil)
        installMonitors()
    }

    private func layOut() {
        guard let anchorMidX, let anchorTopY else {
            return
        }
        let height = min(max(hostingView.fittingSize.height, 110), 420)
        let x = anchorMidX - Self.panelWidth / 2
        let y = max(minYBound, anchorTopY - height)
        setFrame(NSRect(x: x, y: y, width: Self.panelWidth, height: height), display: true)
    }

    func hide() {
        removeMonitors()
        orderOut(nil)
    }

    private func filteredItems() -> [SearchableMenuBarItem] {
        MenuBarSearch.filter(model.searchableItems, query: state.query, displayName: ItemAppearance.name(for:))
    }

    private func moveSelection(by delta: Int) {
        let items = filteredItems()
        guard !items.isEmpty else {
            state.selectedID = nil
            return
        }
        guard let currentID = state.selectedID,
              let index = items.firstIndex(where: { $0.id == currentID }) else {
            state.selectedID = delta >= 0 ? items.first?.id : items.last?.id
            return
        }
        let next = (index + delta + items.count) % items.count
        state.selectedID = items[next].id
    }

    private func activateSelection() {
        let items = filteredItems()
        guard !items.isEmpty else {
            return
        }
        let target = items.first(where: { $0.id == state.selectedID }) ?? items[0]
        hide()
        onSelect(target)
    }

    private func installMonitors() {
        removeMonitors()
        if let monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown],
            handler: { [weak self] _ in self?.hide() }
        ) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .leftMouseDown, .rightMouseDown],
            handler: { [weak self] event in
                guard let self, self.isVisible else {
                    return event
                }
                if event.type == .keyDown {
                    guard event.window === self else {
                        return event
                    }
                    return handleKeyDown(event)
                }
                if let window = event.window, window !== self {
                    hide()
                }
                return event
            }
        ) {
            monitors.append(monitor)
        }
    }

    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch event.keyCode {
        case 53: // Escape
            hide()
            return nil
        case 125: // Down Arrow
            moveSelection(by: 1)
            return nil
        case 126: // Up Arrow
            moveSelection(by: -1)
            return nil
        case 36, 76: // Return, Keypad Enter
            activateSelection()
            return nil
        case 35 where modifiers == .control: // Ctrl+P
            moveSelection(by: -1)
            return nil
        case 45 where modifiers == .control: // Ctrl+N
            moveSelection(by: 1)
            return nil
        default:
            return event
        }
    }

    private func removeMonitors() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }
}

/// The content inside `SearchPanel`: search field, live results, and keyboard hints.
private struct SearchPanelView: View {
    let model: SettingsModel
    @Bindable var state: SearchPanelState
    let onSelect: (SearchableMenuBarItem) -> Void
    let onLayoutChange: () -> Void

    @FocusState private var isSearchFocused: Bool
    @State private var hoveredID: String?

    private var results: [SearchableMenuBarItem] {
        MenuBarSearch.filter(model.searchableItems, query: state.query, displayName: ItemAppearance.name(for:))
    }

    var body: some View {
        let items = results
        VStack(spacing: 0) {
            searchField
            Divider()
                .opacity(0.45)
            resultList(items: items)
            Divider()
                .opacity(0.45)
            footerBar
        }
        .frame(width: 520)
        .dragonLocalized()
        .onChange(of: state.session) { _, _ in
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onChange(of: state.query) { _, _ in
            let updated = results
            if let selected = state.selectedID, updated.contains(where: { $0.id == selected }) {
                DispatchQueue.main.async { onLayoutChange() }
                return
            }
            state.selectedID = updated.first?.id
            DispatchQueue.main.async { onLayoutChange() }
        }
        .onChange(of: items.count) { _, _ in
            DispatchQueue.main.async { onLayoutChange() }
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(L("app.search.placeholder"), text: $state.query)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .focused($isSearchFocused)
            if !state.query.isEmpty {
                Button {
                    state.query = ""
                    isSearchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    @ViewBuilder
    private func resultList(items: [SearchableMenuBarItem]) -> some View {
        if items.isEmpty {
            Text(L("app.search.empty"))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(items) { entry in
                            SearchResultRow(
                                entry: entry,
                                isSelected: state.selectedID == entry.id,
                                isHovered: hoveredID == entry.id
                            )
                            .id(entry.id)
                            .contentShape(RoundedRectangle(cornerRadius: 8))
                            .onHover { inside in
                                hoveredID = inside ? entry.id : (hoveredID == entry.id ? nil : hoveredID)
                            }
                            .onTapGesture {
                                state.selectedID = entry.id
                                onSelect(entry)
                            }
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 316)
                .onChange(of: state.selectedID, initial: false) { _, newID in
                    if let newID {
                        withAnimation(.easeOut(duration: 0.1)) {
                            proxy.scrollTo(newID)
                        }
                    }
                }
            }
        }
    }

    private var footerBar: some View {
        HStack(spacing: 14) {
            keyHint("↑↓", label: L("app.search.hint.navigate"))
            keyHint("↩", label: L("app.search.hint.open"))
            keyHint("⎋", label: L("app.search.hint.close"))
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func keyHint(_ key: String, label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.caption2.monospaced())
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
            Text(label)
        }
    }
}

private struct SearchResultRow: View {
    let entry: SearchableMenuBarItem
    let isSelected: Bool
    let isHovered: Bool

    var body: some View {
        HStack(spacing: 10) {
            ItemIcon(item: entry.item, size: 22)
            Text(ItemAppearance.name(for: entry.item))
                .lineLimit(1)
            Spacer()
            if let badge = statusBadge {
                Text(badge)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(.quaternary.opacity(0.75), in: Capsule())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(rowBackground, in: RoundedRectangle(cornerRadius: 8))
    }

    private var rowBackground: some ShapeStyle {
        if isSelected {
            return AnyShapeStyle(Color.accentColor.opacity(0.22))
        }
        if isHovered {
            return AnyShapeStyle(Color.primary.opacity(0.06))
        }
        return AnyShapeStyle(Color.clear)
    }

    private var statusBadge: String? {
        switch entry.status {
        case .shown: nil
        case .hidden: L("app.search.status.hidden")
        case .alwaysHidden: L("app.search.status.alwaysHidden")
        case .hiddenByMacOS: L("app.search.status.hiddenByMacOS")
        }
    }
}
