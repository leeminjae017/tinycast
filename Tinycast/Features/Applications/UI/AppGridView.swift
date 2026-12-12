import SwiftUI
import UniformTypeIdentifiers

struct AppGridView: View {
    let snapshot: AppGridSnapshot
    let appByID: [String: AppEntry]
    let store: AppGridStore
    let query: String
    let selection: Int
    let onSelect: (Int) -> Void
    let onOpenApp: (AppEntry) -> Void
    let onShowInFinder: (AppEntry) -> Void
    let onUninstall: (AppEntry) -> Void

    @Environment(\.metrics) private var metrics
    @State private var draggedToken: String?
    @State private var dropTargetToken: String?
    @State private var hoveredID: String?
    @State private var folderNameDraft = ""
    @State private var keyboardSelectionActive = false

    private var showSelectionHighlight: Bool {
        keyboardSelectionActive || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(minimum: 56), spacing: 6, alignment: .top),
            count: AppGridLayout.columns)
    }

    private var currentTokens: [String] {
        snapshot.gridEntries.map(\.orderToken)
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 0) {
                    if !snapshot.topRow.isEmpty {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(Array(snapshot.topRow.enumerated()), id: \.element.id) { index, item in
                                if let app = appByID[item.appID] {
                                    appTile(
                                        app: app,
                                        tileID: item.id,
                                        isSelected: showSelectionHighlight && selection == index,
                                        showPinBadge: item.isPinned,
                                        isSuggestedTile: !item.isPinned,
                                        flatIndex: index)
                                }
                            }
                        }
                        Rectangle()
                            .fill(Color.white.opacity(0.16))
                            .frame(height: 1)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 12)
                    }

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(Array(snapshot.gridEntries.enumerated()), id: \.element.id) { offset, entry in
                            let flatIndex = snapshot.topRow.count + offset
                            gridEntryView(entry, flatIndex: flatIndex)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 54)
            }
            .scrollIndicators(.automatic)

            if let folder = store.openFolder {
                folderOverlay(folder)
            }
        }
        .onChange(of: selection) { oldValue, newValue in
            if oldValue != newValue { keyboardSelectionActive = true }
        }
    }

    @ViewBuilder
    private func gridEntryView(_ entry: AppGridEntry, flatIndex: Int) -> some View {
        let token = entry.orderToken
        let isDropTarget = dropTargetToken == token && draggedToken != token
        switch entry {
        case .app(let appID):
            if let app = appByID[appID] {
                appTile(
                    app: app,
                    tileID: entry.id,
                    isSelected: showSelectionHighlight && selection == flatIndex,
                    showPinBadge: false,
                    flatIndex: flatIndex,
                    isDropTarget: isDropTarget
                )
                .onDrag {
                    draggedToken = token
                    return NSItemProvider(object: token as NSString)
                }
                .onDrop(
                    of: [UTType.text],
                    delegate: AppGridDropDelegate(
                        targetToken: token,
                        targetAppID: app.id,
                        targetFolderID: nil,
                        draggedToken: $draggedToken,
                        dropTargetToken: $dropTargetToken,
                        currentTokens: currentTokens,
                        store: store
                    )
                )
            }
        case .folder(let folder):
            folderTile(
                folder: folder,
                isSelected: showSelectionHighlight && selection == flatIndex,
                flatIndex: flatIndex,
                isDropTarget: isDropTarget
            )
            .onDrag {
                draggedToken = token
                return NSItemProvider(object: token as NSString)
            }
            .onDrop(
                of: [UTType.text],
                delegate: AppGridDropDelegate(
                    targetToken: token,
                    targetAppID: nil,
                    targetFolderID: folder.id,
                    draggedToken: $draggedToken,
                    dropTargetToken: $dropTargetToken,
                    currentTokens: currentTokens,
                    store: store
                )
            )
        }
    }

    private func appTile(
        app: AppEntry,
        tileID: String,
        isSelected: Bool,
        showPinBadge: Bool,
        isSuggestedTile: Bool = false,
        flatIndex: Int,
        isDropTarget: Bool = false
    ) -> some View {
        VStack(spacing: 6) {
            AppIconView(app: app, pointSize: 64)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.24), radius: 5, y: 3)

            HStack(spacing: 4) {
                if showPinBadge {
                    Circle()
                        .fill(Color.white.opacity(0.65))
                        .frame(width: 5, height: 5)
                }
                Text(app.name)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
        .background(tileBackground(isSelected: isSelected, isHovered: hoveredID == tileID, isDropTarget: isDropTarget))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { inside in
            hoveredID = inside ? tileID : (hoveredID == tileID ? nil : hoveredID)
        }
        .onTapGesture {
            onSelect(flatIndex)
            onOpenApp(app)
        }
        .contextMenu {
            Button {
                onOpenApp(app)
            } label: {
                Label(String(localized: "Open"), systemImage: "arrow.up.forward.app")
            }

            Button {
                onShowInFinder(app)
            } label: {
                Label(String(localized: "Show in Finder"), systemImage: "folder")
            }

            Menu {
                ForEach(store.folders) { folder in
                    Button(folder.name) {
                        store.addApp(app.id, toFolder: folder.id, currentTokens: currentTokens)
                    }
                }
                if !store.folders.isEmpty { Divider() }
                Button {
                    let folder = store.createFolder(
                        name: String(localized: "New Folder"), appIDs: [app.id],
                        replacing: app.id, currentTokens: currentTokens)
                    folderNameDraft = folder.name
                    store.openFolderID = folder.id
                } label: {
                    Label(String(localized: "New Folder"), systemImage: "folder.badge.plus")
                }
            } label: {
                Label(String(localized: "Add to Folder…"), systemImage: "folder.badge.plus")
            }

            Button {
                store.togglePin(app.id)
            } label: {
                let pinned = store.isPinned(app.id)
                Label(
                    pinned ? String(localized: "Unpin") : String(localized: "Pin"),
                    systemImage: pinned ? "pin.slash" : "pin")
            }

            if isSuggestedTile {
                Button {
                    store.excludeFromSuggested(app.id)
                } label: {
                    Label(String(localized: "Exclude from Suggested"), systemImage: "eye.slash")
                }
            }

            if store.hasExcludedSuggested {
                Button {
                    store.restoreExcludedSuggested()
                } label: {
                    Label(String(localized: "Restore Suggested Apps"), systemImage: "arrow.counterclockwise")
                }
            }

            if app.primaryInstallationID == nil {
                Divider()
                Button(role: .destructive) {
                    onUninstall(app)
                } label: {
                    Label(String(localized: "Uninstall Application"), systemImage: "trash")
                }
            }
        }
    }

    private func folderTile(
        folder: AppGridFolder,
        isSelected: Bool,
        flatIndex: Int,
        isDropTarget: Bool
    ) -> some View {
        let previewApps = folder.appIDs.prefix(4).compactMap { appByID[$0] }
        let tileID = AppGridEntry.folder(folder).id
        return VStack(spacing: 6) {
            LazyVGrid(
                columns: [GridItem(.fixed(25), spacing: 3.5), GridItem(.fixed(25), spacing: 3.5)],
                spacing: 3.5
            ) {
                ForEach(previewApps) { app in
                    AppIconView(app: app, pointSize: 25)
                        .frame(width: 25, height: 25)
                        .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                }
            }
            .frame(width: 64, height: 64)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.white.opacity(0.24), lineWidth: 1)
                    )
            )
            .shadow(color: .black.opacity(0.2), radius: 5, y: 3)

            Text(folder.name)
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
        .background(tileBackground(isSelected: isSelected, isHovered: hoveredID == tileID, isDropTarget: isDropTarget))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { inside in
            hoveredID = inside ? tileID : (hoveredID == tileID ? nil : hoveredID)
        }
        .onTapGesture {
            onSelect(flatIndex)
            folderNameDraft = folder.name
            store.openFolderID = folder.id
        }
        .contextMenu {
            Button {
                folderNameDraft = folder.name
                store.openFolderID = folder.id
            } label: {
                Label(String(localized: "Open"), systemImage: "folder")
            }
            if store.state.customOrder != nil {
                Button {
                    store.resetOrder()
                } label: {
                    Label(String(localized: "Sort Alphabetically"), systemImage: "textformat.abc")
                }
            }
        }
    }

    private func folderOverlay(_ folder: AppGridFolder) -> some View {
        let folderApps = folder.appIDs.compactMap { appByID[$0] }
        return ZStack {
            Color.black.opacity(0.36)
                .ignoresSafeArea()
                .onTapGesture {
                    store.renameFolder(folder.id, to: folderNameDraft)
                    store.openFolderID = nil
                }

            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    TextField(String(localized: "Folder"), text: $folderNameDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white.opacity(0.1))
                        )
                        .onSubmit {
                            store.renameFolder(folder.id, to: folderNameDraft)
                        }

                    Button {
                        store.renameFolder(folder.id, to: folderNameDraft)
                        store.openFolderID = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
                    spacing: 12
                ) {
                    ForEach(folderApps) { app in
                        VStack(spacing: 5) {
                            AppIconView(app: app, pointSize: 48)
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .onTapGesture {
                                    store.openFolderID = nil
                                    onOpenApp(app)
                                }
                            Text(app.name)
                                .font(.system(size: 11))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Button(String(localized: "Remove")) {
                                store.removeApp(app.id, fromFolder: folder.id)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        }
                        .contextMenu {
                            Button(String(localized: "Open")) {
                                store.openFolderID = nil
                                onOpenApp(app)
                            }
                            Button(String(localized: "Show in Finder")) {
                                store.openFolderID = nil
                                onShowInFinder(app)
                            }
                            Button(String(localized: "Remove")) {
                                store.removeApp(app.id, fromFolder: folder.id)
                            }
                            if app.primaryInstallationID == nil {
                                Divider()
                                Button(String(localized: "Uninstall Application"), role: .destructive) {
                                    store.openFolderID = nil
                                    onUninstall(app)
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(width: 360)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.42), radius: 22, y: 12)
        }
        .onAppear { folderNameDraft = folder.name }
    }

    private func tileBackground(isSelected: Bool, isHovered: Bool, isDropTarget: Bool) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(
                isDropTarget
                    ? Color.accentColor.opacity(0.24)
                    : isSelected
                        ? Color.white.opacity(0.16)
                        : isHovered ? Color.white.opacity(0.09) : Color.clear
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isDropTarget ? Color.accentColor.opacity(0.8) : Color.clear, lineWidth: 1.5)
            )
    }
}

