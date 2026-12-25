import Foundation
import Network

/// A small web server for the players at the table. It carries requests,
/// responses and live streams, and knows nothing about campaigns.
///
/// Everything runs on the main queue, which is plenty for one table and
/// lets replies read the campaign directly.
final class TableServer {
    enum State: Equatable {
        case stopped
        case starting
        case ready(port: UInt16)
        case failed(String)
    }

    enum Reply {
        case response(HTTPResponse)
        /// Keeps the connection open for updates, under a key of your choice.
        case stream(String)
    }

    final class Stream {
        let key: String
        var lastEvent: String?
        fileprivate let connection: NWConnection

        fileprivate init(key: String, connection: NWConnection) {
            self.key = key
            self.connection = connection
        }
    }

    private(set) var state = State.stopped {
        didSet { if state != oldValue { onStateChange(state) } }
    }
    private(set) var streams: [Stream] = []

    var onStateChange: (State) -> Void = { _ in }
    var onStreamsChange: () -> Void = {}

    private let reply: (HTTPRequest) -> Reply
    private var listener: NWListener?
    private var retry: Task<Void, Never>?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    /// Connections that haven't finished asking for something.
    private var pendingRequests: Set<ObjectIdentifier> = []

    private static let maxConnections = 128
    private static let requestTimeout = Duration.seconds(10)

    init(reply: @escaping (HTTPRequest) -> Reply) {
        self.reply = reply
    }

    // MARK: Listening

    /// Uses `port` if it is free, so links keep working after a restart, and
    /// any other port if it isn't.
    func start(port: UInt16) {
        stop()
        state = .starting
        listen(on: NWEndpoint.Port(rawValue: port) ?? .any, triesLeft: 10)
    }

    func stop() {
        retry?.cancel()
        retry = nil
        listener?.cancel()
        listener = nil
        connections.values.forEach { $0.cancel() }
        connections = [:]
        pendingRequests = []
        streams = []
        state = .stopped
        onStreamsChange()
    }

    private func listen(on port: NWEndpoint.Port, triesLeft: Int = 0) {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: parameters, on: port) else {
            state = .failed("Quill couldn't open a connection for players. Check that Wi-Fi is on, then try again.")
            return
        }
        self.listener = listener
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            MainActor.assumeIsolated {
                guard let self, let listener, listener === self.listener else { return }
                self.listenerChanged(to: state, port: port, triesLeft: triesLeft)
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.accept(connection) }
        }
        listener.start(queue: .main)
    }

    private func listenerChanged(to newState: NWListener.State, port: NWEndpoint.Port, triesLeft: Int) {
        switch newState {
        case .ready:
            state = .ready(port: listener?.port?.rawValue ?? port.rawValue)
        case .failed(let error), .waiting(let error):
            listener?.cancel()
            listener = nil
            guard case .posix(.EADDRINUSE) = error, port != .any else {
                state = .failed("Players can't connect right now. Check that Wi-Fi is on, then try again.")
                return
            }
            guard triesLeft > 0 else { return listen(on: .any) }
            // Often it is the session that just ended, still closing.
            retry = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(100))
                if !Task.isCancelled { self?.listen(on: port, triesLeft: triesLeft - 1) }
            }
        default:
            break
        }
    }

    // MARK: Connections

    private func accept(_ connection: NWConnection) {
        guard connections.count < Self.maxConnections else { return connection.cancel() }
        let id = ObjectIdentifier(connection)
        connections[id] = connection
        pendingRequests.insert(id)
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .failed, .cancelled: self?.forget(id)
                default: break
                }
            }
        }
        connection.start(queue: .main)
        read(from: connection, buffer: Data())

        // Drop anything that connects but never finishes asking.
        Task { [weak self, weak connection] in
            try? await Task.sleep(for: Self.requestTimeout)
            if self?.pendingRequests.contains(id) == true { connection?.cancel() }
        }
    }

    private func forget(_ id: ObjectIdentifier) {
        connections[id] = nil
        pendingRequests.remove(id)
        let remaining = streams.filter { ObjectIdentifier($0.connection) != id }
        guard remaining.count != streams.count else { return }
        streams = remaining
        onStreamsChange()
    }

    private func read(from connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: HTTPRequest.maxSize) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self else { return connection.cancel() }
                let received = buffer + (data ?? Data())
                switch HTTPRequest.parse(received) {
                case .request(let request):
                    self.pendingRequests.remove(ObjectIdentifier(connection))
                    self.answer(request, on: connection)
                case .incomplete where !isComplete && error == nil:
                    self.read(from: connection, buffer: received)
                case .incomplete:
                    connection.cancel()
                case .malformed:
                    self.finish(connection, with: HTTPResponse(status: 400))
                }
            }
        }
    }

    private func answer(_ request: HTTPRequest, on connection: NWConnection) {
        switch reply(request) {
        case .response(let response):
            finish(connection, with: response)
        case .stream(let key):
            write(HTTPResponse.eventStreamHead, to: connection)
            streams.append(Stream(key: key, connection: connection))
            watchForClose(connection)
            onStreamsChange()
        }
    }

    private func finish(_ connection: NWConnection, with response: HTTPResponse) {
        connection.send(content: response.encoded(), contentContext: .finalMessage, isComplete: true,
                        completion: .contentProcessed { _ in connection.cancel() })
    }

    private func write(_ data: Data, to connection: NWConnection) {
        connection.send(content: data, completion: .contentProcessed { error in
            if error != nil { connection.cancel() }
        })
    }

    /// A browser sends nothing more on a stream, so the next thing to arrive
    /// is the close.
    private func watchForClose(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { [weak self] _, _, isComplete, error in
            MainActor.assumeIsolated {
                if isComplete || error != nil { connection.cancel() } else { self?.watchForClose(connection) }
            }
        }
    }

    // MARK: Streams

    /// Sends an event unless this stream already has it. Returns whether
    /// anything was sent.
    @discardableResult
    func send(_ event: String, to stream: Stream) -> Bool {
        guard stream.lastEvent != event else { return false }
        stream.lastEvent = event
        write(Data(event.utf8), to: stream.connection)
        return true
    }

    /// A comment that browsers ignore. It shows up streams that have died.
    func keepAlive(_ stream: Stream) {
        write(Data(":\n\n".utf8), to: stream.connection)
    }

    func close(_ stream: Stream, with event: String) {
        let connection = stream.connection
        connection.send(content: Data(event.utf8), contentContext: .finalMessage, isComplete: true,
                        completion: .contentProcessed { _ in connection.cancel() })
    }
}
