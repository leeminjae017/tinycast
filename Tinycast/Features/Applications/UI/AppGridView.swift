import AppKit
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
    @State private var folderPage = 0
    @State private var keyboardSelectionActive = false
    @State private var suppressNextSelectionHighlight = false

    private let folderColumns = 5
    private let folderRows = 3
    private var folderPageSize: Int { folderColumns * folderRows }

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
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Array(snapshot.gridEntries.enumerated()), id: \.element.id) { offset, entry in
                        gridEntryView(entry, flatIndex: offset)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 54)
            }
            .scrollIndicators(.automatic)
            .contentMargins(.vertical, 14, for: .scrollIndicators)
            .contentMargins(.trailing, 4, for: .scrollIndicators)

            if let folder = store.openFolder {
                folderOverlay(folder)
                    .zIndex(10)
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: store.openFolderID)
        .onChange(of: selection) { oldValue, newValue in
            if suppressNextSelectionHighlight {
                suppressNextSelectionHighlight = false
            } else if oldValue != newValue {
                keyboardSelectionActive = true
            }
        }
        .onChange(of: store.openFolderID) { _, _ in
            keyboardSelectionActive = false
            hoveredID = nil
        }
        .onChange(of: query) { _, newValue in
            if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                keyboardSelectionActive = false
            }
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
            AppIconView(app: app, pointSize: 78)
                .frame(width: 78, height: 78)
                .frame(width: 62, height: 62)
                .shadow(color: .black.opacity(0.26), radius: 5, y: 3)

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
            suppressNextSelectionHighlight = true
            keyboardSelectionActive = false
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
                columns: [GridItem(.fixed(22), spacing: 4), GridItem(.fixed(22), spacing: 4)],
                spacing: 4
            ) {
                ForEach(0..<4, id: \.self) { slot in
                    if slot < previewApps.count {
                        AppIconView(app: previewApps[slot], pointSize: 28)
                            .frame(width: 28, height: 28)
                            .frame(width: 22, height: 22)
                    } else {
                        Color.clear
                            .frame(width: 22, height: 22)
                    }
                }
            }
            .padding(7)
            .frame(width: 62, height: 62)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.13))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.white.opacity(0.20), lineWidth: 0.75)
                    )
            )
            .shadow(color: .black.opacity(0.22), radius: 5, y: 3)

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
            suppressNextSelectionHighlight = true
            keyboardSelectionActive = false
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
        let pageCount = max(1, (folderApps.count + folderPageSize - 1) / folderPageSize)
        let currentPage = min(max(folderPage, 0), pageCount - 1)
        let startIndex = currentPage * folderPageSize
        let pageApps = Array(folderApps.dropFirst(startIndex).prefix(folderPageSize))
        let modalShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        return ZStack {
            Color.black.opacity(0.42)
                .ignoresSafeArea()
                .transition(.opacity)
                .onTapGesture {
                    store.renameFolder(folder.id, to: folderNameDraft)
                    store.openFolderID = nil
                }

            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Text("\(currentPage + 1) / \(pageCount)")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .opacity(pageCount > 1 ? 1 : 0)
                        .frame(width: 56, alignment: .leading)

                    TextField(String(localized: "Folder"), text: $folderNameDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .frame(maxWidth: 220)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white.opacity(0.09))
                        )
                        .onSubmit {
                            store.renameFolder(folder.id, to: folderNameDraft)
                        }
                        .frame(maxWidth: .infinity)

                    Button {
                        store.renameFolder(folder.id, to: folderNameDraft)
                        store.openFolderID = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .frame(width: 56, alignment: .trailing)
                }

                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(minimum: 64), spacing: 6, alignment: .top),
                        count: folderColumns),
                    spacing: 10
                ) {
                    ForEach(0..<folderPageSize, id: \.self) { slot in
                        if slot < pageApps.count {
                            let app = pageApps[slot]
                            VStack(spacing: 5) {
                                AppIconView(app: app, pointSize: 64)
                                    .frame(width: 64, height: 64)
                                    .frame(width: 54, height: 54)
                                    .shadow(color: .black.opacity(0.24), radius: 4, y: 2)
                                Text(app.name)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .frame(maxWidth: .infinity)
                            }
                            .frame(height: 78, alignment: .top)
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .onTapGesture {
                                store.openFolderID = nil
                                onOpenApp(app)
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
                        } else {
                            Color.clear
                                .frame(height: 78)
                        }
                    }
                }
                .id(currentPage)
                .transition(.opacity)
                .animation(.easeOut(duration: 0.16), value: currentPage)

                folderPageDots(pageCount: pageCount, currentPage: currentPage)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(width: 520)
            .background {
                Color.black.opacity(0.42)
            }
            .background {
                Color.clear.glassEffect(.regular, in: modalShape)
            }
            .background {
                FolderScrollMonitor(pageCount: pageCount) { delta in
                    let next = min(max(folderPage + delta, 0), pageCount - 1)
                    if next != folderPage {
                        folderPage = next
                    }
                }
            }
            .clipShape(modalShape)
            .shadow(color: .black.opacity(0.48), radius: 24, y: 12)
            .transition(.scale(scale: 0.90).combined(with: .opacity))
        }
        .onAppear {
            folderNameDraft = folder.name
            folderPage = 0
        }
        .onChange(of: folderApps.count) { _, newCount in
            let maxPage = max(0, (newCount + folderPageSize - 1) / folderPageSize - 1)
            if folderPage > maxPage { folderPage = maxPage }
        }
    }

    private func folderPageDots(pageCount: Int, currentPage: Int) -> some View {
        let dotStep: CGFloat = 14
        let trackWidth = max(CGFloat(pageCount) * dotStep + 16, 40)
        return ZStack {
            if pageCount > 1 {
                HStack(spacing: 8) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        Circle()
                            .fill(Color.white.opacity(index == currentPage ? 0.92 : 0.28))
                            .frame(width: index == currentPage ? 7 : 6, height: index == currentPage ? 7 : 6)
                            .animation(.easeOut(duration: 0.15), value: currentPage)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.08)))
                .frame(width: trackWidth, height: 20)
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let fraction = min(max(value.location.x / trackWidth, 0), 0.9999)
                            let target = Int(fraction * CGFloat(pageCount))
                            if target != folderPage {
                                folderPage = target
                            }
                        }
                )
            }
        }
        .frame(height: 20)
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

