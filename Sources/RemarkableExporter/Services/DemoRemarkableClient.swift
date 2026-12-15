import Foundation

/// Offline demo client so the user can preview the UI and test PDF exports without a physical tablet.
public final class DemoRemarkableClient: RemarkableClientProtocol, @unchecked Sendable {
    private let itemsByFolder: [String: [RMItem]] = [
        "": [
            RMItem(id: "folder-travail", parent: "", type: "CollectionType", visibleName: "Travail", modifiedClient: "2026-12-10T09:15:00Z"),
            RMItem(id: "folder-perso", parent: "", type: "CollectionType", visibleName: "Lectures & Perso", modifiedClient: "2026-12-12T18:30:00Z"),
            RMItem(id: "doc-notes-rapides", parent: "", type: "DocumentType", visibleName: "Notes rapides", modifiedClient: "2026-12-14T14:20:00Z", fileType: "notebook")
        ],
        "folder-travail": [
            RMItem(id: "folder-reunions", parent: "folder-travail", type: "CollectionType", visibleName: "Réunions 2026", modifiedClient: "2026-12-11T10:00:00Z"),
            RMItem(id: "doc-cahier-projet", parent: "folder-travail", type: "DocumentType", visibleName: "Cahier des charges", modifiedClient: "2026-12-09T16:45:00Z", fileType: "pdf"),
            RMItem(id: "doc-schema", parent: "folder-travail", type: "DocumentType", visibleName: "Schéma architecture / v2", modifiedClient: "2026-12-08T11:10:00Z", fileType: "notebook")
        ],
        "folder-reunions": [
            RMItem(id: "doc-cr-lundi", parent: "folder-reunions", type: "DocumentType", visibleName: "Compte-rendu Lundi", modifiedClient: "2026-12-14T09:30:00Z", fileType: "notebook"),
            RMItem(id: "doc-roadmap", parent: "folder-reunions", type: "DocumentType", visibleName: "Roadmap Q1:Q2", modifiedClient: "2026-12-13T17:00:00Z", fileType: "pdf")
        ],
        "folder-perso": [
            RMItem(id: "doc-livre", parent: "folder-perso", type: "DocumentType", visibleName: "Clean Architecture (annoté)", modifiedClient: "2026-12-01T21:00:00Z", fileType: "epub")
        ]
    ]

    public init() {}

    public func checkConnection() async -> Bool {
        true
    }

    public func listDocuments(in folderID: String?) async throws -> [RMItem] {
        try await Task.sleep(nanoseconds: 120_000_000)
        return itemsByFolder[folderID ?? ""] ?? []
    }

    public func downloadPDF(documentID: String, to destinationURL: URL) async throws {
        try await Task.sleep(nanoseconds: 350_000_000)
        let title = itemsByFolder.values.flatMap { $0 }.first(where: { $0.id == documentID })?.visibleName ?? documentID
        let pdfContent = Self.minimalPDF(title: title)
        let parentDir = destinationURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
        try pdfContent.write(to: destinationURL, options: .atomic)
    }

    private static func minimalPDF(title: String) -> Data {
        let safeTitle = title
            .replacingOccurrences(of: "(", with: "[")
            .replacingOccurrences(of: ")", with: "]")
        let stream = "BT /F1 18 Tf 50 750 Td (reMarkable Demo: \(safeTitle)) Tj ET"
        let objects = [
            "1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n",
            "2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n",
            "3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj\n",
            "4 0 obj << /Length \(stream.utf8.count) >> stream\n\(stream)\nendstream endobj\n",
            "5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj\n"
        ]
        var body = "%PDF-1.4\n"
        var offsets: [Int] = [0]
        for obj in objects {
            offsets.append(body.utf8.count)
            body += obj
        }
        let xrefStart = body.utf8.count
        body += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n"
        for offset in offsets.dropFirst() {
            body += String(format: "%010d 00000 n \n", offset)
        }
        body += "trailer << /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(xrefStart)\n%%EOF\n"
        return Data(body.utf8)
    }
}
