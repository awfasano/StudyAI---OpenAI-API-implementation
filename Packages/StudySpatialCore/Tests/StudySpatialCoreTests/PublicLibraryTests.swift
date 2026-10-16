import Foundation
import XCTest
@testable import StudySpatialCore

final class PublicLibraryTests: XCTestCase {
    func testValidWireRoundTripAndAllRepositoryPacks() throws {
        let pack = fixture()
        XCTAssertEqual(try JSONDecoder().decode(StudyPack.self, from: LibraryValidation.encode(pack)), pack)
        XCTAssertEqual(pack.catalogSummary.courseTitle, "AP Biology")
        XCTAssertEqual(pack.catalogSummary.cacheKey, "test-pack:1")
        XCTAssertEqual(try JSONDecoder().decode(StudyManifest.self, from: LibraryValidation.encode(manifest([pack]))), manifest([pack]))

        // Exercise the actual reviewed editorial inputs when run in this repository.
        // The package still runs its self-contained contract suite when distributed alone.
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let library = root.appendingPathComponent("Backend/public-library")
        guard FileManager.default.fileExists(atPath: library.path) else { return }
        let files = try FileManager.default.contentsOfDirectory(at: library, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
        XCTAssertGreaterThanOrEqual(files.count, 28)
        var packs: [StudyPack] = []
        for file in files {
            var input = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
            input["schemaVersion"] = 1; input["version"] = 1; input["updatedAt"] = 1_800_000_000_000.0
            let decoded = try JSONDecoder().decode(StudyPack.self, from: LibraryValidation.rawPack(input))
            try decoded.validate(matching: decoded.catalogSummary)
            packs.append(decoded)
        }
        try manifest(packs).validate()
    }

    func testManifestRejectsInvalidWireValuesDuringDecoding() throws {
        let valid = try object(manifest([fixture()]))
        let replacements: [[String: Any]] = [
            ["schemaVersion": 2], ["version": -1], ["version": 0], ["version": 1_000_000_001],
            ["updatedAt": 0.5], ["updatedAt": 9_007_199_254_740_992.0],
            ["packs": [try object(fixture().catalogSummary), try object(fixture().catalogSummary)]]
        ]
        for replacement in replacements {
            let raw = valid.merging(replacement) { _, new in new }
            XCTAssertThrowsError(try JSONDecoder().decode(StudyManifest.self, from: JSONSerialization.data(withJSONObject: raw)))
        }
        for replacement: [String: Any] in [
            ["id": "../private"], ["id": "test-pack\n"], ["courseID": "ap-unknown"], ["cardCount": 51],
            ["questionCount": 21], ["title": "<script>bad</script>"], ["summary": "\u{0000}"],
            ["updatedAt": 1_800_000_000_001.0], ["summary": String(repeating: "e\u{301}", count: 251)]
        ] {
            var raw = valid
            raw["packs"] = [try object(fixture().catalogSummary).merging(replacement) { _, new in new }]
            XCTAssertThrowsError(try JSONDecoder().decode(StudyManifest.self, from: JSONSerialization.data(withJSONObject: raw)))
        }
        try StudyManifest(version: 0, updatedAt: 0, packs: []).validate()
        XCTAssertThrowsError(try StudyManifest(version: 0, updatedAt: 1, packs: []).validate())
    }

    func testPackRejectsInvalidQuestionsDuplicateIDsAndWithdrawnContent() throws {
        let pack = fixture()
        var raw = try object(pack)
        raw["withdrawn"] = true
        XCTAssertThrowsError(try JSONDecoder().decode(StudyPack.self, from: JSONSerialization.data(withJSONObject: raw)))
        var content = try object(pack.content)
        let firstQuestion = try object(pack.content.questions[0])
        for replacement: [String: Any] in [
            ["options": ["A", " a ", "C", "D"]], ["correctOptionIndex": 4], ["correctOptionIndex": 0.5],
            ["id": pack.content.cards[0].id.uppercased()], ["prompt": ""], ["explanation": String(repeating: "x", count: 1_501)]
        ] {
            content["questions"] = [firstQuestion.merging(replacement) { _, new in new }]
            raw = try object(pack); raw["content"] = content
            XCTAssertThrowsError(try JSONDecoder().decode(StudyPack.self, from: JSONSerialization.data(withJSONObject: raw)))
        }
        XCTAssertThrowsError(try StudyPackContent(title: "Empty").validate())
        XCTAssertThrowsError(try pack.validate(matching: fixture(version: 2).catalogSummary))
        try StudyPackContent(title: "Notes only", notes: "Just notes").validate()
    }

    func testUnicodeAndSlashBudgetsUseScalarsAndUnescapedEncoding() throws {
        let pack = fixture()
        let emoji = StudyPack(schemaVersion: 1, id: pack.id, version: 1, courseID: pack.courseID,
                              summary: String(repeating: "🧬", count: 500), updatedAt: pack.updatedAt, content: pack.content)
        try emoji.validate()
        let cards = (0..<29).map { index in
            StudyCard(id: String(format: "11111111-1111-4111-8111-%012d", index),
                      question: String(repeating: "/", count: 700), answer: String(repeating: "/", count: 1_500))
        }
        let content = StudyPackContent(title: "Slashes", notes: String(repeating: "/", count: 12_000), cards: cards)
        try content.validate()
        XCTAssertLessThan(try LibraryValidation.encode(content).count, 80_000)
        XCTAssertGreaterThan(try JSONEncoder().encode(content).count, 90_000)
    }

    func testCacheRoundTripAndInvalidationBounds() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = PublicLibraryCache(directory: directory)
        XCTAssertNil(try cache.load())
        let pack = fixture()
        let snapshot = PublicLibrarySnapshot(manifest: manifest([pack]), packs: [pack])
        try cache.save(snapshot)
        XCTAssertEqual(try cache.load(), snapshot)
        XCTAssertThrowsError(try cache.save(PublicLibrarySnapshot(manifest: manifest([]), packs: [pack])))
        XCTAssertEqual(try cache.load(), snapshot, "A rejected save preserves the last valid snapshot")
        let many = (0..<21).map { fixture(id: "pack-\($0)") }
        XCTAssertThrowsError(try PublicLibrarySnapshot(manifest: manifest(many), packs: many).validate())
        XCTAssertThrowsError(try PublicLibrarySnapshot(manifest: manifest([pack]), packs: [pack, pack]).validate())
        XCTAssertThrowsError(try PublicLibrarySnapshot(manifest: manifest([fixture(version: 2)]), packs: [pack]).validate())
        try Data("broken".utf8).write(to: cache.fileURL)
        XCTAssertThrowsError(try cache.load()) { XCTAssertEqual($0 as? PublicLibraryError, .invalidCache) }
        try Data(repeating: 32, count: LibraryValidation.cacheBytes + 1).write(to: cache.fileURL)
        XCTAssertThrowsError(try cache.load())
        try cache.clear()
        XCTAssertNil(try cache.load())
    }

