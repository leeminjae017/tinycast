import Foundation

struct AppGridFolder: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var name: String
    var appIDs: [String]

    static let tokenPrefix = "folder:"

    var orderToken: String { Self.tokenPrefix + id }

    static func folderID(from token: String) -> String? {
        guard token.hasPrefix(tokenPrefix) else { return nil }
        return String(token.dropFirst(tokenPrefix.count))
    }
}

struct AppGridPersistedState: Codable, Equatable, Sendable {
    var pinnedIDs: [String] = []
    var excludedSuggestedIDs: [String] = []
    var folders: [AppGridFolder] = []
    /// Nil keeps localized alphabetical order; non-nil holds app IDs and `folder:<id>` tokens.
    var customOrder: [String]?

    init(
        pinnedIDs: [String] = [],
        excludedSuggestedIDs: [String] = [],
        folders: [AppGridFolder] = [],
        customOrder: [String]? = nil
    ) {
        self.pinnedIDs = pinnedIDs
        self.excludedSuggestedIDs = excludedSuggestedIDs
        self.folders = folders
        self.customOrder = customOrder
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pinnedIDs = try container.decodeIfPresent([String].self, forKey: .pinnedIDs) ?? []
        excludedSuggestedIDs =
            try container.decodeIfPresent([String].self, forKey: .excludedSuggestedIDs) ?? []
        folders = try container.decodeIfPresent([AppGridFolder].self, forKey: .folders) ?? []
        customOrder = try container.decodeIfPresent([String].self, forKey: .customOrder)
    }
}

struct AppGridSourceItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let frecency: Double
}

struct AppGridTopItem: Identifiable, Hashable, Sendable {
    let appID: String
    let isPinned: Bool

    var id: String { "top:\(appID)" }
}

enum AppGridEntry: Identifiable, Hashable, Sendable {
    case app(String)
    case folder(AppGridFolder)

    var id: String {
        switch self {
        case .app(let appID): return "grid:\(appID)"
        case .folder(let folder): return "grid:\(folder.orderToken)"
        }
    }

    var orderToken: String {
        switch self {
        case .app(let appID): return appID
        case .folder(let folder): return folder.orderToken
        }
    }
}

struct AppGridSnapshot: Equatable, Sendable {
    let topRow: [AppGridTopItem]
    let gridEntries: [AppGridEntry]
}

enum AppGridLayout {
    static let columns = 7

