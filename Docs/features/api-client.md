# APIClient

`APIClient` is the package's typed REST client layer. Consumers define an `Environment`, describe calls with `Endpoint`, and execute `Request<T>` values through `APIClient.perform`.

## Core Contracts

- `Environment` provides `baseURL` and `shouldAllowInsecureConnections`.
- `Endpoint` provides request path, method, parameters, encoding, headers, timeout and optional upload file.
- `Request<T>` binds an endpoint to a decoder and a response validator.
- `APIClientNetworkFetcher` abstracts network transport so tests can avoid real `URLSession` calls.
- `APIClientDelegate` handles unauthorized responses and receives decoded HTTP errors.
- `MockNetworkFetcher` provides a package test double for configured response data/status and request capture.
- `NetworkClient` supplies the scoped default transport factory through `DependencyValues.bswNetwork`.

## Scoped Transport Overrides

`APIClient(environment:networkFetcher:)` keeps its existing signature. An explicitly supplied fetcher always wins and bypasses dependency lookup. When the argument is nil, the initializer resolves `bswNetwork.makeFetcher(environment)` once and retains that transport for the client's lifetime. This also applies to subclasses that call `super.init` without an explicit transport.

```swift
import BSWFoundation
import Dependencies

let fetcher = MockNetworkFetcher()
await fetcher.setMockedData(mockedData: responseData)

let client = withDependencies {
    $0.bswNetwork = .init(fetcher: fetcher)
} operation: {
    APIClient(environment: environment)
}

// Requests made by this client continue to use fetcher after the scope ends.
```

The `fetcher:` convenience initializer accepts Sendable conformers, including the actor-based `MockNetworkFetcher`. The existing `APIClientNetworkFetcher` protocol does not gain a Sendable requirement; non-Sendable implementations remain supported through explicit initializer injection. A custom `NetworkClient(makeFetcher:)` can create separate transports or select them by environment.

The live factory retains the existing URLSession configuration, session delegate, and environment-specific insecure-connection policy. It creates a session per client; there is no global shared session. Platforms without URLSession still need either an explicit fetcher or an overridden factory.

Tests and previews default to `NetworkClient.unimplemented`. Constructing a client does not report an issue or create a URLSession. Sending a request through that transport reports an issue and throws `NetworkClient.Error.unimplemented`, preventing accidental real network traffic. Integration tests that intentionally use live networking must select `.live` explicitly. Create clients inside the override scope; changing dependencies later does not redirect existing clients.

Both typed and raw requests, uploads, and unauthorized retries use the captured transport. Request customization, validation, decoding, error mapping, and cancellation remain in `APIClient` and keep their existing behavior.

## Request Flow

1. `Router` builds an `OutboundRequest` from `Environment` and `Endpoint`.
2. `APIClient.customizeRequest` optionally customizes the request asynchronously, for example
   to add auth headers or obtain an integrity proof. It returns the request unchanged by default.
   If it throws, the fetcher does not send the request.
3. The configured fetcher sends the request or file upload.
4. The response is validated.
5. Data is decoded into the requested `Decodable` type.
6. A `401` can give the delegate one opportunity to refresh auth and retry when the request allows unauthorized retry. Customization runs again for the retry.

## Request Variants

- `perform(_:)` validates and decodes typed responses.
- `performSimpleRequest(forEndpoint:)` returns the raw `APIClient.Response`.
- File upload uses `Endpoint.fileToUpload` and keeps an iOS background task alive when UIKit is available.
- `setCustomUserAgent(_:)` overrides the generated user-agent string.

## Operational Notes

Logging is configurable for requests and responses. Response errors try to preserve server-provided details, including the `bsw_server_error_message` payload key.

`Environment.shouldAllowInsecureConnections` is used by the session delegate to accept server trust challenges for explicitly insecure environments.

For tests, use `MockNetworkFetcher` through explicit injection or a scoped `bswNetwork` override. Select `.live` explicitly for integration tests that intentionally make real requests.
