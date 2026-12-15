import Foundation

/// Raw item returned by the reMarkable USB Web Interface (`/documents/`).
public struct RMItem: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let parent: String?
    public let type: String
    public let visibleName: String
    public let modifiedClient: String?
    public let fileType: String?
    public let bookmarked: Bool?
    public let currentPage: Int?

    public var isFolder: Bool {
        type == "CollectionType"
    }

    public init(
        id: String,
        parent: String? = nil,
        type: String,
        visibleName: String,
        modifiedClient: String? = nil,
        fileType: String? = nil,
        bookmarked: Bool? = nil,
        currentPage: Int? = nil
    ) {
        self.id = id
        self.parent = parent
        self.type = type
        self.visibleName = visibleName
        self.modifiedClient = modifiedClient
        self.fileType = fileType
        self.bookmarked = bookmarked
        self.currentPage = currentPage
    }

    private enum CodingKeys: String, CodingKey {
        case id = "ID"
        case parent = "Parent"
        case type = "Type"
        case vissibleName = "VissibleName"
        case visibleName = "VisibleName"
        case modifiedClient = "ModifiedClient"
        case fileType = "fileType"
        case bookmarked = "Bookmarked"
        case currentPage = "CurrentPage"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        parent = try container.decodeIfPresent(String.self, forKey: .parent)
        type = try container.decode(String.self, forKey: .type)
        // reMarkable API historically uses "VissibleName" (double 's'); fallback to "VisibleName" if ever fixed.
        if let name = try container.decodeIfPresent(String.self, forKey: .vissibleName) {
            visibleName = name
        } else {
            visibleName = try container.decodeIfPresent(String.self, forKey: .visibleName) ?? "Sans titre"
        }
        modifiedClient = try container.decodeIfPresent(String.self, forKey: .modifiedClient)
        fileType = try container.decodeIfPresent(String.self, forKey: .fileType)
        bookmarked = try container.decodeIfPresent(Bool.self, forKey: .bookmarked)
        currentPage = try container.decodeIfPresent(Int.self, forKey: .currentPage)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(parent, forKey: .parent)
        try container.encode(type, forKey: .type)
        try container.encode(visibleName, forKey: .vissibleName)
        try container.encodeIfPresent(modifiedClient, forKey: .modifiedClient)
        try container.encodeIfPresent(fileType, forKey: .fileType)
        try container.encodeIfPresent(bookmarked, forKey: .bookmarked)
        try container.encodeIfPresent(currentPage, forKey: .currentPage)
    }
}
