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
    static func data(_ url: URL, headers: [String: String] = [:], timeout: Double = 15) async throws -> Data {
        var req = URLRequest(url: url)
        req.timeoutInterval = timeout
        req.setValue("OpenTune/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw HTTPError.badStatus(code) }
        return data
    }

    static func object(_ url: URL, headers: [String: String] = [:]) async throws -> Any {
        let d = try await data(url, headers: headers)
        guard let obj = try? JSONSerialization.jsonObject(with: d) else { throw HTTPError.badPayload }
        return obj
    }

    static func dict(_ url: URL, headers: [String: String] = [:]) async throws -> [String: Any] {
        guard let d = try await object(url, headers: headers) as? [String: Any] else { throw HTTPError.badPayload }
        return d
    }

    /// 比 .urlQueryAllowed 更严格：& ? = + # 全部转义，避免关键词污染查询串
    static let querySafe: CharacterSet = {
        var cs = CharacterSet.urlQueryAllowed
        cs.remove(charactersIn: "&?=+#%")
        return cs
    }()

    static func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: querySafe) ?? s
    }

    static func url(_ s: String) -> URL? { URL(string: s) }
}
