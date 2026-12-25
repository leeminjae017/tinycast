import AppKit
import SwiftUI
import Synchronization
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
    @State private var draggedFolderAppID: String?
    @State private var dropTargetFolderAppID: String?
    @State private var hoveredID: String?
    @State private var hoveredFolderAppID: String?
    @State private var titleHovered = false
    @State private var folderNameDraft = ""
    @State private var folderPage = 0
    @State private var folderPageDirection = 1
    @State private var keyboardSelectionActive = false
    @State private var suppressNextSelectionHighlight = false
    @FocusState private var folderTitleFocused: Bool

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
            .blur(radius: store.openFolderID == nil ? 0 : 14)
            .scaleEffect(store.openFolderID == nil ? 1 : 0.96)
            .brightness(store.openFolderID == nil ? 0 : -0.10)
            .allowsHitTesting(store.openFolderID == nil)

            if let folder = store.openFolder {
                folderOverlay(folder)
                    .zIndex(10)
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.86), value: store.openFolderID)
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
            GridAppIcon(app: app, pointSize: 78)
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
            .disabled(app.installing)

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
                        GridAppIcon(app: previewApps[slot], pointSize: 28)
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

    private func setFolderPage(_ target: Int, pageCount: Int) {
        let clamped = min(max(target, 0), max(0, pageCount - 1))
        guard clamped != folderPage else { return }
        folderPageDirection = clamped > folderPage ? 1 : -1
        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
            folderPage = clamped
        }
    }

    private func folderOverlay(_ folder: AppGridFolder) -> some View {
        let folderApps = folder.appIDs.compactMap { appByID[$0] }
        let pageCount = max(1, (folderApps.count + folderPageSize - 1) / folderPageSize)
        let currentPage = min(max(folderPage, 0), pageCount - 1)
        let startIndex = currentPage * folderPageSize
        let pageApps = Array(folderApps.dropFirst(startIndex).prefix(folderPageSize))
        let modalShape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        let cardWidth: CGFloat = 580

        return ZStack {
            Color.black.opacity(0.28)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
                .onTapGesture {
                    store.renameFolder(folder.id, to: folderNameDraft)
                    store.openFolderID = nil
                }

            VStack(spacing: 14) {
                // Floating Launchpad-style title above the glass card (no permanent gray box, no 1/2 badge).
                ZStack {
                    TextField(String(localized: "Folder"), text: $folderNameDraft)
                        .textFieldStyle(.plain)
                        .focused($folderTitleFocused)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .frame(maxWidth: 260)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(
                                    folderTitleFocused
                                        ? Color.white.opacity(0.14)
                                        : (titleHovered ? Color.white.opacity(0.06) : Color.clear)
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(
                                    folderTitleFocused ? Color.white.opacity(0.24) : Color.clear,
                                    lineWidth: 1)
                        )
                        .onHover { titleHovered = $0 }
                        .onSubmit {
                            store.renameFolder(folder.id, to: folderNameDraft)
                            folderTitleFocused = false
                        }
                        .shadow(color: .black.opacity(0.30), radius: 8, y: 2)

                    HStack {
                        Spacer()
                        Button {
                            store.renameFolder(folder.id, to: folderNameDraft)
                            store.openFolderID = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.65))
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(Color.white.opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 6)
                }
                .frame(width: cardWidth)

                VStack(spacing: 12) {
                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.flexible(minimum: 68), spacing: 16, alignment: .top),
                            count: folderColumns),
                        spacing: 12
                    ) {
                        ForEach(0..<folderPageSize, id: \.self) { slot in
                            if slot < pageApps.count {
                                let app = pageApps[slot]
                                let isHovered = hoveredFolderAppID == app.id
                                let isDropTarget =
                                    dropTargetFolderAppID == app.id && draggedFolderAppID != app.id
                                VStack(spacing: 5) {
                                    GridAppIcon(app: app, pointSize: 70)
                                        .frame(width: 70, height: 70)
                                        .frame(width: 56, height: 56)
                                        .shadow(color: .black.opacity(0.26), radius: 4, y: 2)
                                    Text(app.name)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .frame(maxWidth: .infinity)
                                }
                                .padding(.vertical, 4)
                                .padding(.horizontal, 4)
                                .frame(height: 80, alignment: .top)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(
                                            isDropTarget
                                                ? Color.accentColor.opacity(0.24)
                                                : (isHovered ? Color.white.opacity(0.11) : Color.clear)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(
                                                    isDropTarget
                                                        ? Color.accentColor.opacity(0.8) : Color.clear,
                                                    lineWidth: 1.5)
                                        )
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .onHover { inside in
                                    hoveredFolderAppID =
                                        inside ? app.id : (hoveredFolderAppID == app.id ? nil : hoveredFolderAppID)
                                }
                                .onTapGesture {
                                    guard !app.installing else { return }
                                    store.openFolderID = nil
                                    onOpenApp(app)
                                }
                                .onDrag {
                                    draggedFolderAppID = app.id
                                    return NSItemProvider(object: app.id as NSString)
                                }
                                .onDrop(
                                    of: [UTType.text],
                                    delegate: FolderAppDropDelegate(
                                        folderID: folder.id,
                                        targetAppID: app.id,
                                        draggedAppID: $draggedFolderAppID,
                                        dropTargetAppID: $dropTargetFolderAppID,
                                        store: store
                                    )
                                )
                                .contextMenu {
                                    Button(String(localized: "Open")) {
                                        store.openFolderID = nil
                                        onOpenApp(app)
                                    }
                                    .disabled(app.installing)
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
                                    .frame(height: 80)
                            }
                        }
                    }
                    .id(currentPage)
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: folderPageDirection >= 0 ? .trailing : .leading)
                                .combined(with: .opacity),
                            removal: .move(edge: folderPageDirection >= 0 ? .leading : .trailing)
                                .combined(with: .opacity)
                        )
                    )

                    folderPageDots(pageCount: pageCount, currentPage: currentPage)
                }
                .padding(.horizontal, 28)
                .padding(.top, 22)
                .padding(.bottom, 14)
                .frame(width: cardWidth)
                .background {
                    Color.black.opacity(0.32)
                }
                .background {
                    Color.clear.glassEffect(.regular, in: modalShape)
                }
                .background {
                    FolderScrollMonitor(pageCount: pageCount) { delta in
                        setFolderPage(folderPage + delta, pageCount: pageCount)
                    }
                }
                .clipShape(modalShape)
                .shadow(color: .black.opacity(0.46), radius: 26, y: 14)
            }
            .padding(.top, 8)
            .padding(.bottom, 28)
            .transition(.scale(scale: 0.90).combined(with: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .onAppear {
            folderNameDraft = folder.name
            folderPage = 0
            folderPageDirection = 1
            hoveredFolderAppID = nil
            folderTitleFocused = false
        }
        .onChange(of: folderApps.count) { _, newCount in
            let maxPage = max(0, (newCount + folderPageSize - 1) / folderPageSize - 1)
            if folderPage > maxPage { folderPage = maxPage }
        }
    }

    private func folderPageDots(pageCount: Int, currentPage: Int) -> some View {
        let dotStep: CGFloat = 14
        let trackWidth = max(CGFloat(pageCount) * dotStep + 18, 44)
        return ZStack {
            if pageCount > 1 {
                HStack(spacing: 8) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        Circle()
                            .fill(Color.white.opacity(index == currentPage ? 0.95 : 0.30))
                            .frame(width: index == currentPage ? 7 : 6, height: index == currentPage ? 7 : 6)
                            .animation(.easeOut(duration: 0.16), value: currentPage)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.09)))
                .frame(width: trackWidth, height: 22)
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let fraction = min(max(value.location.x / trackWidth, 0), 0.9999)
                            let target = Int(fraction * CGFloat(pageCount))
                            setFolderPage(target, pageCount: pageCount)
                        }
                )
            }
        }
        .frame(height: 22)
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

