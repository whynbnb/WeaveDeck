import Foundation

/// Gitea / Forgejo API v1 client (compatible endpoints).
enum GiteaClient {
    struct CreatedRepo: Equatable {
        let name: String
        let fullName: String
        let htmlURL: String
        let cloneURL: String
        let sshURL: String
        let privateRepo: Bool
    }

    struct UserInfo: Equatable {
        let login: String
        let fullName: String?
    }

    struct RemoteRepoStatus: Equatable {
        let fullName: String
        let privateRepo: Bool
        let empty: Bool
        let defaultBranch: String?
        let htmlURL: String?
        let cloneURL: String?
        let updatedAt: String?
    }

    static func testConnection(host: GitHost, token: String) async throws -> UserInfo {
        let data = try await request(
            host: host,
            token: token,
            method: "GET",
            path: "/api/v1/user",
            body: nil
        )
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let login = root["login"] as? String
        else {
            throw APIError.invalidResponse
        }
        return UserInfo(login: login, fullName: root["full_name"] as? String)
    }

    /// Fetch remote repo status: `GET /api/v1/repos/{owner}/{repo}`.
    static func getRepository(
        host: GitHost,
        token: String,
        owner: String,
        repo: String
    ) async throws -> RemoteRepoStatus {
        let o = owner.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? owner
        let r = repo.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? repo
        let data = try await request(
            host: host,
            token: token,
            method: "GET",
            path: "/api/v1/repos/\(o)/\(r)",
            body: nil
        )
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let fullName = root["full_name"] as? String
        else { throw APIError.invalidResponse }

        return RemoteRepoStatus(
            fullName: fullName,
            privateRepo: (root["private"] as? Bool) ?? false,
            empty: (root["empty"] as? Bool) ?? false,
            defaultBranch: root["default_branch"] as? String,
            htmlURL: root["html_url"] as? String,
            cloneURL: root["clone_url"] as? String,
            updatedAt: root["updated_at"] as? String
        )
    }

    /// Create a repository under the token user, or under `owner` (user/org) when set.
    static func createRepository(
        host: GitHost,
        token: String,
        name: String,
        owner: String?,
        isPrivate: Bool,
        description: String = "",
        autoInit: Bool = false
    ) async throws -> CreatedRepo {
        let repoName = sanitizeRepoName(name)
        guard !repoName.isEmpty else { throw APIError.invalidName }

        let ownerTrimmed = owner?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        var body: [String: Any] = [
            "name": repoName,
            "private": isPrivate,
            "auto_init": autoInit
        ]
        if !description.isEmpty {
            body["description"] = description
        }

        // Current user: /user/repos. Organization: /orgs/{org}/repos.
        if ownerTrimmed.isEmpty {
            let data = try await request(
                host: host,
                token: token,
                method: "POST",
                path: "/api/v1/user/repos",
                body: body
            )
            return try parseCreatedRepo(data)
        }

        // Prefer org create; if not an org (404), fall back to token user's repos
        // (owner field is then only a label preference — true cross-user needs admin API).
        do {
            let data = try await request(
                host: host,
                token: token,
                method: "POST",
                path: "/api/v1/orgs/\(ownerTrimmed)/repos",
                body: body
            )
            return try parseCreatedRepo(data)
        } catch APIError.httpStatus(let code, _) where code == 404 || code == 403 {
            let data = try await request(
                host: host,
                token: token,
                method: "POST",
                path: "/api/v1/user/repos",
                body: body
            )
            return try parseCreatedRepo(data)
        }
    }

    // MARK: - HTTP

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        config.waitsForConnectivity = false
        config.allowsCellularAccess = true
        config.allowsExpensiveNetworkAccess = true
        config.allowsConstrainedNetworkAccess = true
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    private static func absoluteURL(host: GitHost, path: String) throws -> URL {
        let base = GitHost.normalizeBaseURL(host.baseURL)
        guard !base.isEmpty else { throw APIError.invalidURL }
        let p = path.hasPrefix("/") ? path : "/" + path
        // Prefer string concat — `URL(relativeTo:)` is flaky with IP:port bases.
        guard let url = URL(string: base + p) else { throw APIError.invalidURL }
        return url
    }

    private static func request(
        host: GitHost,
        token: String,
        method: String,
        path: String,
        body: [String: Any]?
    ) async throws -> Data {
        let url = try absoluteURL(host: host, path: path)
        var bodyData: Data?
        if let body {
            bodyData = try JSONSerialization.data(withJSONObject: body)
        }

        // 1) URLSession
        do {
            return try await requestURLSession(
                url: url,
                method: method,
                token: token,
                body: bodyData
            )
        } catch let error as APIError {
            // 2) curl fallback for LAN/ATS false "offline" (-1009) when shell can reach the host.
            if case .transport(let urlError) = error,
               [.notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost,
                .timedOut, .dnsLookupFailed].contains(urlError.code)
            {
                if let data = try? requestViaCurl(
                    url: url,
                    method: method,
                    token: token,
                    body: bodyData
                ) {
                    return data
                }
            }
            throw error
        }
    }

