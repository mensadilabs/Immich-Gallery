import Foundation
import Testing
@testable import Immich_Gallery

@Suite(.serialized)
struct NetworkServiceErrorTests {
    private struct Payload: Codable {
        let value: Int
    }

    @MainActor
    private func makeService() async -> NetworkService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ErrorTestURLProtocol.self]
        let service = NetworkService(userManager: UserManager(), session: URLSession(configuration: config))
        // Wait for the initial credential-loading dispatch before setting test credentials.
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        service.baseURL = "https://example.invalid"
        service.accessToken = "test-token"
        return service
    }

    @Test func httpFailuresRetainTheirClassification() async throws {
        for status in [401, 403, 503] {
            ErrorTestURLProtocol.handler = { request in
                (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data())
            }
            let service = await makeService()
            do {
                _ = try await service.makeRequest(endpoint: "/test", responseType: Payload.self)
                Issue.record("Expected HTTP \(status) to fail")
            } catch let error as NetworkError {
                switch (status, error) {
                case (401, .notAuthenticated), (403, .forbidden): break
                case (503, .httpError(let code, _)): #expect(code == 503)
                default: Issue.record("Unexpected error for HTTP \(status): \(error)")
                }
            }
        }
    }

    @Test func malformedResponsePreservesDecodingError() async throws {
        ErrorTestURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("{}".utf8))
        }
        do {
            _ = try await (await makeService()).makeRequest(endpoint: "/test", responseType: Payload.self)
            Issue.record("Expected malformed response to fail")
        } catch NetworkError.decoding(let underlying) {
            #expect(underlying is DecodingError)
        }
    }

    @Test func transportFailurePreservesUnderlyingError() async throws {
        ErrorTestURLProtocol.handler = { _ in throw URLError(.timedOut) }
        do {
            _ = try await (await makeService()).makeDataRequest(endpoint: "/test")
            Issue.record("Expected request to fail")
        } catch NetworkError.connection(let underlying) {
            #expect((underlying as? URLError)?.code == .timedOut)
        }
    }

    @Test func invalidRequestBodyProducesTypedError() async throws {
        let service = await makeService()
        do {
            try await service.makeVoidRequest(
                endpoint: "/test",
                body: ["value": Double.nan]
            )
            Issue.record("Expected invalid JSON to fail")
        } catch NetworkError.requestEncoding(_) {
            // A non-finite number cannot be encoded as JSON.
        }
    }

    @Test func cancelledRequestRemainsCancellation() async throws {
        ErrorTestURLProtocol.handler = { _ in throw URLError(.cancelled) }
        do {
            _ = try await makeService().makeDataRequest(endpoint: "/test")
            Issue.record("Expected request to be cancelled")
        } catch is CancellationError {
            // Cancellation is control flow, not a connection failure.
        }
    }
}

private final class ErrorTestURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let handler = Self.handler else {
                client?.urlProtocol(self, didFailWithError: URLError(.unknown))
                return
            }
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