    func testClientUsesOnlyPublicCallableContract() async throws {
        let pack = fixture()
        let routes: [String: LibraryURLProtocol.Reply] = [
            "publicStudyLibraryList": .response(status: 200, data: try envelope(manifest([pack]))),
            "publicStudyPackGet": .response(status: 200, data: try envelope(["pack": try object(pack)]))
        ]
        let environment = LibraryURLProtocol.environment(routes)
        defer { environment.session.invalidateAndCancel() }
        let client = PublicLibraryClient(baseURL: environment.baseURL, session: environment.session)
        let fetchedManifest = try await client.fetchManifest()
        XCTAssertEqual(fetchedManifest, manifest([pack]))
        let fetchedPack = try await client.fetchPack(summary: pack.catalogSummary)
        XCTAssertEqual(fetchedPack, pack)
        let requests = LibraryURLProtocol.requests(host: environment.baseURL.host!)
        XCTAssertEqual(requests.count, 2)
        for request in requests {
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
            XCTAssertEqual(Set(body.keys), ["data"])
            let data = try XCTUnwrap(body["data"] as? [String: Any])
            if request.url?.lastPathComponent == "publicStudyLibraryList" { XCTAssertTrue(data.isEmpty) }
            else { XCTAssertEqual(Set(data.keys), ["packID", "version"]); XCTAssertEqual(data["version"] as? Int, 1) }
        }
    }

    func testClientRejectsStaleMalformedAndOversizedResponses() async throws {
        let pack = fixture()
        var paddedContent = try object(pack.content); paddedContent["padding"] = String(repeating: "x", count: 80_000)
        var paddedPack = try object(pack); paddedPack["content"] = paddedContent
        let cases: [(Data, PublicLibraryError)] = [
            (try envelope(["pack": try object(fixture(version: 2))]), .notCurrent),
            (try envelope(["pack": paddedPack]), .invalidResponse),
            (Data("{}".utf8), .invalidResponse),
            (Data(repeating: 32, count: 92_000), .invalidResponse),
            (Data("{\"result\":null}".utf8), .invalidResponse)
        ]
        for (data, expected) in cases {
            let environment = LibraryURLProtocol.environment(["publicStudyPackGet": .response(status: 200, data: data)])
            defer { environment.session.invalidateAndCancel() }
            do { _ = try await PublicLibraryClient(baseURL: environment.baseURL, session: environment.session).fetchPack(summary: pack.catalogSummary); XCTFail("Expected error") }
            catch { XCTAssertEqual(error as? PublicLibraryError, expected) }
        }
    }

