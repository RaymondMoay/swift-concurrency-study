import Foundation

// =============================================================================
//
//   "Our API returns 401 when the access token expires. On a 401, refresh the
//    token and retry the request. Build the client."
//   Then: "Five requests are in flight and ALL of them 401 at once."
//   Then: "The refresh itself fails."
//   Then: "The retry also 401s."
//
// YOUR JOB
//   Implement `AuthClient.get(_:)`. Make every test print PASS.
//   Do not edit the tests or `Server`.
//
// THE REQUIREMENTS (in the order they get revealed)
//   1. A 401 triggers a refresh, then the request is REPLAYED and succeeds.
//   2. Five parallel 401s cause exactly ONE refresh. (the stampede)
//   3. A failed refresh reaches every waiter, and the NEXT attempt retries.
//   4. If the replayed request 401s again, give up. Never loop forever.
// =============================================================================

let start = ContinuousClock.now
func stamp(_ m: String) {
    let d = start.duration(to: .now)
    print(String(format: "%5dms  %@", Int(Double(d.components.seconds) * 1000
        + Double(d.components.attoseconds) / 1e15), m))
}

enum HTTPError: Error, Equatable { case unauthorized, refreshFailed }


// MARK: - GIVEN: the server (do not edit)

actor Server {
    private var validToken = "token-1"
    private(set) var refreshes = 0
    private(set) var requests  = 0

    /// Set to make every refresh fail.
    var refreshAlwaysFails = false
    /// Set to make every request 401, even with a fresh token.
    var alwaysUnauthorized = false

    func request(_ path: String, token: String) async throws -> String {
        requests += 1
        try await Task.sleep(for: .milliseconds(100))
        if alwaysUnauthorized || token != validToken { throw HTTPError.unauthorized }
        return "data:\(path)"
    }

    // refresh token
    func refresh() async throws -> String {
        refreshes += 1
        stamp("  ↻ REFRESH #\(refreshes)")
        try await Task.sleep(for: .milliseconds(200))
        if refreshAlwaysFails { throw HTTPError.refreshFailed }
        validToken = "token-\(refreshes + 1)"
        return validToken
    }

    func setRefreshAlwaysFails(_ v: Bool) { refreshAlwaysFails = v }
    func setAlwaysUnauthorized(_ v: Bool) { alwaysUnauthorized = v }
    func reset() { validToken = "token-1"; refreshes = 0; requests = 0
                   refreshAlwaysFails = false; alwaysUnauthorized = false }
}

// MARK: - YOUR IMPLEMENTATION

actor AuthClient {
    private let server: Server
    private var token = "stale-token"        // starts expired on purpose

    private var ongoingRefreshTask: Task<String, any Error>? = nil

    init(server: Server) { self.server = server }

    private func refreshToken() async throws -> String {
        let task = Task {
            try await server.refresh()
        }
        ongoingRefreshTask = task
        defer { ongoingRefreshTask = nil }
        return try await task.value
    }

    func get(_ path: String) async throws -> String {
        // Implement
        do {
            return try await server.request(path, token: token)
        } catch HTTPError.unauthorized {
            if let ongoingRefreshTask {
                token = try await ongoingRefreshTask.value
            } else {
                token = try await refreshToken()
            }
            return try await server.request(path, token: token)
        } catch {
            throw error
        }
    }
}


// MARK: - TESTS (do not edit)

func check(_ name: String, _ ok: Bool) { print("\(ok ? "PASS" : "FAIL")  \(name)") }

func test1_refreshAndReplay(_ s: Server) async {
    await s.reset()
    let c = AuthClient(server: s)
    let r = try? await c.get("/me")
    let refreshes = await s.refreshes
    check("1a  request succeeded after refresh", r == "data:/me")
    check("1b  exactly one refresh", refreshes == 1)
}

func test2_stampede(_ s: Server) async {
    await s.reset()
    let c = AuthClient(server: s)
    let results = await withTaskGroup(of: String?.self) { g in
        for i in 0..<5 { g.addTask { try? await c.get("/p\(i)") } }
        var out: [String?] = []
        for await r in g { out.append(r) }
        return out
    }
    let refreshes = await s.refreshes
    check("2a  all 5 requests succeeded", results.compactMap { $0 }.count == 5)
    check("2b  FIVE parallel 401s caused ONE refresh", refreshes == 1)
}

func test3_refreshFailure(_ s: Server) async {
    await s.reset()
    await s.setRefreshAlwaysFails(true)
    let c = AuthClient(server: s)
    var failures = 0
    await withTaskGroup(of: Bool.self) { g in
        for i in 0..<3 { g.addTask { (try? await c.get("/q\(i)")) == nil } }
        for await f in g where f { failures += 1 }
    }
    let after = await s.refreshes
    check("3a  all 3 callers saw the failure", failures == 3)
    check("3b  the failed refresh coalesced into ONE attempt", after == 1)
    _ = try? await c.get("/again")
    let later = await s.refreshes
    check("3c  a later call RETRIES the refresh", later == 2)
}

func test4_noInfiniteLoop(_ s: Server) async {
    await s.reset()
    await s.setAlwaysUnauthorized(true)
    let c = AuthClient(server: s)
    let r = try? await c.get("/doomed")
    let refreshes = await s.refreshes
    let requests  = await s.requests
    check("4a  gave up and threw", r == nil)
    check("4b  refreshed at most once", refreshes <= 1)
    check("4c  did not loop (<= 2 requests)", requests <= 2)
}


// MARK: - Runner

func runExercise28() async {
    let s = Server()
    await test1_refreshAndReplay(s)
    await test2_stampede(s)
    await test3_refreshFailure(s)
    await test4_noInfiniteLoop(s)
}

await runExercise28()
