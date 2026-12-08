// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Claude/ServiceClient.swift + AccountWiring.swift), angepasst für Restock (Issue #288): nur Anmelde-Wege; 5xx einschließlich 503 → serverError statt unavailable/rejected; kein Rückfall-Dienst bei fehlender oder ungültiger Adresse. Issue #293: Aufträge abholen und Ergebnis melden mit X-Device. Issue #295: Gerät melden, Abmelden mit X-Device.
import Foundation

/// Sendet einen Request und liefert die Antwort; in den Tests ersetzt.
protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// Der echte Transport: eine flüchtige Sitzung ohne Cookies, Cache und Zugangsdaten.
struct URLSessionTransport: HTTPTransport {
    private let session = URLSession(configuration: .ephemeral)

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
        return (data, http)
    }
}

/// Womit ein Aufruf des Dienstes enden kann. Trägt nie Token, Body oder Adresse.
enum ServiceError: Error, Equatable {
    /// 401
    case unauthorized
    /// Transportfehler: kein Netz, Zeitüberschreitung, jeder andere `URLError` außer Abbruch.
    case unavailable
    /// 4xx außer 401, 409 und 429.
    case rejected(Int)
    /// 5xx einschließlich 503.
    case serverError(Int)
    case invalidResponse
    /// 429
    case tooManyRequests
    /// 409
    case refused
}

/// Die Anmelde-Wege des Claude-Dienstes. Erzeugen sendet nichts; in A1 ruft die App ihn nirgends auf.
struct ServiceClient: Sendable {
    let baseURL: URL
    let transport: any HTTPTransport

    init(baseURL: URL, transport: any HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.transport = transport
    }

    /// `POST /auth/apple` mit genau `identityToken`, `nonce` und `code`; liefert das Sitzungs-Token.
    func signIn(identityToken: String, nonce: String, code: String) async throws -> String {
        var request = request(path: "auth/apple")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["identityToken": identityToken, "nonce": nonce, "code": code]
        )
        let body = try await send(request, success: [200])
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: body)
        } catch {
            throw ServiceError.invalidResponse
        }
        guard let token = (object as? [String: Any])?["sessionToken"] as? String, !token.isEmpty else {
            throw ServiceError.invalidResponse
        }
        return token
    }

    /// `POST /auth/logout`: beendet genau diese Sitzung; mit `device` entfernt der Dienst auch dessen Gerätezeile (#295).
    func logout(sessionToken: String, device: UUID? = nil) async throws {
        _ = try await send(bearer(path: "auth/logout", sessionToken, device: device), success: [204])
    }

    /// `POST /app/device`: meldet das APNs-Gerätetoken (Hex) für den Weckruf; Erfolg ist nur 204.
    func putDevice(token: String, environment: PushEnvironment, sessionToken: String, device: UUID) async throws {
        var request = bearer(path: "app/device", sessionToken, device: device)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["environment": environment.rawValue, "token": token], options: .sortedKeys
        )
        _ = try await send(request, success: [204])
    }

    /// `POST /auth/delete`: löscht das Konto hinter dieser Sitzung.
    func deleteAccount(sessionToken: String) async throws {
        _ = try await send(bearer(path: "auth/delete", sessionToken), success: [204])
    }

    /// `POST /app/transcript`: legt die kodierte Abschrift ab; Erfolg ist nur 204.
    func putTranscript(_ body: Data, sessionToken: String) async throws {
        var request = bearer(path: "app/transcript", sessionToken)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        _ = try await send(request, success: [204])
    }

    /// `POST /app/orders/claim`: der nächste Auftrag; 204 oder ein leerer Körper heißt „keiner“.
    func claimOrder(sessionToken: String, device: UUID) async throws -> Data? {
        let body = try await send(bearer(path: "app/orders/claim", sessionToken, device: device), success: [200, 204])
        return body.isEmpty ? nil : body
    }

    /// `POST /app/orders/result`: meldet das kodierte Ergebnis; Erfolg ist nur 204, 409 ist `refused`.
    func putResult(_ body: Data, sessionToken: String, device: UUID) async throws {
        var request = bearer(path: "app/orders/result", sessionToken, device: device)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        _ = try await send(request, success: [204])
    }

    private func request(path: String) -> URLRequest {
        var request = URLRequest(
            url: baseURL.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15
        )
        request.httpMethod = "POST"
        return request
    }

    private func bearer(path: String, _ token: String, device: UUID? = nil) -> URLRequest {
        var request = request(path: path)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let device { request.setValue(device.uuidString, forHTTPHeaderField: "X-Device") }
        return request
    }

    /// Erfolgsstatus liefern den Body; ein abgebrochener `URLError` wird `CancellationError`, jeder andere
    /// `URLError` `unavailable`, andere Fehler gehen unverändert durch.
    private func send(_ request: URLRequest, success: Set<Int>) async throws -> Data {
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.send(request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is URLError {
            throw ServiceError.unavailable
        }
        let status = response.statusCode
        if success.contains(status) { return data }
        switch status {
        case 401: throw ServiceError.unauthorized
        case 409: throw ServiceError.refused
        case 429: throw ServiceError.tooManyRequests
        case 500...599: throw ServiceError.serverError(status)
        default: throw ServiceError.rejected(status)
        }
    }
}

/// Schalter und Adresse aus der Info.plist (`RSClaudeEnabled`, `RSServiceURL`). Ohne echten Schalter oder brauchbare
/// Adresse entsteht kein Client, also auch kein Netzverkehr zum Dienst.
enum ClaudeService {
    #if DEBUG
    static let allowsLocalHTTP = true
    #else
    static let allowsLocalHTTP = false
    #endif

    static func client(info: [String: Any], transport: any HTTPTransport = URLSessionTransport()) -> ServiceClient? {
        guard isEnabled(info: info), let url = serviceURL(info: info) else { return nil }
        return ServiceClient(baseURL: url, transport: transport)
    }

    /// Nur ein echtes Bool `true` schaltet ein; String `"true"` oder Zahl `1` zählen als aus.
    static func isEnabled(info: [String: Any]) -> Bool {
        guard let number = info["RSClaudeEnabled"] as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else {
            return false
        }
        return number.boolValue
    }

    /// https mit Host; http nur zu `localhost`/`127.0.0.1` und nur im Debug-Build; sonst `nil`, nie ein Rückfall.
    static func serviceURL(info: [String: Any]) -> URL? {
        guard let text = info["RSServiceURL"] as? String,
              let url = URL(string: text),
              let scheme = url.scheme?.lowercased(),
              let host = url.host(), !host.isEmpty else { return nil }
        switch scheme {
        case "https": return url
        case "http" where allowsLocalHTTP && ["localhost", "127.0.0.1"].contains(host.lowercased()): return url
        default: return nil
        }
    }
}