    func testErrorEnvelopesTakePriorityAndOnlyConnectivityCanFallback() async throws {
        let failures: [(String, PublicLibraryError)] = [
            ("NOT_FOUND", .notCurrent), ("FAILED_PRECONDITION", .notCurrent), ("UNAVAILABLE", .unavailable),
            ("DEADLINE_EXCEEDED", .unavailable), ("UNAUTHENTICATED", .accessDenied), ("PERMISSION_DENIED", .accessDenied),
            ("RESOURCE_EXHAUSTED", .serverRejected), ("INTERNAL", .serverRejected), ("OK", .serverRejected)
        ]
        for (code, expected) in failures {
            let data = try JSONSerialization.data(withJSONObject: ["error": ["status": code], "result": try object(manifest([]))])
            let environment = LibraryURLProtocol.environment(["publicStudyLibraryList": .response(status: 200, data: data)])
            defer { environment.session.invalidateAndCancel() }
            do { _ = try await PublicLibraryClient(baseURL: environment.baseURL, session: environment.session).fetchManifest(); XCTFail("Expected callable error") }
            catch { XCTAssertEqual(error as? PublicLibraryError, expected) }
        }
        for (code, expected): (URLError.Code, PublicLibraryError) in [(.notConnectedToInternet, .connectivity), (.timedOut, .connectivity), (.serverCertificateUntrusted, .serverRejected)] {
            let environment = LibraryURLProtocol.environment(["publicStudyLibraryList": .failure(URLError(code))])
            defer { environment.session.invalidateAndCancel() }
            do { _ = try await PublicLibraryClient(baseURL: environment.baseURL, session: environment.session).fetchManifest(); XCTFail("Expected network error") }
            catch { XCTAssertEqual(error as? PublicLibraryError, expected) }
        }
        XCTAssertTrue(PublicLibraryError.connectivity.isConnectivityFailure)
        XCTAssertTrue(PublicLibraryError.unavailable.isConnectivityFailure)
        for error: PublicLibraryError in [.notCurrent, .invalidResponse, .accessDenied, .serverRejected, .invalidCache] { XCTAssertFalse(error.isConnectivityFailure) }
    }

    func testTransportCancellationRemainsCancellation() async throws {
        let environment = LibraryURLProtocol.environment(["publicStudyLibraryList": .failure(URLError(.cancelled))])
        defer { environment.session.invalidateAndCancel() }
        do { _ = try await PublicLibraryClient(baseURL: environment.baseURL, session: environment.session).fetchManifest(); XCTFail("Expected cancellation") }
        catch { XCTAssertTrue(error is CancellationError) }
    }

    private func fixture(id: String = "test-pack", version: Int = 1) -> StudyPack {
        StudyPack(id: id, version: version, courseID: "ap-biology", summary: "An original practice set.", updatedAt: 1_800_000_000_000,
                  content: StudyPackContent(title: "Test practice", notes: "A short explanation.",
                    cards: [StudyCard(id: "11111111-1111-4111-8111-111111111111", question: "What is a cell?", answer: "A basic unit of life.")],
                    questions: [StudyQuestion(id: "22222222-2222-4222-8222-222222222222", prompt: "Which is the unit of life?", options: ["Cell", "Atom", "Tissue", "Organ"], correctOptionIndex: 0, explanation: "A cell is the basic unit of life.")]))
    }
    private func manifest(_ packs: [StudyPack]) -> StudyManifest { StudyManifest(version: 1, updatedAt: 1_800_000_000_000, packs: packs.map(\.catalogSummary)) }
    private func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: LibraryValidation.encode(value)) as? [String: Any])
    }
    private func envelope<T: Encodable>(_ value: T) throws -> Data { try envelope(object(value)) }
    private func envelope(_ value: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: ["result": value], options: [.withoutEscapingSlashes]) }
}

private final class LibraryURLProtocol: URLProtocol {
    enum Reply { case response(status: Int, data: Data), failure(URLError) }
    struct Environment { let baseURL: URL; let session: URLSession }
    private static let lock = NSLock()
    private static var routes: [String: [String: Reply]] = [:]
    private static var recorded: [String: [URLRequest]] = [:]

    static func environment(_ routes: [String: Reply]) -> Environment {
        let host = UUID().uuidString.lowercased() + ".example.test"
        lock.lock(); Self.routes[host] = routes; recorded[host] = []; lock.unlock()
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [LibraryURLProtocol.self]
        return Environment(baseURL: URL(string: "https://\(host)")!, session: URLSession(configuration: configuration))
    }
    static func requests(host: String) -> [URLRequest] { lock.lock(); defer { lock.unlock() }; return recorded[host] ?? [] }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let host = request.url!.host!
        var captured = request
        // URLSession may convert an httpBody into a stream before URLProtocol.
        if captured.httpBody == nil, let stream = captured.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1_024)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                guard count > 0 else { break }
                data.append(contentsOf: buffer.prefix(count))
            }
            captured.httpBody = data
        }
        Self.lock.lock()
        Self.recorded[host, default: []].append(captured)
        let reply = Self.routes[host]?[request.url!.lastPathComponent]
        Self.lock.unlock()
        switch reply {
        case let .response(status, data):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        case let .failure(error): client?.urlProtocol(self, didFailWithError: error)
        case nil: client?.urlProtocol(self, didFailWithError: URLError(.badURL))
        }
    }
    override func stopLoading() {}
}
