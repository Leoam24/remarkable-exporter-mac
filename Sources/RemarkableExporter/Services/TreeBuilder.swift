import Foundation

public enum TreeBuilder {
    private static let isoFormatterWithFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Recursively fetches the entire folder/document hierarchy from the reMarkable tablet.
    public static func buildTree(using client: RemarkableClientProtocol) async throws -> [RMNode] {
        var visitedFolderIDs = Set<String>()
        return try await fetchChildren(of: nil, using: client, visitedFolderIDs: &visitedFolderIDs)
    }

    private static func fetchChildren(
        of folderID: String?,
        using client: RemarkableClientProtocol,
        visitedFolderIDs: inout Set<String>
    ) async throws -> [RMNode] {
        try Task.checkCancellation()
        let items = try await client.listDocuments(in: folderID)

        var nodes: [RMNode] = []
        nodes.reserveCapacity(items.count)

        for item in items {
            try Task.checkCancellation()
            let modifiedDate = parseDate(item.modifiedClient)

            if item.isFolder {
                guard !visitedFolderIDs.contains(item.id) else {
                    continue
                }
                visitedFolderIDs.insert(item.id)
                let children = try await fetchChildren(
                    of: item.id,
                    using: client,
                    visitedFolderIDs: &visitedFolderIDs
                )
                nodes.append(
                    RMNode(
                        id: item.id,
                        name: item.visibleName,
                        isFolder: true,
                        fileType: nil,
                        modifiedDate: modifiedDate,
                        children: children
                    )
                )
            } else {
                nodes.append(
                    RMNode(
                        id: item.id,
                        name: item.visibleName,
                        isFolder: false,
                        fileType: item.fileType,
                        modifiedDate: modifiedDate,
                        children: nil
                    )
                )
            }
        }

        // Folders first, then documents, sorted alphabetically (localized).
        nodes.sort { lhs, rhs in
            if lhs.isFolder != rhs.isFolder {
                return lhs.isFolder && !rhs.isFolder
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        return nodes
    }

    private static func parseDate(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        return isoFormatterWithFraction.date(from: raw) ?? isoFormatter.date(from: raw)
    }
}
