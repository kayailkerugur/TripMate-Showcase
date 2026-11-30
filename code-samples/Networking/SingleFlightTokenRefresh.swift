// TripMate — code sample (excerpt, simplified for the showcase)
//
// Problem: when an access token expires, several screens fire requests at the
// same moment. Each one gets a 401. Refreshing once per request would rotate
// the refresh token several times and log the user out.
//
// Solution: a @MainActor network layer that
//   • shares ONE in-flight refresh Task between every caller ("single flight"),
//   • tags each session with a revision so a sign-out during a refresh
//     can never be overwritten by a late response,
//   • retries the original request once with the new bearer token,
//   • injects the transport so the whole flow is unit-testable (see Tests/).
//
// Endpoints, hosts and header values are intentionally omitted.

import Foundation

enum NetworkError: Error {
    case http(status: Int, body: Data)
}

protocol SessionTokens: AnyObject {
    var token: String? { get }
    var refreshToken: String? { get }
    var sessionRevision: UUID { get }
    func fetch()
    func saveRefresh(token: String, refreshToken: String) -> Bool
    func requireSignIn()
}

@MainActor
final class NetworkController {
    typealias Transport = @MainActor (URLRequest) async throws -> (Data, Int)

    private struct RefreshPair: Decodable {
        let accessToken: String
        let refreshToken: String
    }

    private let transport: Transport
    private let tokens: any SessionTokens
    private let makeRefreshRequest: (String) -> URLRequest?
    private var refreshGeneration = 0
    private var pendingRefresh: (revision: UUID, task: Task<Bool, Never>)?

    init(tokens: any SessionTokens,
         makeRefreshRequest: @escaping (String) -> URLRequest?,
         transport: @escaping Transport = { request in
             let (data, response) = try await URLSession.shared.data(for: request)
             guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
             return (data, http.statusCode)
         }) {
        self.tokens = tokens
        self.makeRefreshRequest = makeRefreshRequest
        self.transport = transport
    }

    func data(for request: URLRequest, authenticated: Bool = true) async throws -> Data {
        try await send(request, authenticated: authenticated).0
    }

    @discardableResult
    func refreshSession(rejectedToken: String? = nil) async -> Bool {
        // Another caller already refreshed while we were waiting.
        if let rejectedToken, let current = tokens.token, current != rejectedToken { return true }

        let revision = tokens.sessionRevision
        // Join the refresh that is already running for this session.
        if let pendingRefresh, pendingRefresh.revision == revision {
            return await pendingRefresh.task.value
        }
        guard let refreshToken = tokens.refreshToken,
              let request = makeRefreshRequest(refreshToken) else {
            tokens.requireSignIn()
            return false
        }

        let task = Task {
            defer { if pendingRefresh?.revision == revision { pendingRefresh = nil } }
            do {
                let (data, status) = try await transport(request)
                // The user signed out (or in as someone else) meanwhile: drop the result.
                guard revision == tokens.sessionRevision else { return false }

                if status == 409 {
                    // Another process (e.g. an extension) rotated the tokens first.
                    tokens.fetch()
                    if tokens.token != nil { refreshGeneration += 1; return true }
                } else if (200..<300).contains(status) {
                    let pair = try JSONDecoder().decode(RefreshPair.self, from: data)
                    if !pair.accessToken.isEmpty, !pair.refreshToken.isEmpty,
                       tokens.saveRefresh(token: pair.accessToken, refreshToken: pair.refreshToken) {
                        refreshGeneration += 1
                        return true
                    }
                }
            } catch { /* handled below */ }
            if revision == tokens.sessionRevision { tokens.requireSignIn() }
            return false
        }
        pendingRefresh = (revision, task)
        return await task.value
    }

    private func send(_ original: URLRequest, authenticated: Bool) async throws -> (Data, Int) {
        let revision = tokens.sessionRevision
        let access = authenticated ? tokens.token : nil
        let generation = refreshGeneration

        var result = try await transport(authorized(original, token: access))

        if authenticated, result.1 == 401, revision == tokens.sessionRevision {
            // If a refresh finished after we sent, reuse it instead of starting another.
            let refreshed = generation != refreshGeneration
                ? true
                : await refreshSession(rejectedToken: access)

            if refreshed, revision == tokens.sessionRevision, let renewed = tokens.token {
                result = try await transport(authorized(original, token: renewed))
                // A fresh token was rejected too: the session is really gone.
                if result.1 == 401, revision == tokens.sessionRevision, renewed == tokens.token {
                    tokens.requireSignIn()
                }
            }
        }
        guard (200..<300).contains(result.1) else {
            throw NetworkError.http(status: result.1, body: result.0)
        }
        return result
    }

    private func authorized(_ original: URLRequest, token: String?) -> URLRequest {
        var request = original
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }
}
