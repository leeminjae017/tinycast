import Foundation
import Observation

/// Persists pinned apps, custom order, and user-created folders for the Applications grid.
@MainActor
@Observable
final class AppGridStore {
    private let fileURL: URL
    private(set) var state: AppGridPersistedState
    /// Active folder shown in the grid's overlay; transient, never persisted.
    var openFolderID: String?

    @ObservationIgnored private var writeTask: Task<Void, Never>?

    init(fileURL: URL? = nil) {
        let url = fileURL ?? AppPaths.applicationSupport().appendingPathComponent("app-grid.json")
        self.fileURL = url
        self.state = Self.load(from: url)
    }

    private static func load(from url: URL) -> AppGridPersistedState {
        guard let data = try? Data(contentsOf: url),
            let decoded = try? JSONDecoder().decode(AppGridPersistedState.self, from: data)
        else { return AppGridPersistedState() }
        return decoded
    }

    func isPinned(_ appID: String) -> Bool {
        state.pinnedIDs.contains(appID)
    }

    var folders: [AppGridFolder] { state.folders }

    var hasExcludedSuggested: Bool { !state.excludedSuggestedIDs.isEmpty }

    var openFolder: AppGridFolder? {
        guard let openFolderID else { return nil }
        return state.folders.first { $0.id == openFolderID }
    }

    @discardableResult
    func togglePin(_ appID: String) -> Bool {
        let pinned = AppGridLayout.togglePin(appID, in: &state)
        persist()
        return pinned
    }

    func excludeFromSuggested(_ appID: String) {
        AppGridLayout.excludeFromSuggested(appID, in: &state)
        persist()
    }

    func restoreExcludedSuggested() {
        AppGridLayout.restoreExcludedSuggested(in: &state)
        persist()
    }

    func moveEntry(token: String, before targetToken: String, currentTokens: [String]) {
        AppGridLayout.moveEntry(
            token: token, before: targetToken, currentTokens: currentTokens, in: &state)
        persist()
    }

    @discardableResult
    func createFolder(
        name: String, appIDs: [String], replacing targetToken: String?, currentTokens: [String]
    ) -> AppGridFolder {
        let folder = AppGridLayout.createFolder(
            name: name, appIDs: appIDs, replacing: targetToken,
            currentTokens: currentTokens, in: &state)
        persist()
        return folder
    }

    func addApp(_ appID: String, toFolder folderID: String, currentTokens: [String]) {
        AppGridLayout.addApp(appID, toFolder: folderID, currentTokens: currentTokens, in: &state)
        persist()
    }

    func removeApp(_ appID: String, fromFolder folderID: String) {
        AppGridLayout.removeApp(appID, fromFolder: folderID, in: &state)
        if let openFolderID, !state.folders.contains(where: { $0.id == openFolderID }) {
            self.openFolderID = nil
        }
        persist()
    }

    func renameFolder(_ folderID: String, to name: String) {
        AppGridLayout.renameFolder(folderID, to: name, in: &state)
        persist()
    }

    func moveAppInFolder(folderID: String, appID: String, before targetAppID: String) {
        AppGridLayout.moveAppInFolder(
            folderID: folderID, appID: appID, before: targetAppID, in: &state)
        persist()
    }

    func resetOrder() {
        AppGridLayout.resetOrder(in: &state)
        persist()
    }

    private func persist() {
        let snapshot = state
        let url = fileURL
        let previous = writeTask
        writeTask = Task.detached(priority: .utility) {
            await previous?.value
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            let dir = url.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }
}
