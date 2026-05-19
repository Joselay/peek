import Foundation

public enum AppServerError: Error, LocalizedError, Equatable {
    case launchFailed(String)
    case outputClosed
    case timeout
    case invalidResponse
    case rpcError(message: String, code: Int)

    public var errorDescription: String? {
        switch self {
        case .launchFailed(let message):
            "Could not start codex app-server: \(message)"
        case .outputClosed:
            "codex app-server closed its output"
        case .timeout:
            "Timed out while reading Codex usage"
        case .invalidResponse:
            "Codex app-server returned an invalid response"
        case .rpcError(let message, let code):
            "\(message) (\(code))"
        }
    }
}

public final class AppServerClient: @unchecked Sendable {
    private let codexBinary: String
    private let lock = NSLock()
    private var connection: AppServerConnection?

    public init(codexBinary: String? = ProcessInfo.processInfo.environment["PEEK_CODEX_BIN"]) {
        self.codexBinary = codexBinary?.isEmpty == false ? codexBinary! : "codex"
    }

    public func start(
        onSnapshot: @escaping @Sendable (UsageSnapshot) -> Void,
        onError: @escaping @Sendable (Error) -> Void
    ) throws {
        lock.lock()
        if connection != nil {
            lock.unlock()
            return
        }
        let connection = AppServerConnection(
            codexBinary: codexBinary,
            onSnapshot: onSnapshot,
            onError: onError
        )
        self.connection = connection
        lock.unlock()

        do {
            try connection.start()
        } catch {
            lock.lock()
            if self.connection === connection {
                self.connection = nil
            }
            lock.unlock()
            throw error
        }
    }

    public func refresh() throws {
        lock.lock()
        let connection = connection
        lock.unlock()

        guard let connection else {
            throw AppServerError.outputClosed
        }

        try connection.requestRateLimits()
    }

    public func stop() {
        lock.lock()
        let connection = connection
        self.connection = nil
        lock.unlock()

        connection?.stop()
    }
}

private final class AppServerConnection: @unchecked Sendable {
    private let codexBinary: String
    private let onSnapshot: @Sendable (UsageSnapshot) -> Void
    private let onError: @Sendable (Error) -> Void
    private let lock = NSLock()
    private var process: Process?
    private var writer: FileHandle?
    private var nextID = 1
    private var pendingResponses: [Int: @Sendable (Result<Data, Error>) -> Void] = [:]
    private var latestSnapshot: UsageSnapshot?
    private var stopped = false

    init(
        codexBinary: String,
        onSnapshot: @escaping @Sendable (UsageSnapshot) -> Void,
        onError: @escaping @Sendable (Error) -> Void
    ) {
        self.codexBinary = codexBinary
        self.onSnapshot = onSnapshot
        self.onError = onError
    }

    func start() throws {
        let stdin = Pipe()
        let stdout = Pipe()

        let process = Process()
        if codexBinary.contains("/") {
            process.executableURL = URL(fileURLWithPath: codexBinary)
            process.arguments = ["app-server", "--listen", "stdio://"]
        } else {
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = [codexBinary, "app-server", "--listen", "stdio://"]
        }
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            throw AppServerError.launchFailed(error.localizedDescription)
        }

        lock.lock()
        self.process = process
        writer = stdin.fileHandleForWriting
        lock.unlock()

