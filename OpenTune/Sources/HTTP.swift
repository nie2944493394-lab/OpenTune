import Foundation

enum HTTPError: Error, LocalizedError {
    case badStatus(Int)
    case badPayload

    var errorDescription: String? {
        switch self {
        case .badStatus(let c): return "HTTP " + String(c)
        case .badPayload: return "响应解析失败"
        }
    }
}

enum HTTP {
    /// 全局共享会话：连接复用 + 磁盘缓存（封面 / 元数据）
    static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 25
        cfg.httpMaximumConnectionsPerHost = 6
        cfg.urlCache = URLCache(memoryCapacity: 24 * 1024 * 1024,
                                diskCapacity: 256 * 1024 * 1024,
                                diskPath: "opentune")
        cfg.requestCachePolicy = .useProtocolCachePolicy
        return URLSession(configuration: cfg)
    }()

    static let querySafe: CharacterSet = {
        var cs = CharacterSet.urlQueryAllowed
        cs.remove(charactersIn: "&?=+#%")
        return cs
    }()

    static func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: querySafe) ?? s
    }

    static func url(_ s: String) -> URL? { URL(string: s) }

    static func data(_ url: URL,
                     headers: [String: String] = [:],
                     timeout: Double = 10) async throws -> Data {
        var req = URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: timeout)
        req.setValue("OpenTune/1.2 (iOS)", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw HTTPError.badStatus(code) }
        return data
    }

    static func object(_ url: URL,
                       headers: [String: String] = [:],
                       timeout: Double = 10) async throws -> Any {
        let d = try await data(url, headers: headers, timeout: timeout)
        guard let obj = try? JSONSerialization.jsonObject(with: d) else { throw HTTPError.badPayload }
        return obj
    }

    static func dict(_ url: URL,
                     headers: [String: String] = [:],
                     timeout: Double = 10) async throws -> [String: Any] {
        guard let d = try await object(url, headers: headers, timeout: timeout) as? [String: Any] else {
            throw HTTPError.badPayload
        }
        return d
    }
}
