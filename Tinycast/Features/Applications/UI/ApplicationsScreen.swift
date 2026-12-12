import SwiftUI

enum ApplicationsRow: Identifiable, Hashable {
    case topApp(AppGridTopItem)
    case entry(AppGridEntry)

    var id: String {
        switch self {
        case .topApp(let item): return item.id
        case .entry(let entry): return entry.id
        }
    }
}

/// The macOS 27-style Applications grid: top pinned + suggested row, then alphabetical/custom grid.
struct ApplicationsScreen: PaletteScreen {
    let appIndex: AppIndex
    let store: AppGridStore
    let core: AppCore
    let vm: PaletteState
    let openActions: () -> Void

    private var installedApps: [AppEntry] {
        appIndex.apps.filter { $0.kind == .application }
    }

    private var appByID: [String: AppEntry] {
        Dictionary(uniqueKeysWithValues: installedApps.map { ($0.id, $0) })
    }

    private var snapshot: AppGridSnapshot {
        let ranking = core.launcherRanking.snapshot()
        let sources = installedApps.map { app in
            AppGridSourceItem(
                id: app.id, name: app.name,
                frecency: ranking.usage(for: app.preferenceKey).frecency)
        }
        return AppGridLayout.build(apps: sources, state: store.state, query: vm.query)
    }

    var rows: [ApplicationsRow] {
        let snap = snapshot
        return snap.topRow.map { .topApp($0) } + snap.gridEntries.map { .entry($0) }
    }

    var primaryActionTitle: String {
        String(localized: "Open Application")
    }

    private func row(at selection: Int) -> ApplicationsRow? {
        let all = rows
        return all.indices.contains(selection) ? all[selection] : nil
    }

    private func selectedApp(at selection: Int) -> AppEntry? {
        guard let item = row(at: selection) else { return nil }
        switch item {
        case .topApp(let top): return appByID[top.appID]
        case .entry(.app(let appID)): return appByID[appID]
        case .entry(.folder): return nil
        }
    }

    func activate(at selection: Int) {
        guard let item = row(at: selection) else { return }
        switch item {
        case .topApp(let top):
            guard let app = appByID[top.appID] else { return }
            openApp(app)
        case .entry(.app(let appID)):
            guard let app = appByID[appID] else { return }
            openApp(app)
        case .entry(.folder(let folder)):
            store.openFolderID = folder.id
        }
    }

    func secondary(at selection: Int) -> Bool {
        guard let app = selectedApp(at: selection) else { return false }
        showInFinder(app)
        return true
    }

    func perform(_ shortcut: PaletteShortcut, at selection: Int) -> Bool {
        guard shortcut == .pin, let app = selectedApp(at: selection) else { return false }
        store.togglePin(app.id)
        return true
    }

    func actions(at selection: Int) -> PopoverMenuContent? {
        let snap = snapshot
        let currentTokens = snap.gridEntries.map(\.orderToken)
        if let app = selectedApp(at: selection) {
            let pinned = store.isPinned(app.id)
            let isSuggestedRow: Bool = {
                if case .topApp(let top) = row(at: selection) { return !top.isPinned }
                return false
            }()
            var items: [PopoverMenuItem] = [
                PopoverMenuItem(
                    title: String(localized: "Open"), systemImage: "arrow.up.forward.app"
                ) { openApp(app) },
                PopoverMenuItem(
                    title: String(localized: "Show in Finder"), systemImage: "folder"
                ) { showInFinder(app) },
                PopoverMenuItem(
                    title: pinned ? String(localized: "Unpin") : String(localized: "Pin"),
                    systemImage: pinned ? "pin.slash" : "pin", shortcut: "⌘."
                ) { store.togglePin(app.id) }
            ]
            if isSuggestedRow {
                items.append(
                    PopoverMenuItem(
                        title: String(localized: "Exclude from Suggested"), systemImage: "eye.slash"
                    ) { store.excludeFromSuggested(app.id) })
            }
            if store.hasExcludedSuggested {
                items.append(
                    PopoverMenuItem(
                        title: String(localized: "Restore Suggested Apps"),
                        systemImage: "arrow.counterclockwise"
                    ) { store.restoreExcludedSuggested() })
            }
            items.append(
                PopoverMenuItem(
                    title: String(localized: "New Folder"), systemImage: "folder.badge.plus",
                    startsSection: true
                ) {
                    let folder = store.createFolder(
                        name: String(localized: "New Folder"), appIDs: [app.id],
                        replacing: app.id, currentTokens: currentTokens)
                    store.openFolderID = folder.id
                })
            if store.state.customOrder != nil {
                items.append(
                    PopoverMenuItem(
                        title: String(localized: "Sort Alphabetically"),
                        systemImage: "textformat.abc"
                    ) { store.resetOrder() })
            }
            if app.primaryInstallationID == nil {
                items.append(
                    PopoverMenuItem(
                        title: String(localized: "Uninstall Application"), systemImage: "trash",
                        startsSection: true, isDestructive: true
                    ) { core.uninstallCoordinator.beginUninstall(app) })
            }
            return PopoverMenuContent(header: app.name, items: items)
        }
        if case .entry(.folder(let folder)) = row(at: selection) {
            var items: [PopoverMenuItem] = [
                PopoverMenuItem(
                    title: String(localized: "Open"), systemImage: "folder"
                ) { store.openFolderID = folder.id }
            ]
            if store.state.customOrder != nil {
                items.append(
                    PopoverMenuItem(
                        title: String(localized: "Sort Alphabetically"),
                        systemImage: "textformat.abc", startsSection: true
                    ) { store.resetOrder() })
            }
            return PopoverMenuContent(header: folder.name, items: items)
        }
        return nil
    }

    func move(_ delta: Int, axis: PaletteAxis, from selection: Int) -> Int? {
        let snap = snapshot
        let topCount = snap.topRow.count
        let total = topCount + snap.gridEntries.count
        guard total > 0 else { return 0 }
        let columns = AppGridLayout.columns
        switch axis {
        case .horizontal:
            return min(max(selection + delta, 0), total - 1)
        case .vertical:
            if selection < topCount {
                if delta > 0 {
                    let target = topCount + min(selection, max(0, snap.gridEntries.count - 1))
                    return snap.gridEntries.isEmpty ? selection : target
                }
                return selection
            }
            let gridIndex = selection - topCount
            if delta < 0, gridIndex < columns, topCount > 0 {
                return min(gridIndex, topCount - 1)
            }
            let nextGrid = gridIndex + delta * columns
            guard nextGrid >= 0, nextGrid < snap.gridEntries.count else { return selection }
            return topCount + nextGrid
        }
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(
            AppGridView(
                snapshot: snapshot,
                appByID: appByID,
                store: store,
                query: vm.query,
                selection: selection,
                onSelect: { vm.selection = $0 },
                onOpenApp: openApp,
                onShowInFinder: showInFinder,
                onUninstall: { core.uninstallCoordinator.beginUninstall($0) }
            )
        )
    }

    private func openApp(_ app: AppEntry) {
        core.launcherCoordinator.launch(app, searchQuery: vm.query.isEmpty ? nil : vm.query)
    }

    private func showInFinder(_ app: AppEntry) {
        core.paletteCoordinator.hidePalette(restoreFocus: false)
        AppLauncher.showInFinder(app.url)
    }
}
