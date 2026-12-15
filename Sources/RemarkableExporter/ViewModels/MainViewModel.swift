import AppKit
import Foundation
import SwiftUI

public enum AppScreenState: Equatable {
    case disconnected
    case loadingTree
    case ready
    case exporting
    case pausedOnDisconnect
    case finished
}

public enum SelectionState {
    case off
    case mixed
    case on
}

@MainActor
public final class MainViewModel: ObservableObject {
    @Published public private(set) var screenState: AppScreenState = .disconnected
    @Published public private(set) var nodes: [RMNode] = []
    @Published public private(set) var selectedIDs: Set<String> = []
    @Published public var conflictPolicy: ConflictPolicy = .rename
    @Published public var searchText: String = ""
    @Published public private(set) var isDemoMode: Bool = false
    @Published public private(set) var errorMessage: String?

    // Export progress state
    @Published public private(set) var exportCurrentIndex: Int = 0
    @Published public private(set) var exportTotalCount: Int = 0
    @Published public private(set) var exportCurrentFileName: String = ""
    @Published public private(set) var lastExportResult: ExportResult?
    @Published public private(set) var lastDestinationURL: URL?

    private var client: RemarkableClientProtocol
    private let monitor = DeviceMonitor()
    private var loadTask: Task<Void, Never>?
    private var exportTask: Task<Void, Never>?
    private var pendingResumeItems: [ExportTaskItem] = []

    public init(client: RemarkableClientProtocol = RemarkableAPIClient()) {
        self.client = client
    }

    public func startMonitoring() {
        monitor.start(client: client, intervalSeconds: 2.0) { [weak self] connected in
            guard let self else { return }
            self.handleConnectionChange(connected)
        }
    }

    public func stopMonitoring() {
        monitor.stop()
        loadTask?.cancel()
        exportTask?.cancel()
    }

    public func toggleDemoMode() {
        isDemoMode.toggle()
        loadTask?.cancel()
        exportTask?.cancel()
        errorMessage = nil
        lastExportResult = nil
        pendingResumeItems = []

        if isDemoMode {
            client = DemoRemarkableClient()
            monitor.stop()
            handleConnectionChange(true)
        } else {
            client = RemarkableAPIClient()
            nodes = []
            selectedIDs = []
            screenState = .disconnected
            startMonitoring()
        }
    }

    private func handleConnectionChange(_ connected: Bool) {
        if connected {
            if screenState == .disconnected {
                loadTree()
            }
        } else {
            if screenState != .exporting && screenState != .pausedOnDisconnect && screenState != .finished {
                loadTask?.cancel()
                nodes = []
                selectedIDs = []
                errorMessage = nil
                screenState = .disconnected
            }
        }
    }

    public func refreshTree() {
        loadTree()
    }

    private func loadTree() {
        loadTask?.cancel()
        errorMessage = nil
        screenState = .loadingTree

        let activeClient = client
        loadTask = Task {
            do {
                let fetchedNodes = try await TreeBuilder.buildTree(using: activeClient)
                if Task.isCancelled { return }
                self.nodes = fetchedNodes
                // By default, select all documents so a casual user can just click "Exporter".
                self.selectedIDs = Set(fetchedNodes.flatMap(\.allDocumentIDs))
                self.screenState = .ready
            } catch {
                if Task.isCancelled { return }
                self.errorMessage = error.localizedDescription
                self.screenState = .disconnected
            }
        }
    }

    // MARK: - Selection

    public var totalDocumentCount: Int {
        nodes.reduce(0) { $0 + $1.documentCount }
    }

    public var selectedDocumentCount: Int {
        selectedIDs.count
    }

    public func selectionState(for node: RMNode) -> SelectionState {
        let docIDs = node.allDocumentIDs
        guard !docIDs.isEmpty else { return .off }
        let selectedCount = docIDs.filter { selectedIDs.contains($0) }.count
        if selectedCount == 0 {
            return .off
        } else if selectedCount == docIDs.count {
            return .on
        } else {
            return .mixed
        }
    }

    public func toggleSelection(for node: RMNode) {
        let docIDs = node.allDocumentIDs
        guard !docIDs.isEmpty else { return }
        if selectionState(for: node) == .on {
            selectedIDs.subtract(docIDs)
        } else {
            selectedIDs.formUnion(docIDs)
        }
    }

