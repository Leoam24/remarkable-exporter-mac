import Foundation

public enum RemarkableError: LocalizedError, Sendable {
    case notConnected
    case timeout
    case invalidResponse
    case httpError(Int)
    case emptyFile
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "La tablette reMarkable n'est pas accessible. Vérifiez le câble USB-C et l'option « Interface web USB »."
        case .timeout:
            return "La tablette met trop de temps à répondre (mise en veille ou document très volumineux)."
        case .invalidResponse:
            return "Réponse inattendue de la tablette reMarkable."
        case .httpError(let code):
            return "Erreur HTTP \(code) renvoyée par la tablette."
        case .emptyFile:
            return "Le fichier PDF généré par la tablette est vide."
        case .cancelled:
            return "Opération annulée."
        }
    }

    /// Returns true when the error indicates the USB connection dropped (e.g. tablet went to sleep or cable unplugged).
    public static func isConnectionLoss(_ error: Error) -> Bool {
        if let rmError = error as? RemarkableError {
            switch rmError {
            case .notConnected, .timeout:
                return true
            default:
                return false
            }
        }
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain else { return false }
        let connectionCodes: Set<Int> = [
            NSURLErrorTimedOut,
            NSURLErrorCannotFindHost,
            NSURLErrorCannotConnectToHost,
            NSURLErrorNetworkConnectionLost,
            NSURLErrorNotConnectedToInternet
        ]
        return connectionCodes.contains(nsError.code)
    }
}

public protocol RemarkableClientProtocol: Sendable {
    func checkConnection() async -> Bool
    func listDocuments(in folderID: String?) async throws -> [RMItem]
    func downloadPDF(documentID: String, to destinationURL: URL) async throws
}

public final class RemarkableAPIClient: RemarkableClientProtocol, @unchecked Sendable {
    public let baseURL: URL
    private let pingSession: URLSession
    private let transferSession: URLSession

    public init(baseURL: URL = URL(string: "http://10.11.99.1")!) {
        self.baseURL = baseURL

        let pingConfig = URLSessionConfiguration.ephemeral
        pingConfig.timeoutIntervalForRequest = 1.8
        pingConfig.timeoutIntervalForResource = 2.5
        pingConfig.waitsForConnectivity = false
        self.pingSession = URLSession(configuration: pingConfig)

        let transferConfig = URLSessionConfiguration.ephemeral
        transferConfig.timeoutIntervalForRequest = 120
        transferConfig.timeoutIntervalForResource = 300
        transferConfig.waitsForConnectivity = false
        self.transferSession = URLSession(configuration: transferConfig)
    }

    public func checkConnection() async -> Bool {
        let url = baseURL.appendingPathComponent("documents/")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        do {
            let (_, response) = try await pingSession.data(for: request)
            guard let http = response as? HTTPURLResponse else { return false }
            return (200..<300).contains(http.statusCode)
        } catch {
            return false
        }
    }

    public func listDocuments(in folderID: String?) async throws -> [RMItem] {
        var url = baseURL.appendingPathComponent("documents")
        if let folderID, !folderID.isEmpty {
            url = url.appendingPathComponent(folderID)
        } else {
            // Preserve trailing slash for root endpoint `/documents/`
            url = URL(string: url.absoluteString + "/") ?? url
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transferSession.data(for: request)
        } catch let error as URLError {
            throw mapURLError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw RemarkableError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw RemarkableError.httpError(http.statusCode)
        }

        do {
            return try JSONDecoder().decode([RMItem].self, from: data)
        } catch {
            throw RemarkableError.invalidResponse
        }
    }

    public func downloadPDF(documentID: String, to destinationURL: URL) async throws {
        let url = baseURL
            .appendingPathComponent("download")
            .appendingPathComponent(documentID)
            .appendingPathComponent("placeholder")

        var request = URLRequest(url: url)
        request.httpMethod = "GET"

        let tempURL: URL
        let response: URLResponse
        do {
            (tempURL, response) = try await transferSession.download(for: request)
        } catch let error as URLError {
            throw mapURLError(error)
        }

        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        guard let http = response as? HTTPURLResponse else {
            throw RemarkableError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw RemarkableError.httpError(http.statusCode)
        }

        let attrs = try FileManager.default.attributesOfItem(atPath: tempURL.path)
        let fileSize = (attrs[.size] as? NSNumber)?.intValue ?? 0
        guard fileSize > 0 else {
            throw RemarkableError.emptyFile
        }

        let parentDir = destinationURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)

        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }
        try FileManager.default.moveItem(at: tempURL, to: destinationURL)
    }

    private func mapURLError(_ error: URLError) -> Error {
        switch error.code {
        case .cancelled:
            return RemarkableError.cancelled
        case .timedOut:
            return RemarkableError.timeout
        case .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet:
            return RemarkableError.notConnected
        default:
            return error
        }
    }
}
