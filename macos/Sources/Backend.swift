import Foundation

struct API: Sendable {
    let base: URL

    func get<T: Decodable>(_ path: String, as type: T.Type = T.self) async throws -> T {
        try await request(path, method: "GET", data: nil, as: type)
    }

    func post<T: Decodable>(_ path: String, as type: T.Type = T.self) async throws -> T {
        try await request(path, method: "POST", data: nil, as: type)
    }

    func send<T: Decodable>(_ path: String, method: String, payload: some Encodable, as type: T.Type = T.self) async throws -> T {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return try await request(path, method: method, data: encoder.encode(payload), as: type)
    }

    private func request<T: Decodable>(_ path: String, method: String, data: Data?, as type: T.Type) async throws -> T {
        var request = URLRequest(url: base.appending(path: "api/v1/" + path))
        request.httpMethod = method
        request.timeoutInterval = 5
        request.httpBody = data
        if data != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (body, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw FormIssue(message: "未收到数据服务响应。") }
        guard (200..<300).contains(http.statusCode) else {
            let error = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
            let detail = error?["detail"]
            let message = (detail as? String) ?? (detail as? [[String: Any]])?.first?["msg"] as? String
            throw FormIssue(message: message?.replacingOccurrences(of: "Value error, ", with: "") ?? "数据服务返回错误（\(http.statusCode)）。")
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: body)
    }
}

@MainActor final class BackendRuntime {
    private var process: Process?
    private var launchFolder: URL?
    private let fileManager = FileManager.default

    func start(database: URL, historyOnly: Bool = false, importFrom: String? = nil) async throws -> API {
        stop()
        guard let resources = Bundle.main.resourceURL else { throw FormIssue(message: "应用缺少资源目录。") }
        let python = resources.appending(path: "Python/bin/python3.12")
        let server = resources.appending(path: "Service")
        guard fileManager.isExecutableFile(atPath: python.path(percentEncoded: false)) else { throw FormIssue(message: "应用缺少内置数据运行时。") }
        let scratch = fileManager.temporaryDirectory.appending(path: "maintenance-" + UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: scratch, withIntermediateDirectories: true)
        launchFolder = scratch
        let ready = scratch.appending(path: "ready")
        let log = scratch.appending(path: "service.log")
        fileManager.createFile(atPath: log.path(percentEncoded: false), contents: nil)
        let output = try FileHandle(forWritingTo: log)
        defer { try? output.close() }
        let child = Process()
        child.executableURL = python
        child.currentDirectoryURL = server
        child.arguments = ["-E", "-B", "-s", "bootstrap.py", "--database", database.path(percentEncoded: false), "--ready-file", ready.path(percentEncoded: false)]
        if historyOnly { child.arguments?.append("--history-only") }
        if let importFrom { child.arguments?.append(contentsOf: ["--import-db", importFrom]) }
        child.standardOutput = output
        child.standardError = output
        try child.run()
        process = child
        for _ in 0..<100 {
            if !child.isRunning {
                let logText = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
                stop()
                throw FormIssue(message: "本地数据服务启动失败。\n" + String(logText.suffix(700)))
            }
            if let port = try? String(contentsOf: ready, encoding: .utf8), let url = URL(string: "http://127.0.0.1:" + port) {
                let api = API(base: url)
                if let _: Equipment = try? await api.get("equipment/" + demoCode) { return api }
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        stop()
        throw FormIssue(message: "本地数据服务未就绪，请重试。")
    }

    func stop() {
        if let process, process.isRunning { process.terminate() }
        process = nil
        if let launchFolder { try? fileManager.removeItem(at: launchFolder) }
        launchFolder = nil
    }
}