        let reader = LineEnvelopeReader(fileHandle: stdout.fileHandleForReading)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.readLoop(reader: reader)
        }

        try sendRequest(
            method: "initialize",
            params: [
                "clientInfo": [
                    "name": "peek",
                    "title": "Peek",
                    "version": "0.1.0"
                ],
                "capabilities": [:]
            ]
        ) { [weak self] result in
            guard let self else {
                return
            }
            switch result {
            case .success:
                do {
                    try self.sendNotification(method: "initialized", params: [:])
                    try self.requestRateLimits()
                } catch {
                    self.onError(error)
                }
            case .failure(let error):
                self.onError(error)
            }
        }
    }

    func requestRateLimits() throws {
        try sendRequest(
            method: "account/rateLimits/read",
            params: [:]
        ) { [weak self] result in
            guard let self else {
                return
            }
            do {
                let resultData = try result.get()
                let rateLimits = try JSONDecoder().decode(RateLimitsResult.self, from: resultData)
                self.publishSnapshot(from: rateLimits)
            } catch {
                self.onError(error)
            }
        }
    }

    func stop() {
        lock.lock()
        stopped = true
        let runningProcess = process
        process = nil
        let writer = writer
        self.writer = nil
        pendingResponses.removeAll()
        lock.unlock()

        _ = try? writer?.close()

        guard let runningProcess else {
            return
        }

        if runningProcess.isRunning {
            runningProcess.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
                if runningProcess.isRunning {
                    runningProcess.interrupt()
                }
            }
        }
        runningProcess.waitUntilExit()
    }

    private func readLoop(reader: LineEnvelopeReader) {
        do {
            while true {
                let envelope = try reader.nextEnvelope()
                if let id = envelope.id {
                    handleResponse(id: id, result: envelope.result, error: envelope.error)
                    continue
                }

                if envelope.method == "account/rateLimits/updated", let params = envelope.params {
                    let update = try JSONDecoder().decode(RateLimitsUpdate.self, from: params)
                    publishSnapshot(from: update)
                }
            }
        } catch {
            if !isStopped {
                onError(error)
            }
        }
    }

    private var isStopped: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }

    private func handleResponse(id: Int, result: Data?, error: RPCError?) {
        lock.lock()
        let completion = pendingResponses.removeValue(forKey: id)
        lock.unlock()

        guard let completion else {
            return
        }

        if let error {
            completion(.failure(AppServerError.rpcError(message: error.message, code: error.code)))
            return
        }

        guard let result else {
            completion(.failure(AppServerError.invalidResponse))
            return
        }

        completion(.success(result))
    }

    private func failPendingResponse(id: Int, error: Error) {
        lock.lock()
        let completion = pendingResponses.removeValue(forKey: id)
        lock.unlock()

        completion?(.failure(error))
    }

    private func sendRequest(
        method: String,
        params: [String: Any],
        completion: @escaping @Sendable (Result<Data, Error>) -> Void
    ) throws {
        let id: Int
        lock.lock()
        guard let writer, !stopped else {
            lock.unlock()
            throw AppServerError.outputClosed
        }
        id = nextID
        nextID += 1
        pendingResponses[id] = completion
        lock.unlock()

        do {
            try writeJSONObject([
                "id": id,
                "method": method,
                "params": params
            ], to: writer)
        } catch {
            lock.lock()
            pendingResponses.removeValue(forKey: id)
            lock.unlock()
            throw error
        }

        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 8) { [weak self] in
            self?.failPendingResponse(id: id, error: AppServerError.timeout)
        }
    }

    private func sendNotification(method: String, params: [String: Any]) throws {
        lock.lock()
        guard let writer, !stopped else {
            lock.unlock()
            throw AppServerError.outputClosed
        }
        lock.unlock()

        try writeJSONObject([
            "method": method,
            "params": params
        ], to: writer)
    }

    private func writeJSONObject(_ object: [String: Any], to writer: FileHandle) throws {
        var data = try JSONSerialization.data(withJSONObject: object)
        data.append(0x0A)
        try writer.write(contentsOf: data)
    }

    private func publishSnapshot(from result: RateLimitsResult) {
        let snapshot = makeSnapshot(primary: result.rateLimits, limitsByID: result.rateLimitsByLimitId)
        lock.lock()
        latestSnapshot = snapshot
        lock.unlock()

        onSnapshot(snapshot)
    }

    private func publishSnapshot(from update: RateLimitsUpdate) {
        lock.lock()
        let previous = latestSnapshot
        lock.unlock()

        let primary = mergeLimit(previous?.primary, with: update.rateLimits)
        let snapshot = makeSnapshot(primary: primary, limitsByID: update.rateLimitsByLimitId, previous: previous)
        lock.lock()
        latestSnapshot = snapshot
        lock.unlock()

        onSnapshot(snapshot)
    }

    private func makeSnapshot(
        primary: UsageLimit,
        limitsByID: [String: UsageLimit]?,
        previous: UsageSnapshot? = nil
    ) -> UsageSnapshot {
        let limits: [UsageLimit]
        if let limitsByID {
            limits = sortedVisibleLimits(Array(limitsByID.values))
        } else if let previous {
            limits = sortedVisibleLimits(mergeLimits(previous.limits, with: primary))
        } else {
            limits = sortedVisibleLimits([primary])
        }

        return UsageSnapshot(
            fetchedAt: Date(),
            primary: primary,
            limits: limits
        )
    }

    private func sortedVisibleLimits(_ limits: [UsageLimit]) -> [UsageLimit] {
        limits
            .filter { !$0.isSparkLimit }
            .sorted { ($0.limitId ?? "") < ($1.limitId ?? "") }
    }

    private func mergeLimits(_ limits: [UsageLimit], with updatedPrimary: UsageLimit) -> [UsageLimit] {
        guard let updatedID = updatedPrimary.limitId else {
            return limits.isEmpty ? [updatedPrimary] : limits
        }

        var didReplace = false
        let merged = limits.map { limit in
            guard limit.limitId == updatedID else {
                return limit
            }
            didReplace = true
            return mergeLimit(limit, with: updatedPrimary)
        }

        return didReplace ? merged : merged + [updatedPrimary]
    }

    private func mergeLimit(_ previous: UsageLimit?, with update: UsageLimit) -> UsageLimit {
        UsageLimit(
            limitId: update.limitId ?? previous?.limitId,
            limitName: update.limitName ?? previous?.limitName,
            primary: mergeBucket(previous?.primary, with: update.primary),
            secondary: update.secondary ?? previous?.secondary,
            credits: update.credits ?? previous?.credits,
            planType: update.planType ?? previous?.planType,
            rateLimitReachedType: update.rateLimitReachedType ?? previous?.rateLimitReachedType
        )
    }

    private func mergeBucket(_ previous: UsageBucket?, with update: UsageBucket?) -> UsageBucket? {
        guard let update else {
            return previous
        }

        return UsageBucket(
            usedPercent: update.usedPercent,
            windowDurationMins: update.windowDurationMins ?? previous?.windowDurationMins,
            resetsAt: update.resetsAt ?? previous?.resetsAt
        )
    }
}

