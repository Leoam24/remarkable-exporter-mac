import Foundation
import Testing
@testable import RemarkableExporter

private final class MockRemarkableClient: RemarkableClientProtocol, @unchecked Sendable {
    var isConnected = true
    var folders: [String: [RMItem]] = [:]
    var failWithTimeoutOnID: String?
    var downloadCallCount = 0

    func checkConnection() async -> Bool {
        isConnected
    }

    func listDocuments(in folderID: String?) async throws -> [RMItem] {
        folders[folderID ?? ""] ?? []
    }

    func downloadPDF(documentID: String, to destinationURL: URL) async throws {
        downloadCallCount += 1
        if failWithTimeoutOnID == documentID {
            throw RemarkableError.timeout
        }
        let parent = destinationURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        try Data("%PDF-1.4\n%%EOF\n".utf8).write(to: destinationURL, options: .atomic)
    }
}

@Suite("RemarkableExporter Core Tests")
struct RemarkableExporterTests {
    @Test("Decode RMItem with VissibleName (double s)")
    func decodesVissibleName() throws {
        let json = """
        [
            {
                "ID": "abc-123",
                "Parent": "",
                "Type": "DocumentType",
                "VissibleName": "Mon Cahier",
                "ModifiedClient": "2026-12-14T10:00:00Z",
                "fileType": "notebook"
            }
        ]
        """.data(using: .utf8)!

        let items = try JSONDecoder().decode([RMItem].self, from: json)
        #expect(items.count == 1)
        #expect(items[0].id == "abc-123")
        #expect(items[0].visibleName == "Mon Cahier")
        #expect(!items[0].isFolder)
    }

    @Test("Sanitize filenames for macOS APFS")
    func sanitizesFilenames() {
        #expect(ExportManager.sanitizedFilename("Budget 2026 / Q1:Q2") == "Budget 2026 - Q1-Q2")
        #expect(ExportManager.sanitizedFilename("   ...   ") == "Sans titre")
        #expect(ExportManager.sanitizedFilename("") == "Sans titre")
    }

    @Test("TreeBuilder builds sorted hierarchy and prevents cycles")
    func buildsTreeSafely() async throws {
        let mock = MockRemarkableClient()
        mock.folders = [
            "": [
                RMItem(id: "doc-z", type: "DocumentType", visibleName: "Zebra"),
                RMItem(id: "folder-b", type: "CollectionType", visibleName: "B Folder"),
                RMItem(id: "folder-a", type: "CollectionType", visibleName: "A Folder")
            ],
            "folder-a": [
                RMItem(id: "doc-1", type: "DocumentType", visibleName: "Note 1"),
                RMItem(id: "folder-a", type: "CollectionType", visibleName: "A Folder")
            ],
            "folder-b": []
        ]

        let tree = try await TreeBuilder.buildTree(using: mock)
        #expect(tree.map(\.name) == ["A Folder", "B Folder", "Zebra"])
        #expect(tree[0].children?.map(\.name) == ["Note 1"])
        #expect(tree[1].children?.count == 0)
    }

    @Test("ExportManager handles conflict policies and pause on disconnect")
    func exportsSequentiallyWithConflictPolicies() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("rm_test_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let mock = MockRemarkableClient()
        let items = [
            ExportTaskItem(id: "1", name: "Notes / 1", relativeFolderComponents: ["Travail"]),
            ExportTaskItem(id: "2", name: "Notes / 1", relativeFolderComponents: ["Travail"]),
            ExportTaskItem(id: "3", name: "Rapport", relativeFolderComponents: [])
        ]

        // 1. Rename policy
        let result1 = await ExportManager.exportItems(
            items,
            to: tempDir,
            using: mock,
            conflictPolicy: .rename
        ) { _, _, _ in }

        #expect(result1.exportedURLs.count == 3)
        #expect(!result1.pausedDueToDisconnect)
        #expect(FileManager.default.fileExists(atPath: tempDir.appendingPathComponent("Travail/Notes - 1.pdf").path))
        #expect(FileManager.default.fileExists(atPath: tempDir.appendingPathComponent("Travail/Notes - 1 (2).pdf").path))
        #expect(FileManager.default.fileExists(atPath: tempDir.appendingPathComponent("Rapport.pdf").path))

        // 2. Skip policy
        let result2 = await ExportManager.exportItems(
            items,
            to: tempDir,
            using: mock,
            conflictPolicy: .skip
        ) { _, _, _ in }
        #expect(result2.skippedCount == 3)
        #expect(result2.exportedURLs.count == 0)

        // 3. Pause on disconnect / timeout
        mock.failWithTimeoutOnID = "2"
        let result3 = await ExportManager.exportItems(
            items,
            to: tempDir,
            using: mock,
            conflictPolicy: .overwrite
        ) { _, _, _ in }
        #expect(result3.pausedDueToDisconnect)
        #expect(result3.exportedURLs.count == 1)
        #expect(result3.remainingItems.map(\.id) == ["2", "3"])
    }
}
