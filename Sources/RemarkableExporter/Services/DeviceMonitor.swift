import Foundation

/// Periodically checks whether the reMarkable USB web interface is reachable.
@MainActor
public final class DeviceMonitor {
    private var pollingTask: Task<Void, Never>?
    private var isPaused = false

    public init() {}

    public func start(
        client: RemarkableClientProtocol,
        intervalSeconds: TimeInterval = 2.0,
        onStatusChange: @escaping @MainActor (Bool) -> Void
    ) {
        stop()
        pollingTask = Task { [weak self] in
            var lastKnownState: Bool?
            while !Task.isCancelled {
                guard let self else { return }
                if !self.isPaused {
                    let connected = await client.checkConnection()
                    if Task.isCancelled { return }
                    if lastKnownState != connected {
                        lastKnownState = connected
                        onStatusChange(connected)
                    }
                }
                let nanos = UInt64(intervalSeconds * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanos)
            }
        }
    }

    public func setPaused(_ paused: Bool) {
        isPaused = paused
    }

    public func stop() {
        pollingTask?.cancel()
        pollingTask = nil
    }
}
