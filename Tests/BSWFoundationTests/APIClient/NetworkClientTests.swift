@testable import BSWFoundation
import Dependencies
import DependenciesTestSupport
import Foundation
import HTTPTypes
import Testing

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@Suite(.dependencies)
struct NetworkClientTests {
    #if os(anyAppleOS) || canImport(FoundationNetworking)
    @Test
    func liveFactoryKeepsSessionsAndTrustPoliciesSeparate() throws {
        let secureEnvironment = TestEnvironment()
        let insecureEnvironment = TestEnvironment(
            baseURL: URL(string: "http://insecure.example")!,
            shouldAllowInsecureConnections: true
        )
        let secure = try #require(NetworkClient.live.makeFetcher(secureEnvironment) as? URLSession)
        let insecure = try #require(NetworkClient.live.makeFetcher(insecureEnvironment) as? URLSession)
        defer {
            secure.invalidateAndCancel()
            insecure.invalidateAndCancel()
        }
        #expect(secure !== insecure)
        #expect(secure !== URLSession.shared)
        let secureDelegate = try #require(secure.delegate as? APIClient.SessionDelegate)
        let insecureDelegate = try #require(insecure.delegate as? APIClient.SessionDelegate)
        #expect(secureDelegate.environment.baseURL == secureEnvironment.baseURL)
        #expect(secureDelegate.environment.shouldAllowInsecureConnections == false)
        #expect(insecureDelegate.environment.baseURL == insecureEnvironment.baseURL)
        #expect(insecureDelegate.environment.shouldAllowInsecureConnections == true)
    }
    #endif

    @Test
    func consumerSubclassUsesScopedTransport() async throws {
        let fetcher = await makeFetcher(value: "scoped")
        let client = withDependencies {
            $0.bswNetwork = .init(fetcher: fetcher)
        } operation: {
            ConsumerAPI(environment: TestEnvironment())
        }
        client.customizeRequest = { request in
            var request = request
            request.setValue("customized", forHTTPHeaderField: "X-Test")
            return request
        }

        #expect(try await client.fetch().value == "scoped")
        let request = try #require(await fetcher.capturedRequest)
        #expect(request.httpRequest.path == "/ip")
        #expect(request.value(forHTTPHeaderField: "X-Test") == "customized")
    }

    @Test
    func explicitLegacyFetcherTakesPrecedence() async throws {
        let client = withDependencies {
            $0.bswNetwork = .init { _ in
                Issue.record("An explicit fetcher must bypass the dependency factory")
                return LegacyFetcher()
            }
        } operation: {
            APIClient(environment: TestEnvironment(), networkFetcher: LegacyFetcher())
        }
        let item = try await client.perform(itemRequest)
        #expect(item.value == "explicit")
    }

    @Test
    func factoryReceivesEachEnvironmentAndRunsOncePerClient() async throws {
        let fetcher = await makeFetcher(value: "shared")
        let environments = LockIsolated<[TestEnvironment]>([])
        let network = NetworkClient { environment in
            environments.withValue {
                $0.append(TestEnvironment(
                    baseURL: environment.baseURL,
                    shouldAllowInsecureConnections: environment.shouldAllowInsecureConnections
                ))
            }
            return fetcher
        }
        let secure = TestEnvironment()
        let insecure = TestEnvironment(
            baseURL: URL(string: "http://insecure.example")!,
            shouldAllowInsecureConnections: true
        )
        let clients = withDependencies {
            $0.bswNetwork = network
        } operation: {
            (ConsumerAPI(environment: secure), ConsumerAPI(environment: insecure))
        }
        #expect(try await clients.0.fetch().value == "shared")
        #expect(try await clients.0.fetch().value == "shared")
        #expect(try await clients.1.fetch().value == "shared")
        #expect(environments.value == [secure, insecure])
    }

    @Test
    func existingClientsKeepTheirTransportAcrossOverrides() async throws {
        let outerFetcher = await makeFetcher(value: "outer")
        let innerFetcher = await makeFetcher(value: "inner")
        let outer = withDependencies {
            $0.bswNetwork = .init(fetcher: outerFetcher)
        } operation: {
            ConsumerAPI(environment: TestEnvironment())
        }
        let inner = withDependencies {
            $0.bswNetwork = .init(fetcher: innerFetcher)
        } operation: {
            ConsumerAPI(environment: TestEnvironment())
        }

        try await withDependencies {
            $0.bswNetwork = .init(fetcher: innerFetcher)
        } operation: {
            let item = try await outer.fetch()
            #expect(item.value == "outer")
        }
        #expect(try await inner.fetch().value == "inner")
        #expect(try await outer.fetch().value == "outer")
    }

