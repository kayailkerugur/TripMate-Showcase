// TripMate — code sample (excerpt from the XCTest suite)
//
// Because the transport is injected, the token-refresh race can be reproduced
// deterministically: two requests hit 401 at the same time and must share a
// single refresh call, then both retry with the new bearer token.
// All tokens and URLs below are fake test values.

import XCTest
@testable import TripMate

@MainActor
final class NetworkControllerTests: XCTestCase {
    private final class TestTokens: SessionTokens {
        var token: String? = "old-access"
        var refreshToken: String? = "old-refresh"
        var sessionRevision = UUID()
        var storageReload: (() -> Void)?
        var signInRequired = false

        func fetch() { storageReload?() }

        func saveRefresh(token: String, refreshToken: String) -> Bool {
            self.token = token
            self.refreshToken = refreshToken
            return true
        }

        func requireSignIn() {
            token = nil
            refreshToken = nil
            sessionRevision = UUID()
            signInRequired = true
        }
    }

    private let refreshURL = URL(string: "https://example.invalid/refresh")!
    private var request: URLRequest { URLRequest(url: URL(string: "https://example.invalid/routes")!) }

    private func makeNetwork(_ tokens: TestTokens,
                             transport: @escaping NetworkController.Transport) -> NetworkController {
        NetworkController(tokens: tokens, makeRefreshRequest: { [refreshURL] refresh in
            var request = URLRequest(url: refreshURL)
            request.httpMethod = "POST"
            request.httpBody = Data(#"{"refreshToken":"\#(refresh)"}"#.utf8)
            return request
        }, transport: transport)
    }

    func testConcurrentUnauthorizedRequestsShareOneRefreshAndRetryWithBearer() async throws {
        let tokens = TestTokens()
        var staleRequests = 0, retried = 0, refreshes = 0

        let network = makeNetwork(tokens) { request in
            if request.url == self.refreshURL {
                refreshes += 1
                XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
                // Hold the refresh until BOTH stale requests have failed.
                while staleRequests < 2 { await Task.yield() }
                return (Data(#"{"accessToken":"new-access","refreshToken":"rotated-refresh"}"#.utf8), 200)
            }
            switch request.value(forHTTPHeaderField: "Authorization") {
            case "Bearer old-access": staleRequests += 1; return (Data(), 401)
            case "Bearer new-access": retried += 1; return (Data("[]".utf8), 200)
            default: XCTFail("Unexpected Authorization header"); return (Data(), 400)
            }
        }

        async let first = network.data(for: request)
        async let second = network.data(for: request)
        let results = try await [first, second]

        XCTAssertEqual(results, [Data("[]".utf8), Data("[]".utf8)])
        XCTAssertEqual(staleRequests, 2)
        XCTAssertEqual(refreshes, 1)          // single flight
        XCTAssertEqual(retried, 2)
        XCTAssertEqual(tokens.refreshToken, "rotated-refresh")
    }

    func testRefreshConflictReloadsStoredTokens() async throws {
        let tokens = TestTokens()
        tokens.storageReload = { [weak tokens] in tokens?.token = "stored-access" }

        let network = makeNetwork(tokens) { request in
            if request.url == self.refreshURL { return (Data(), 409) }
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer stored-access" {
                return (Data("ok".utf8), 200)
            }
            return (Data(), 401)
        }

        let data = try await network.data(for: request)
        XCTAssertEqual(data, Data("ok".utf8))
        XCTAssertFalse(tokens.signInRequired)
    }

    func testRetriedUnauthorizedRequestRequiresSignInWithoutAnotherRefresh() async throws {
        let tokens = TestTokens()
        var refreshes = 0, calls = 0
        let network = makeNetwork(tokens) { request in
            if request.url == self.refreshURL {
                refreshes += 1
                return (Data(#"{"accessToken":"new-access","refreshToken":"new-refresh"}"#.utf8), 200)
            }
            calls += 1
            return (Data(), 401)
        }

        do {
            _ = try await network.data(for: request)
            XCTFail("Expected unauthorized error")
        } catch {
            XCTAssertTrue(tokens.signInRequired)
            XCTAssertEqual(refreshes, 1)
            XCTAssertEqual(calls, 2)
        }
    }
}
