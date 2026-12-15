import Foundation

public enum ConflictPolicy: String, CaseIterable, Identifiable, Sendable {
    case rename
    case skip
    case overwrite

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .rename: return "Renommer (fichier (2).pdf)"
        case .skip: return "Ignorer les fichiers existants"
        case .overwrite: return "Remplacer les fichiers existants"
        }
    }
}

public struct ExportTaskItem: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let relativeFolderComponents: [String]

    public init(id: String, name: String, relativeFolderComponents: [String]) {
        self.id = id
        self.name = name
        self.relativeFolderComponents = relativeFolderComponents
    }
}

public struct ExportFailure: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let message: String

    public init(id: String, name: String, message: String) {
        self.id = id
        self.name = name
        self.message = message
    }
}

public struct ExportResult: Sendable {
    public let exportedURLs: [URL]
    public let skippedCount: Int
    public let failures: [ExportFailure]
    public let remainingItems: [ExportTaskItem]
    public let pausedDueToDisconnect: Bool
}

public enum ExportManager {
    /// Flattens selected documents from the tree while preserving their folder path.
    public static func collectExportItems(from nodes: [RMNode], selectedIDs: Set<String>) -> [ExportTaskItem] {
        var result: [ExportTaskItem] = []
        collect(nodes: nodes, pathComponents: [], selectedIDs: selectedIDs, into: &result)
        return result
    }

    private static func collect(
        nodes: [RMNode],
        pathComponents: [String],
        selectedIDs: Set<String>,
        into result: inout [ExportTaskItem]
    ) {
        for node in nodes {
            if node.isFolder {
                let folderName = sanitizedFilename(node.name)
                collect(
                    nodes: node.children ?? [],
                    pathComponents: pathComponents + [folderName],
                    selectedIDs: selectedIDs,
                    into: &result
                )
            } else if selectedIDs.contains(node.id) {
                result.append(
                    ExportTaskItem(
                        id: node.id,
                        name: node.name,
                        relativeFolderComponents: pathComponents
                    )
                )
            }
        }
    }

    /// Sanitizes a reMarkable folder or document name so it is safe on macOS APFS/HFS+.
    public static func sanitizedFilename(_ raw: String) -> String {
        let replaced = raw
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\0", with: "")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Avoid hidden files or special directory names like "." or ".."
        let strippedDots = replaced.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if replaced.isEmpty || strippedDots.isEmpty {
            return "Sans titre"
        }
        return replaced
    }

    /// Resolves the target file URL on disk according to `ConflictPolicy`.
    /// Returns `nil` when the file already exists and `policy == .skip`.
    public static func resolveDestinationURL(
        baseDirectory: URL,
        relativeFolderComponents: [String],
        documentName: String,
        policy: ConflictPolicy,
        fileManager: FileManager = .default
    ) -> URL? {
        var dir = baseDirectory
        for component in relativeFolderComponents {
            dir = dir.appendingPathComponent(sanitizedFilename(component), isDirectory: true)
        }

        let cleanBase = sanitizedFilename(documentName)
        let baseName = cleanBase.lowercased().hasSuffix(".pdf")
            ? String(cleanBase.dropLast(4))
            : cleanBase

        let initialURL = dir.appendingPathComponent("\(baseName).pdf")
        if !fileManager.fileExists(atPath: initialURL.path) {
            return initialURL
        }

        switch policy {
        case .overwrite:
            return initialURL
        case .skip:
            return nil
        case .rename:
            var index = 2
            while true {
                let candidate = dir.appendingPathComponent("\(baseName) (\(index)).pdf")
                if !fileManager.fileExists(atPath: candidate.path) {
                    return candidate
                }
                index += 1
            }
        }
    }

    /// Sequentially exports items (1 at a time) to avoid overloading the reMarkable CPU.
    public static func exportItems(
        _ items: [ExportTaskItem],
        to destinationRoot: URL,
        using client: RemarkableClientProtocol,
        conflictPolicy: ConflictPolicy,
        onProgress: @MainActor @Sendable (Int, Int, String) -> Void
    ) async -> ExportResult {
        var exportedURLs: [URL] = []
        var skippedCount = 0
        var failures: [ExportFailure] = []
        let total = items.count

        for (index, item) in items.enumerated() {
            if Task.isCancelled {
                return ExportResult(
                    exportedURLs: exportedURLs,
                    skippedCount: skippedCount,
                    failures: failures,
                    remainingItems: Array(items[index...]),
                    pausedDueToDisconnect: false
                )
            }

            await onProgress(index + 1, total, item.name)

            guard let targetURL = resolveDestinationURL(
                baseDirectory: destinationRoot,
                relativeFolderComponents: item.relativeFolderComponents,
                documentName: item.name,
                policy: conflictPolicy
            ) else {
                skippedCount += 1
                continue
            }

            do {
                try await client.downloadPDF(documentID: item.id, to: targetURL)
                exportedURLs.append(targetURL)
            } catch {
                if Task.isCancelled {
                    return ExportResult(
                        exportedURLs: exportedURLs,
                        skippedCount: skippedCount,
                        failures: failures,
                        remainingItems: Array(items[index...]),
                        pausedDueToDisconnect: false
                    )
                }

                if RemarkableError.isConnectionLoss(error) {
                    return ExportResult(
                        exportedURLs: exportedURLs,
                        skippedCount: skippedCount,
                        failures: failures,
                        remainingItems: Array(items[index...]),
                        pausedDueToDisconnect: true
                    )
                }

                failures.append(
                    ExportFailure(
                        id: item.id,
                        name: item.name,
                        message: error.localizedDescription
                    )
                )
            }
        }

        return ExportResult(
            exportedURLs: exportedURLs,
            skippedCount: skippedCount,
            failures: failures,
            remainingItems: [],
            pausedDueToDisconnect: false
        )
    }
}
