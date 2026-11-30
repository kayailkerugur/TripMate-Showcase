// TripMate — code sample (excerpt from the XCTest suite)
//
// Because the transport is injected, the token-refresh races can be reproduced
// deterministically with XCTest expectations (each wait has a timeout, so a
// regression fails fast instead of hanging):
//   • two requests hit 401 together and share a single refresh call,
//   • a sign-out during the refresh is never undone by the late response.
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
        var onSaveRefresh: (() -> Void)?

        func fetch() { storageReload?() }

        func saveRefresh(token: String, refreshToken: String) -> Bool {
            onSaveRefresh?()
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
        let bothRequestsRejected = expectation(description: "both requests received 401")
        bothRequestsRejected.expectedFulfillmentCount = 2

        let network = makeNetwork(tokens) { request in
            if request.url == self.refreshURL {
                refreshes += 1
                XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
                // Hold the refresh until BOTH requests have failed, or fail the test after 2 s.
                await self.fulfillment(of: [bothRequestsRejected], timeout: 2)
                return (Data(#"{"accessToken":"new-access","refreshToken":"rotated-refresh"}"#.utf8), 200)
            }
            switch request.value(forHTTPHeaderField: "Authorization") {
            case "Bearer old-access":
                staleRequests += 1
                bothRequestsRejected.fulfill()
                return (Data(), 401)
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

    /// The user signs out while a refresh is in flight. The refresh then succeeds,
    /// but its late response must not bring the old session back.
    func testSignOutDuringRefreshIgnoresLateRefreshResponse() async throws {
        let tokens = TestTokens()
        let refreshStarted = expectation(description: "refresh request sent")
        let signedOut = expectation(description: "user signed out")
        var savedRefreshes = 0
        var retriedWithNewToken = false
        tokens.onSaveRefresh = { savedRefreshes += 1 }

        let network = makeNetwork(tokens) { request in
            if request.url == self.refreshURL {
                refreshStarted.fulfill()
                await self.fulfillment(of: [signedOut], timeout: 2)
                return (Data(#"{"accessToken":"late-access","refreshToken":"late-refresh"}"#.utf8), 200)
            }
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer late-access" {
                retriedWithNewToken = true
            }
            return (Data(), 401)
        }

        async let pending = network.data(for: request)
        await fulfillment(of: [refreshStarted], timeout: 2)
        tokens.requireSignIn()                       // the user signs out
        let revisionAfterSignOut = tokens.sessionRevision
        signedOut.fulfill()

        do {
            _ = try await pending
            XCTFail("Expected the request to fail after sign-out")
        } catch {
            XCTAssertNil(tokens.token)
            XCTAssertNil(tokens.refreshToken)
            XCTAssertEqual(tokens.sessionRevision, revisionAfterSignOut)
            XCTAssertEqual(savedRefreshes, 0)        // late tokens were never stored
            XCTAssertFalse(retriedWithNewToken)      // and never used
        }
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
