import Dependencies

/// Creates the default transport captured by an ``APIClient`` at initialization.
///
/// Override `DependencyValues.bswNetwork` to control clients that do not receive an
/// explicit `networkFetcher`. Explicit fetchers always take precedence.
public struct NetworkClient: Sendable {
    /// Creates a transport for the client's environment, including its TLS policy.
    public var makeFetcher: @Sendable (any Environment) -> any APIClientNetworkFetcher

    public init(
        makeFetcher: @escaping @Sendable (any Environment) -> any APIClientNetworkFetcher
    ) {
        self.makeFetcher = makeFetcher
    }

    /// Shares one sendable transport among clients constructed in the override scope.
    /// Existing non-Sendable fetchers can still be passed explicitly to `APIClient`.
    public init<Fetcher: APIClientNetworkFetcher & Sendable>(fetcher: Fetcher) {
        self.makeFetcher = { _ in fetcher }
    }

    /// Uses the existing environment-specific URLSession transport where available.
    public static let live = Self { environment in
        APIClient.makeDefaultNetworkFetcher(environment: environment)
    }

    /// Prevents unconfigured tests and previews from making network requests.
    /// Constructing a client is allowed; sending a request reports an issue and throws.
    public static let unimplemented = Self { _ in UnimplementedNetworkFetcher() }

    public enum Error: Swift.Error, Sendable, Equatable {
        /// A request was sent without configuring a test or preview transport.
        case unimplemented
    }
}

public extension DependencyValues {
    /// Default transport factory captured when an API client has no explicit fetcher.
    var bswNetwork: NetworkClient {
        get { self[NetworkClientKey.self] }
        set { self[NetworkClientKey.self] = newValue }
    }
}

private enum NetworkClientKey: DependencyKey {
    static let liveValue = NetworkClient.live
    static let testValue = NetworkClient.unimplemented
    static let previewValue = NetworkClient.unimplemented
}

private struct UnimplementedNetworkFetcher: APIClientNetworkFetcher, Sendable {
    func perform(_ request: APIClient.OutboundRequest) async throws -> APIClient.Response {
        reportIssue(
            "Unimplemented network request. Override 'bswNetwork' before constructing the APIClient, or pass an explicit networkFetcher."
        )
        throw NetworkClient.Error.unimplemented
    }
}