private struct AppGridDropDelegate: DropDelegate {
    let targetToken: String
    let targetAppID: String?
    let targetFolderID: String?
    @Binding var draggedToken: String?
    @Binding var dropTargetToken: String?
    let currentTokens: [String]
    let store: AppGridStore

    func dropEntered(info: DropInfo) {
        if draggedToken != targetToken {
            dropTargetToken = targetToken
        }
    }

    func dropExited(info: DropInfo) {
        if dropTargetToken == targetToken {
            dropTargetToken = nil
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        defer {
            draggedToken = nil
            dropTargetToken = nil
        }
        guard let sourceToken = draggedToken, sourceToken != targetToken else { return false }
        let sourceIsFolder = AppGridFolder.folderID(from: sourceToken) != nil

        // Dropping an app onto an existing folder adds it into that folder.
        if !sourceIsFolder, let folderID = targetFolderID {
            store.addApp(sourceToken, toFolder: folderID, currentTokens: currentTokens)
            return true
        }
        // Option-dropping an app onto another app creates a new folder; plain drop reorders.
        if !sourceIsFolder, let targetAppID, NSEvent.modifierFlags.contains(.option) {
            store.createFolder(
                name: String(localized: "New Folder"),
                appIDs: [targetAppID, sourceToken],
                replacing: targetToken,
                currentTokens: currentTokens)
            return true
        }
        store.moveEntry(token: sourceToken, before: targetToken, currentTokens: currentTokens)
        return true
    }
}