    static func build(
        apps: [AppGridSourceItem],
        state: AppGridPersistedState,
        query: String
    ) -> AppGridSnapshot {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let fuzzyQuery = FuzzyMatch.Query(trimmed)
        let appByID = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })

        let matchingApps: [AppGridSourceItem]
        if trimmed.isEmpty {
            matchingApps = apps
        } else {
            matchingApps = apps.filter {
                FuzzyMatch.match(fuzzyQuery, candidate: $0.name) != nil
            }
        }
        let matchingIDs = Set(matchingApps.map(\.id))

        // First row (7 slots): pinned apps first, then highest-frecency suggested apps.
        var pinnedTop: [AppGridTopItem] = []
        var pinnedSet: Set<String> = []
        for id in state.pinnedIDs where matchingIDs.contains(id) && pinnedSet.insert(id).inserted {
            pinnedTop.append(AppGridTopItem(appID: id, isPinned: true))
        }

        let remainingSlots = max(0, columns - pinnedTop.count)
        let excludedSet = Set(state.excludedSuggestedIDs)
        let suggested = matchingApps
            .filter { !pinnedSet.contains($0.id) && !excludedSet.contains($0.id) }
            .sorted { lhs, rhs in
                if lhs.frecency != rhs.frecency { return lhs.frecency > rhs.frecency }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            .prefix(remainingSlots)
            .map { AppGridTopItem(appID: $0.id, isPinned: false) }

        let topRow = pinnedTop + suggested

        // Build folders containing only installed apps; hide empty folders.
        var folderByID: [String: AppGridFolder] = [:]
        var appsInFolders: Set<String> = []
        for folder in state.folders {
            let liveIDs = folder.appIDs.filter { appByID[$0] != nil }
            guard !liveIDs.isEmpty else { continue }
            var cleaned = folder
            cleaned.appIDs = liveIDs
            folderByID[folder.id] = cleaned
            appsInFolders.formUnion(liveIDs)
        }

        // Collect all grid entries (standalone apps + folders).
        var entries: [AppGridEntry] = []
        for app in apps where !appsInFolders.contains(app.id) {
            if trimmed.isEmpty || matchingIDs.contains(app.id) {
                entries.append(.app(app.id))
            }
        }
        for folder in state.folders {
            guard let live = folderByID[folder.id] else { continue }
            if trimmed.isEmpty {
                entries.append(.folder(live))
            } else {
                let folderMatches = FuzzyMatch.match(fuzzyQuery, candidate: live.name) != nil
                let matchingChildren = live.appIDs.filter { matchingIDs.contains($0) }
                if folderMatches || !matchingChildren.isEmpty {
                    var filtered = live
                    if !folderMatches { filtered.appIDs = matchingChildren }
                    entries.append(.folder(filtered))
                }
            }
        }

        let orderedEntries = sortEntries(entries, customOrder: state.customOrder, appByID: appByID)
        return AppGridSnapshot(topRow: topRow, gridEntries: orderedEntries)
    }

    private static func sortEntries(
        _ entries: [AppGridEntry],
        customOrder: [String]?,
        appByID: [String: AppGridSourceItem]
    ) -> [AppGridEntry] {
        func displayName(_ entry: AppGridEntry) -> String {
            switch entry {
            case .app(let id): return appByID[id]?.name ?? id
            case .folder(let folder): return folder.name
            }
        }

        guard let customOrder else {
            return entries.sorted {
                displayName($0).localizedStandardCompare(displayName($1)) == .orderedAscending
            }
        }

        let rank = Dictionary(
            customOrder.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        return entries.sorted { lhs, rhs in
            let lRank = rank[lhs.orderToken]
            let rRank = rank[rhs.orderToken]
            switch (lRank, rRank) {
            case (let l?, let r?): return l < r
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil):
                return displayName(lhs).localizedStandardCompare(displayName(rhs)) == .orderedAscending
            }
        }
    }

    // MARK: - State mutations

    static func togglePin(_ appID: String, in state: inout AppGridPersistedState) -> Bool {
        if let index = state.pinnedIDs.firstIndex(of: appID) {
            state.pinnedIDs.remove(at: index)
            return false
        }
        state.excludedSuggestedIDs.removeAll { $0 == appID }
        state.pinnedIDs.append(appID)
        return true
    }

    static func excludeFromSuggested(_ appID: String, in state: inout AppGridPersistedState) {
        state.pinnedIDs.removeAll { $0 == appID }
        if !state.excludedSuggestedIDs.contains(appID) {
            state.excludedSuggestedIDs.append(appID)
        }
    }

    static func restoreExcludedSuggested(in state: inout AppGridPersistedState) {
        state.excludedSuggestedIDs.removeAll()
    }

    static func moveEntry(
        token: String, before targetToken: String, currentTokens: [String],
        in state: inout AppGridPersistedState
    ) {
        guard token != targetToken else { return }
        var order = currentTokens
        guard let fromIndex = order.firstIndex(of: token),
            let toIndex = order.firstIndex(of: targetToken)
        else { return }
        order.remove(at: fromIndex)
        let insertion = fromIndex < toIndex ? toIndex - 1 : toIndex
        order.insert(token, at: insertion)
        state.customOrder = order
    }

    @discardableResult
    static func createFolder(
        name: String, appIDs: [String], replacing targetToken: String?,
        currentTokens: [String], id: String = UUID().uuidString,
        in state: inout AppGridPersistedState
    ) -> AppGridFolder {
        let uniqueIDs = appIDs.reduce(into: [String]()) { result, appID in
            if !result.contains(appID) { result.append(appID) }
        }
        for appID in uniqueIDs {
            removeAppFromAllFolders(appID, in: &state)
        }
        let folder = AppGridFolder(id: id, name: name, appIDs: uniqueIDs)
        state.folders.append(folder)

        var order = currentTokens
        if let targetToken, let targetIndex = order.firstIndex(of: targetToken) {
            order[targetIndex] = folder.orderToken
        } else {
            order.insert(folder.orderToken, at: 0)
        }
        order.removeAll { uniqueIDs.contains($0) }
        state.customOrder = order
        return folder
    }

    static func addApp(
        _ appID: String, toFolder folderID: String, currentTokens: [String],
        in state: inout AppGridPersistedState
    ) {
        removeAppFromAllFolders(appID, in: &state)
        guard let index = state.folders.firstIndex(where: { $0.id == folderID }) else { return }
        if !state.folders[index].appIDs.contains(appID) {
            state.folders[index].appIDs.append(appID)
        }
        if state.customOrder != nil {
            var order = currentTokens
            order.removeAll { $0 == appID }
            state.customOrder = order
        }
    }

    static func removeApp(
        _ appID: String, fromFolder folderID: String, in state: inout AppGridPersistedState
    ) {
        guard let index = state.folders.firstIndex(where: { $0.id == folderID }) else { return }
        state.folders[index].appIDs.removeAll { $0 == appID }
        if state.folders[index].appIDs.isEmpty {
            let token = state.folders[index].orderToken
            state.folders.remove(at: index)
            if var order = state.customOrder, let pos = order.firstIndex(of: token) {
                order[pos] = appID
                state.customOrder = order
            }
        } else if var order = state.customOrder, !order.contains(appID) {
            order.append(appID)
            state.customOrder = order
        }
    }

    static func renameFolder(_ folderID: String, to name: String, in state: inout AppGridPersistedState) {
        guard let index = state.folders.firstIndex(where: { $0.id == folderID }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        state.folders[index].name = trimmed
    }

    static func resetOrder(in state: inout AppGridPersistedState) {
        state.customOrder = nil
    }

    private static func removeAppFromAllFolders(_ appID: String, in state: inout AppGridPersistedState) {
        for index in state.folders.indices {
            state.folders[index].appIDs.removeAll { $0 == appID }
        }
        state.folders.removeAll { $0.appIDs.isEmpty }
    }
}
