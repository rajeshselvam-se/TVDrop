import Foundation
import Network
import Security

/// Native `Network.framework` mutual-TLS 1.3 client for `_adb-tls-connect._tcp`.
public actor ADBConnectionClient {
    public enum State: String, Sendable, Equatable {
        case disconnected
        case connecting
        case connected
        case failed
    }

    private var connection: NWConnection?
    private var nextLocalStreamID: UInt32 = 1
    public private(set) var state: State = .disconnected
    public private(set) var deviceBanner: String?

    public init() {}

    /// Connects to an already-paired Android TV over mutual TLS 1.3 and completes the ADB `CNXN` handshake.
    public func connect(
        ipAddress: String,
        port: Int,
        identity: SecIdentity,
        timeout: TimeInterval = 10
    ) async throws {
        let trimmedIP = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedIP.isEmpty, IPv4Address(trimmedIP) != nil || IPv6Address(trimmedIP) != nil else {
            throw ADBError.invalidIPAddress(ipAddress)
        }
        guard (1...65535).contains(port), let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            throw ADBError.invalidPort(port)
        }

        await disconnect()
        state = .connecting

        let tlsOptions = NWProtocolTLS.Options()
        sec_protocol_options_set_min_tls_protocol_version(tlsOptions.securityProtocolOptions, .TLSv13)
        if let secIdentity = sec_identity_create(identity) {
            sec_protocol_options_set_local_identity(tlsOptions.securityProtocolOptions, secIdentity)
        }

        let parameters = NWParameters(tls: tlsOptions, tcp: NWProtocolTCP.Options())
        let conn = NWConnection(host: NWEndpoint.Host(trimmedIP), port: nwPort, using: parameters)
        self.connection = conn

        do {
            try await waitUntilReady(conn, timeout: timeout)
            try await sendMessage(ADBMessage.connect(), on: conn)

            let response = try await receiveMessage(on: conn)
            guard response.command == .cnxn else {
                if response.command == .auth {
                    throw ADBError.authenticationRejected
                }
                throw ADBError.unexpectedCommand(expected: "CNXN", actual: response.command.displayName)
            }

            deviceBanner = String(data: response.data, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            state = .connected
        } catch {
            state = .failed
            conn.cancel()
            self.connection = nil
            throw error
        }
    }

    /// Opens an ADB service stream (e.g., `"shell:getprop ro.build.version.release"`), collects output, and closes cleanly.
    public func runServiceRequest(_ service: String) async throws -> String {
        guard state == .connected, let conn = connection else {
            throw ADBError.notConnected
        }

        let localID = nextLocalStreamID
        nextLocalStreamID &+= 1
        if nextLocalStreamID == 0 { nextLocalStreamID = 1 }

        try await sendMessage(ADBMessage.open(localID: localID, service: service), on: conn)

        var output = Data()
        var remoteID: UInt32?

        while true {
            let msg = try await receiveMessage(on: conn)
            switch msg.command {
            case .okay:
                if remoteID == nil {
                    remoteID = msg.arg0
                }
            case .wrte:
                let rID = remoteID ?? msg.arg0
                remoteID = rID
                output.append(msg.data)
                try await sendMessage(ADBMessage.okay(localID: localID, remoteID: rID), on: conn)
            case .clse:
                let rID = remoteID ?? msg.arg0
                try? await sendMessage(ADBMessage.close(localID: localID, remoteID: rID), on: conn)
                return String(data: output, encoding: .utf8) ?? ""
            default:
                throw ADBError.unexpectedCommand(expected: "OKAY/WRTE/CLSE", actual: msg.command.displayName)
            }
        }
    }

    /// Gracefully closes the active `NWConnection`.
    public func disconnect() async {
        connection?.cancel()
        connection = nil
        deviceBanner = nil
        state = .disconnected
    }

    // MARK: - Private Network.framework Helpers

    private func waitUntilReady(_ conn: NWConnection, timeout: TimeInterval) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            final class ResumeGuard: @unchecked Sendable {
                private let lock = NSLock()
                private var resumed = false
                func claim() -> Bool {
                    lock.lock()
                    defer { lock.unlock() }
                    guard !resumed else { return false }
                    resumed = true
                    return true
                }
            }

            let guardFlag = ResumeGuard()
            let queue = DispatchQueue(label: "com.tvdrop.adb.connection")

            conn.stateUpdateHandler = { newState in
                switch newState {
                case .ready:
                    if guardFlag.claim() { continuation.resume() }
                case .failed(let error):
                    if guardFlag.claim() { continuation.resume(throwing: ADBError.connectionFailed(error.localizedDescription)) }
                case .cancelled:
                    if guardFlag.claim() { continuation.resume(throwing: ADBError.cancelled) }
                default:
                    break
                }
            }

            queue.asyncAfter(deadline: .now() + timeout) {
                if guardFlag.claim() {
                    conn.cancel()
                    continuation.resume(throwing: ADBError.connectionTimedOut)
                }
            }

            conn.start(queue: queue)
        }
    }

    private func sendMessage(_ message: ADBMessage, on conn: NWConnection) async throws {
        let encoded = try message.encode()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            conn.send(content: encoded, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(throwing: ADBError.connectionFailed(error.localizedDescription))
                } else {
                    continuation.resume()
                }
            })
        }
    }

    private func receiveMessage(on conn: NWConnection) async throws -> ADBMessage {
        let headerData = try await receiveExact(length: ADBProtocolConstants.headerSize, on: conn)
        let header = try ADBMessage.decodeHeader(from: headerData)
        let payload = header.dataLength > 0
            ? try await receiveExact(length: header.dataLength, on: conn)
            : Data()
        return ADBMessage(command: header.command, arg0: header.arg0, arg1: header.arg1, data: payload)
    }

    private func receiveExact(length: Int, on conn: NWConnection) async throws -> Data {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            conn.receive(minimumIncompleteLength: length, maximumLength: length) { data, _, isComplete, error in
                if let error {
                    continuation.resume(throwing: ADBError.connectionFailed(error.localizedDescription))
                    return
                }
                guard let data, data.count == length else {
                    continuation.resume(throwing: isComplete ? ADBError.streamClosed : ADBError.malformedPacket("Incomplete read."))
                    return
                }
                continuation.resume(returning: data)
            }
        }
    }
}