    @Test
    func concurrentScopesHaveIndependentTransports() async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<20 {
                group.addTask {
                    let value = "\(index)"
                    let fetcher = await makeFetcher(value: value)
                    try await withDependencies {
                        $0.bswNetwork = .init(fetcher: fetcher)
                    } operation: {
                        let client = ConsumerAPI(environment: TestEnvironment())
                        await Task.yield()
                        let item = try await client.fetch()
                        #expect(item.value == value)
                    }
                }
            }
            try await group.waitForAll()
        }
    }

    @Test
    func rawRequestsAndUploadsUseScopedTransport() async throws {
        let fetcher = await makeFetcher(value: "raw")
        await fetcher.setMockedStatusCode(202)
        let client = withDependencies {
            $0.bswNetwork = .init(fetcher: fetcher)
        } operation: {
            APIClient(environment: TestEnvironment())
        }
        let file = URL(fileURLWithPath: "/nonexistent-upload-fixture")
        let response = try await client.performSimpleRequest(forEndpoint: HTTPBin.API.upload(fileURL: file))
        #expect(response.statusCode == 202)
        #expect(try JSONDecoder().decode(Item.self, from: response.data).value == "raw")
        let request = try #require(await fetcher.capturedRequest)
        #expect(request.fileToUpload == file)
        #expect(request.httpRequest.method == .post)
    }

    @Test
    func retryReusesTransportAndCustomizesAgain() async throws {
        let fetcher = RetryFetcher()
        let factoryCalls = LockIsolated(0)
        let token = LockIsolated("old")
        let client = withDependencies {
            $0.bswNetwork = .init { _ in
                factoryCalls.withValue { $0 += 1 }
                return fetcher
            }
        } operation: {
            ConsumerAPI(environment: TestEnvironment())
        }
        let delegate = RefreshDelegate(token: token)
        client.delegate = delegate
        client.loggingConfiguration = .init(requestBehaviour: .none, responseBehaviour: .none)
        client.customizeRequest = { request in
            var request = request
            request.setValue(token.value, forHTTPHeaderField: "Authorization")
            return request
        }

        #expect(try await client.fetch().value == "retried")
        #expect(factoryCalls.value == 1)
        #expect(await delegate.refreshCount == 1)
        #expect(await fetcher.requests.map { $0.value(forHTTPHeaderField: "Authorization") } == ["old", "new"])
    }

    @Test
    func transportErrorsPropagate() async {
        let client = withDependencies {
            $0.bswNetwork = .init { _ in FailingFetcher() }
        } operation: {
            ConsumerAPI(environment: TestEnvironment())
        }
        client.loggingConfiguration = .init(requestBehaviour: .none, responseBehaviour: .none)
        await #expect(throws: TransportError.offline) {
            try await client.fetch()
        }
    }

    @Test
    func cancelledRequestsDoNotReachTransport() async {
        let fetcher = await makeFetcher(value: "unused")
        let client = withDependencies {
            $0.bswNetwork = .init(fetcher: fetcher)
        } operation: {
            ConsumerAPI(environment: TestEnvironment())
        }
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await client.fetch()
        }
        await #expect(throws: CancellationError.self) {
            try await task.value
        }
        #expect(await fetcher.capturedRequest == nil)
    }

    @Test(arguments: [DependencyContext.test, .preview])
    func unconfiguredTransportFailsOnlyWhenSending(context: DependencyContext) async {
        // Construction outside withKnownIssue verifies there is no failure or live
        // URLSession allocation just from creating a client in a test or preview.
        let client = withDependencies {
            $0 = DependencyValues()
            $0.context = context
        } operation: {
            ConsumerAPI(environment: TestEnvironment())
        }
        client.loggingConfiguration = .init(requestBehaviour: .none, responseBehaviour: .none)
        let receivedError = LockIsolated<NetworkClient.Error?>(nil)
        await withKnownIssue {
            do {
                _ = try await client.fetch()
            } catch {
                receivedError.setValue(error as? NetworkClient.Error)
            }
        }
        #expect(receivedError.value == .unimplemented)
    }
}

private struct Item: Codable, Sendable {
    let value: String
}

private struct TestEnvironment: Environment, Equatable {
    var baseURL = URL(string: "https://example.com")!
    var shouldAllowInsecureConnections = false
}

private final class ConsumerAPI: APIClient, @unchecked Sendable {
    init(environment: any Environment) {
        super.init(environment: environment)
    }

    func fetch() async throws -> Item {
        try await perform(APIClient.Request<Item>(endpoint: HTTPBin.API.ip))
    }
}

private var itemRequest: APIClient.Request<Item> {
    .init(endpoint: HTTPBin.API.ip)
}

private func makeFetcher(value: String) async -> MockNetworkFetcher {
    let fetcher = MockNetworkFetcher()
    await fetcher.setMockedData(mockedData: try! JSONEncoder().encode(Item(value: value)))
    return fetcher
}

// Existing protocol conformers do not need a new Sendable conformance.
private final class LegacyFetcher: APIClientNetworkFetcher {
    func perform(_ request: APIClient.OutboundRequest) async throws -> APIClient.Response {
        .init(data: try JSONEncoder().encode(Item(value: "explicit")), httpResponse: HTTPResponse(status: .ok))
    }
}

private actor RetryFetcher: APIClientNetworkFetcher {
    var requests: [APIClient.OutboundRequest] = []

    func perform(_ request: APIClient.OutboundRequest) async throws -> APIClient.Response {
        requests.append(request)
        if requests.count == 1 {
            return .init(data: Data(), httpResponse: HTTPResponse(status: .unauthorized))
        }
        return .init(data: try JSONEncoder().encode(Item(value: "retried")), httpResponse: HTTPResponse(status: .ok))
    }
}

private actor RefreshDelegate: APIClientDelegate {
    let token: LockIsolated<String>
    var refreshCount = 0

    init(token: LockIsolated<String>) { self.token = token }

    func apiClientDidReceiveUnauthorized(forRequest atPath: String, apiClientID: APIClient.ID) async throws -> Bool {
        refreshCount += 1
        token.setValue("new")
        return true
    }
}

private enum TransportError: Swift.Error, Equatable {
    case offline
}

private struct FailingFetcher: APIClientNetworkFetcher, Sendable {
    func perform(_ request: APIClient.OutboundRequest) async throws -> APIClient.Response {
        throw TransportError.offline
    }
}