/// Captures trackpad swipes and mouse wheel scrolls while a folder modal is open to turn pages.
private struct FolderScrollMonitor: NSViewRepresentable {
    let pageCount: Int
    let onTurnPage: (Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(pageCount: pageCount, onTurnPage: onTurnPage)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.start()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.pageCount = pageCount
        context.coordinator.onTurnPage = onTurnPage
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator {
        var pageCount: Int
        var onTurnPage: (Int) -> Void
        private var monitor: Any?
        private var accumulatedDelta: CGFloat = 0
        private var lastTurnTime: TimeInterval = 0

        init(pageCount: Int, onTurnPage: @escaping (Int) -> Void) {
            self.pageCount = pageCount
            self.onTurnPage = onTurnPage
        }

        func start() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self else { return event }
                return self.handleScroll(event)
            }
        }

        func stop() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        private func handleScroll(_ event: NSEvent) -> NSEvent? {
            guard pageCount > 1 else { return nil }
            if event.phase == .ended || event.phase == .cancelled {
                accumulatedDelta = 0
                return nil
            }
            if event.momentumPhase != [] {
                return nil
            }
            let now = ProcessInfo.processInfo.systemUptime
            guard now - lastTurnTime > 0.24 else { return nil }

            let dx = event.scrollingDeltaX
            let dy = event.scrollingDeltaY
            let primary = abs(dx) >= abs(dy) ? dx : dy
            let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 28 : 1
            accumulatedDelta += primary

            if abs(accumulatedDelta) >= threshold {
                // Natural horizontal swipe left (negative dx) or scroll down (negative dy) advances.
                let step = accumulatedDelta < 0 ? 1 : -1
                accumulatedDelta = 0
                lastTurnTime = now
                onTurnPage(step)
            }
            return nil
        }
    }
}