    public func selectAll() {
        selectedIDs = Set(nodes.flatMap(\.allDocumentIDs))
    }

    public func deselectAll() {
        selectedIDs.removeAll()
    }

    // MARK: - Filtered Tree

    public var displayedNodes: [RMNode] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nodes }
        return filterNodes(nodes, query: query)
    }

    private func filterNodes(_ source: [RMNode], query: String) -> [RMNode] {
        var result: [RMNode] = []
        for node in source {
            if node.isFolder {
                let matchingChildren = filterNodes(node.children ?? [], query: query)
                if node.name.localizedCaseInsensitiveContains(query) || !matchingChildren.isEmpty {
                    result.append(
                        RMNode(
                            id: node.id,
                            name: node.name,
                            isFolder: true,
                            fileType: nil,
                            modifiedDate: node.modifiedDate,
                            children: matchingChildren.isEmpty ? (node.children ?? []) : matchingChildren
                        )
                    )
                }
            } else if node.name.localizedCaseInsensitiveContains(query) {
                result.append(node)
            }
        }
        return result
    }

    // MARK: - Export

    public func chooseFolderAndExport() {
        let items = ExportManager.collectExportItems(from: nodes, selectedIDs: selectedIDs)
        guard !items.isEmpty else { return }

        let panel = NSOpenPanel()
        panel.title = "Choisir le dossier de destination"
        panel.message = "Sélectionnez où enregistrer vos documents reMarkable en PDF."
        panel.prompt = "Exporter ici"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let destinationURL = panel.url else {
            return
        }

        lastDestinationURL = destinationURL
        pendingResumeItems = []
        startExport(items: items, to: destinationURL)
    }

    public func resumeExport() {
        guard let destinationURL = lastDestinationURL, !pendingResumeItems.isEmpty else {
            screenState = .ready
            return
        }
        let itemsToResume = pendingResumeItems
        pendingResumeItems = []
        startExport(items: itemsToResume, to: destinationURL, isResuming: true)
    }

    private func startExport(items: [ExportTaskItem], to destinationURL: URL, isResuming: Bool = false) {
        exportTask?.cancel()
        monitor.setPaused(true)
        screenState = .exporting
        exportCurrentIndex = 0
        exportTotalCount = items.count
        exportCurrentFileName = ""

        if !isResuming {
            lastExportResult = nil
        }

        let activeClient = client
        let policy = conflictPolicy

        exportTask = Task {
            let result = await ExportManager.exportItems(
                items,
                to: destinationURL,
                using: activeClient,
                conflictPolicy: policy
            ) { [weak self] current, total, fileName in
                self?.exportCurrentIndex = current
                self?.exportTotalCount = total
                self?.exportCurrentFileName = fileName
            }

            if Task.isCancelled {
                self.monitor.setPaused(false)
                self.screenState = .ready
                return
            }

            self.monitor.setPaused(false)

            // Merge with previous partial result when resuming
            let combinedExported = (isResuming ? (self.lastExportResult?.exportedURLs ?? []) : []) + result.exportedURLs
            let combinedSkipped = (isResuming ? (self.lastExportResult?.skippedCount ?? 0) : 0) + result.skippedCount
            let combinedFailures = (isResuming ? (self.lastExportResult?.failures ?? []) : []) + result.failures

            let finalResult = ExportResult(
                exportedURLs: combinedExported,
                skippedCount: combinedSkipped,
                failures: combinedFailures,
                remainingItems: result.remainingItems,
                pausedDueToDisconnect: result.pausedDueToDisconnect
            )
            self.lastExportResult = finalResult

            if result.pausedDueToDisconnect {
                self.pendingResumeItems = result.remainingItems
                self.screenState = .pausedOnDisconnect
            } else {
                self.pendingResumeItems = []
                self.screenState = .finished
            }
        }
    }

    public func cancelExport() {
        exportTask?.cancel()
        exportTask = nil
        pendingResumeItems = []
        monitor.setPaused(false)
        screenState = .ready
    }

    public func returnToBrowser() {
        pendingResumeItems = []
        screenState = .ready
    }

    public func revealInFinder() {
        if let firstFile = lastExportResult?.exportedURLs.first {
            NSWorkspace.shared.activateFileViewerSelecting([firstFile])
        } else if let folder = lastDestinationURL {
            NSWorkspace.shared.open(folder)
        }
    }
}