private struct FolderAppDropDelegate: DropDelegate {
    let folderID: String
    let targetAppID: String
    @Binding var draggedAppID: String?
    @Binding var dropTargetAppID: String?
    let store: AppGridStore

    func dropEntered(info: DropInfo) {
        if draggedAppID != targetAppID {
            dropTargetAppID = targetAppID
        }
    }

    func dropExited(info: DropInfo) {
        if dropTargetAppID == targetAppID {
            dropTargetAppID = nil
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        defer {
            draggedAppID = nil
            dropTargetAppID = nil
        }
        guard let sourceAppID = draggedAppID, sourceAppID != targetAppID else { return false }
        store.moveAppInFolder(folderID: folderID, appID: sourceAppID, before: targetAppID)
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

private struct GridAppIcon: View {
    let app: AppEntry
    let pointSize: CGFloat

    var body: some View {
        AppIconView(app: app, pointSize: pointSize)
            .brightness(app.installing ? -0.35 : 0)
            .overlay {
                if app.installing {
                    InstallIndicator(url: app.url, diameter: max(12, pointSize * 0.32))
                        .id(app.url)
                }
            }
    }
}

private struct InstallIndicator: View {
    @Environment(AppIndex.self) private var index
    let url: URL
    let diameter: CGFloat
    @State private var fraction: Double?

    var body: some View {
        ZStack {
            let ink = Color.white
            Circle().strokeBorder(ink, lineWidth: max(1, diameter / 14))
            if let fraction {
                // A half-radius inset makes the stroke reach the center of the disk.
                Circle().inset(by: diameter / 4)
                    .trim(from: 0, to: fraction)
                    .stroke(ink, lineWidth: diameter / 2)
                    .rotationEffect(.degrees(-90))
            } else {
                ProgressView().tint(.white).controlSize(.mini).scaleEffect(min(1, diameter / 16))
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Downloading"))
        .accessibilityValue(Text(fraction?.formatted(.percent.precision(.fractionLength(0))) ?? ""))
        .task { await monitor() }
    }

    private func monitor() async {
        let latest = Mutex<Progress?>(nil)
        let token = Progress.addSubscriber(forFileURL: url) { progress in
            latest.withLock { $0 = progress }
            return {
                latest.withLock { if $0 === progress { $0 = nil } }
            }
        }
        defer { Progress.removeSubscriber(token) }
        while !Task.isCancelled {
            if !AppEntry.isInstallPlaceholder(url) {
                await index.refresh()
                return
            }
            if let current = latest.withLock({ $0 }), !current.isIndeterminate {
                fraction = min(1, max(0, current.fractionCompleted))
            } else {
                fraction = nil
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