private final class LineEnvelopeReader: @unchecked Sendable {
    private let fileHandle: FileHandle
    private var buffer = Data()

    init(fileHandle: FileHandle) {
        self.fileHandle = fileHandle
    }

    func nextEnvelope() throws -> RPCEnvelope {
        while true {
            if let line = nextBufferedLine() {
                if let envelope = try parseEnvelope(line) {
                    return envelope
                }
            }

            let chunk = fileHandle.availableData
            guard !chunk.isEmpty else {
                throw AppServerError.outputClosed
            }
            buffer.append(chunk)
        }
    }

    private func nextBufferedLine() -> Data? {
        guard let newlineIndex = buffer.firstIndex(of: 0x0A) else {
            return nil
        }
        let line = buffer[..<newlineIndex]
        buffer.removeSubrange(...newlineIndex)
        return Data(line)
    }

    private func parseEnvelope(_ line: Data) throws -> RPCEnvelope? {
        guard !line.isEmpty else {
            return nil
        }
        guard let object = try JSONSerialization.jsonObject(with: line) as? [String: Any] else {
            return nil
        }

        let id: Int?
        switch object["id"] {
        case let value as Int:
            id = value
        case let value as Double:
            id = Int(value)
        case let value as String:
            id = Int(value)
        default:
            id = nil
        }

        var resultData: Data?
        if let result = object["result"] {
            resultData = try JSONSerialization.data(withJSONObject: result)
        }

        var paramsData: Data?
        if let params = object["params"] {
            paramsData = try JSONSerialization.data(withJSONObject: params)
        }

        var rpcError: RPCError?
        if let errorObject = object["error"] as? [String: Any] {
            rpcError = RPCError(
                code: errorObject["code"] as? Int ?? 0,
                message: errorObject["message"] as? String ?? "Unknown app-server error"
            )
        }

        return RPCEnvelope(
            id: id,
            method: object["method"] as? String,
            params: paramsData,
            result: resultData,
            error: rpcError
        )
    }
}

private struct RPCEnvelope {
    let id: Int?
    let method: String?
    let params: Data?
    let result: Data?
    let error: RPCError?
}

private struct RPCError {
    let code: Int
    let message: String
}

private struct RateLimitsResult: Decodable {
    let rateLimits: UsageLimit
    let rateLimitsByLimitId: [String: UsageLimit]?
}

private struct RateLimitsUpdate: Decodable {
    let rateLimits: UsageLimit
    let rateLimitsByLimitId: [String: UsageLimit]?
}