    private static func requestURLSession(
        url: URL,
        method: String,
        token: String,
        body: Data?
    ) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue("token \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = body
        }

        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
            guard (200..<300).contains(http.statusCode) else {
                let message = String(data: data, encoding: .utf8) ?? ""
                throw APIError.httpStatus(http.statusCode, message)
            }
            return data
        } catch let error as APIError {
            throw error
        } catch let urlError as URLError {
            throw APIError.transport(urlError)
        } catch {
            throw APIError.transportMessage(error.localizedDescription)
        }
    }

    /// Fallback when URLSession reports offline on reachable LAN hosts (common on recent macOS).
    private static func requestViaCurl(
        url: URL,
        method: String,
        token: String,
        body: Data?
    ) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        var args = [
            "-sS",
            "-X", method,
            "-H", "Authorization: token \(token)",
            "-H", "Accept: application/json",
            "--connect-timeout", "8",
            "--max-time", "25",
            "-w", "\n%{http_code}"
        ]
        if body != nil {
            args += ["-H", "Content-Type: application/json", "--data-binary", "@-"]
        }
        args.append(url.absoluteString)
        process.arguments = args

        let stdin = Pipe()
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardInput = body == nil ? FileHandle.nullDevice : stdin
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        if let body {
            stdin.fileHandleForWriting.write(body)
            try? stdin.fileHandleForWriting.close()
        }
        process.waitUntilExit()

        let out = stdout.fileHandleForReading.readDataToEndOfFile()
        let err = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        guard process.terminationStatus == 0, let text = String(data: out, encoding: .utf8) else {
            throw APIError.transportMessage(
                err.isEmpty ? "curl failed for \(url.absoluteString)" : err
            )
        }

        // Last line is HTTP status from -w.
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let statusLine = lines.popLast(), let code = Int(statusLine.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw APIError.invalidResponse
        }
        let bodyText = lines.joined(separator: "\n")
        let data = Data(bodyText.utf8)
        guard (200..<300).contains(code) else {
            throw APIError.httpStatus(code, bodyText)
        }
        return data
    }

    private static func parseCreatedRepo(_ data: Data) throws -> CreatedRepo {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = root["name"] as? String
        else { throw APIError.invalidResponse }

        let fullName = (root["full_name"] as? String) ?? name
        let html = (root["html_url"] as? String) ?? ""
        let clone = (root["clone_url"] as? String) ?? ""
        let ssh = (root["ssh_url"] as? String) ?? ""
        let priv = (root["private"] as? Bool) ?? true
        return CreatedRepo(
            name: name,
            fullName: fullName,
            htmlURL: html,
            cloneURL: clone,
            sshURL: ssh,
            privateRepo: priv
        )
    }

    static func sanitizeRepoName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let spaced = trimmed.replacingOccurrences(of: " ", with: "-")
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let cleaned = spaced.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        return String(cleaned)
            .replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-."))
    }

    enum APIError: LocalizedError {
        case invalidURL
        case invalidName
        case invalidResponse
        case missingToken
        case httpStatus(Int, String)
        case transport(URLError)
        case transportMessage(String)

        var errorDescription: String? {
            switch self {
            case .invalidURL: return "Invalid Git host URL"
            case .invalidName: return "Invalid repository name"
            case .invalidResponse: return "Unexpected API response"
            case .missingToken: return "Access token missing — add it in Settings"
            case .httpStatus(let code, let body):
                let short = body.trimmingCharacters(in: .whitespacesAndNewlines)
                if short.count > 120 {
                    return "HTTP \(code): \(String(short.prefix(120)))…"
                }
                return short.isEmpty ? "HTTP \(code)" : "HTTP \(code): \(short)"
            case .transport(let err):
                switch err.code {
                case .cannotConnectToHost, .cannotFindHost:
                    return "Cannot connect to host — is Gitea/Forgejo running at this URL?"
                case .timedOut:
                    return "Connection timed out"
                case .notConnectedToInternet, .networkConnectionLost:
                    // macOS often mislabels LAN/ATS/local-network-permission failures as "offline".
                    return "Network error (code \(err.errorCode)) — for LAN HTTP: allow Local Network for WeaveDeck in System Settings → Privacy, and rebuild after ATS update"
                case .appTransportSecurityRequiresSecureConnection:
                    return "HTTP blocked by App Transport Security — rebuild app with NSAllowsArbitraryLoads / local networking"
                case .secureConnectionFailed:
                    return "TLS failed — if using HTTP, ensure ATS allows cleartext"
                default:
                    return "\(err.localizedDescription) (code \(err.errorCode))"
                }
            case .transportMessage(let msg):
                return msg
            }
        }
    }
}
