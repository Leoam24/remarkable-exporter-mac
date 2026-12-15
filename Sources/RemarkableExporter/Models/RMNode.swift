import Foundation

/// Tree representation of a reMarkable folder or document for SwiftUI `List(..., children:)`.
public final class RMNode: Identifiable, Hashable, @unchecked Sendable {
    public let id: String
    public let name: String
    public let isFolder: Bool
    public let fileType: String?
    public let modifiedDate: Date?
    /// `nil` for documents; array (possibly empty) for folders.
    public let children: [RMNode]?

    public init(
        id: String,
        name: String,
        isFolder: Bool,
        fileType: String? = nil,
        modifiedDate: Date? = nil,
        children: [RMNode]? = nil
    ) {
        self.id = id
        self.name = name
        self.isFolder = isFolder
        self.fileType = fileType
        self.modifiedDate = modifiedDate
        self.children = children
    }

    public static func == (lhs: RMNode, rhs: RMNode) -> Bool {
        lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    /// Recursively returns all document IDs under this node (or `[id]` if this node is a document).
    public var allDocumentIDs: [String] {
        if !isFolder {
            return [id]
        }
        return (children ?? []).flatMap(\.allDocumentIDs)
    }

    /// Recursively counts documents inside this node.
    public var documentCount: Int {
        if !isFolder { return 1 }
        return (children ?? []).reduce(0) { $0 + $1.documentCount }
    }
}
