import Foundation
import Network

/// Listen-only client for the Drobo NAS status feed ("NASd", TCP 5000).
///
/// Wire format, observed on a Drobo 5N2 running firmware 4.3.1:
///   bytes 0..7   "DRINASD\0"
///   bytes 8..11  01 01 00 00
///   bytes 12..15 payload length, big-endian
///   payload      UTF-8 XML, root <ESATMUpdate>
/// The Drobo pushes one message immediately on connect and another roughly
/// every 30 seconds on the same connection. Nothing is ever written to the
/// socket: this client cannot change anything on the Drobo.
final class NASDClient {
    enum Event {
        case connecting
        case connected
        case message(Data)
        case disconnected(String)
    }

    static let port: NWEndpoint.Port = 5000
    static let magic = Data("DRINASD".utf8)
    private static let headerLength = 16
    private static let maxPayload = 4 * 1024 * 1024

    /// If no update arrives within this window the connection is considered dead.
    private let silenceTimeout: TimeInterval = 95

    private let host: String
    private let queue = DispatchQueue(label: "com.nms3.kdrobo.nasd")
    private let onEvent: (Event) -> Void

    private var connection: NWConnection?
    private var buffer = Data()
    private var watchdog: DispatchSourceTimer?
    private var reconnectDelay: TimeInterval = 2
    private var stopped = false

    init(host: String, onEvent: @escaping (Event) -> Void) {
        self.host = host
        self.onEvent = onEvent
    }

    func start() {
        queue.async { [self] in
            stopped = false
            connect()
        }
    }

    func stop() {
        queue.async { [self] in
            stopped = true
            teardown()
        }
    }

    // MARK: - Connection lifecycle

    private func connect() {
        guard !stopped else { return }
        teardown()
        emit(.connecting)

        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 10
        tcp.enableKeepalive = true
        let params = NWParameters(tls: nil, tcp: tcp)
        let conn = NWConnection(host: NWEndpoint.Host(host), port: Self.port, using: params)
        connection = conn

        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self, let conn, conn === self.connection else { return }
            switch state {
            case .ready:
                self.reconnectDelay = 2
                self.emit(.connected)
                self.armWatchdog()
                self.receive(on: conn)
            case .waiting(let error):
                self.fail("Can't reach \(self.host) (\(error.localizedDescription))")
            case .failed(let error):
                self.fail("Connection failed (\(error.localizedDescription))")
            default:
                break
            }
        }
        conn.start(queue: queue)
    }

    private func receive(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self, weak conn] data, _, isComplete, error in
            guard let self, let conn, conn === self.connection else { return }
            if let data, !data.isEmpty {
                self.buffer.append(data)
                if !self.drainFrames() { return }
            }
            if let error {
                self.fail("Connection lost (\(error.localizedDescription))")
            } else if isComplete {
                self.fail("Drobo closed the connection")
            } else {
                self.receive(on: conn)
            }
        }
    }

    /// Pulls every complete frame out of the buffer. Returns false after a protocol error.
    private func drainFrames() -> Bool {
        while buffer.count >= Self.headerLength {
            let start = buffer.startIndex
            guard buffer.prefix(Self.magic.count) == Self.magic else {
                fail("Unexpected data from port 5000 (is this a Drobo NAS?)")
                return false
            }
            let lengthBytes = buffer[(start + 12)..<(start + 16)]
            let length = lengthBytes.reduce(0) { ($0 << 8) | Int($1) }
            guard length > 0, length <= Self.maxPayload else {
                fail("Malformed status frame (length \(length))")
                return false
            }
            guard buffer.count >= Self.headerLength + length else { break }
            let payload = buffer.subdata(in: (start + Self.headerLength)..<(start + Self.headerLength + length))
            buffer.removeSubrange(start..<(start + Self.headerLength + length))
            armWatchdog()
            emit(.message(payload))
        }
        return true
    }

    private func fail(_ reason: String) {
        guard !stopped else { return }
        teardown()
        emit(.disconnected(reason))
        let delay = reconnectDelay
        reconnectDelay = min(reconnectDelay * 2, 60)
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.stopped, self.connection == nil else { return }
            self.connect()
        }
    }

    private func armWatchdog() {
        watchdog?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + silenceTimeout)
        timer.setEventHandler { [weak self] in
            self?.fail("No update from the Drobo in \(Int(self?.silenceTimeout ?? 0)) seconds")
        }
        timer.resume()
        watchdog = timer
    }

    private func teardown() {
        watchdog?.cancel()
        watchdog = nil
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        buffer.removeAll()
    }

    private func emit(_ event: Event) {
        let handler = onEvent
        DispatchQueue.main.async { handler(event) }
    }
}
