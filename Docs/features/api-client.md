# APIClient

`APIClient` is the package's typed REST client layer. Consumers define an `APIClient.Environment`, describe calls with `APIClient.Endpoint`, and execute `Request<T>` values through `APIClient.perform`.

## Core Contracts

- `APIClient.Environment` provides `baseURL` and `shouldAllowInsecureConnections`.
- `APIClient.Endpoint` provides request path, method, parameters, encoding, headers, timeout and optional upload file.
- `Request<T>` binds an endpoint to a decoder and a response validator.
- `APIClientNetworkFetcher` abstracts network transport so tests can avoid real `URLSession` calls.
- `APIClientDelegate` handles unauthorized responses and receives decoded HTTP errors.
- `MockNetworkFetcher` provides a package test double for configured response data/status and request capture.

## Request Flow

1. `Router` builds an `OutboundRequest` from `APIClient.Environment` and `APIClient.Endpoint`.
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
- File upload uses `APIClient.Endpoint.fileToUpload` and keeps an iOS background task alive when UIKit is available.
- `setCustomUserAgent(_:)` overrides the generated user-agent string.

## Operational Notes

Logging is configurable for requests and responses. Response errors try to preserve server-provided details, including the `bsw_server_error_message` payload key.

`APIClient.Environment.shouldAllowInsecureConnections` is used by the session delegate to accept server trust challenges for explicitly insecure environments.

The environment protocol is nested under `APIClient`. Consumers migrating from the former top-level `Environment` must qualify conformances and type references as `APIClient.Environment`. The `Sendable` requirement, `routeURL(_:)` helper and default secure-connection policy are unchanged.

The endpoint protocol is also nested under `APIClient`. Consumers migrating from the former top-level `Endpoint` must use `APIClient.Endpoint` for conformances and type references. Its requirements and defaults are unchanged. `HTTPMethod`, `HTTPParameterEncoding` and `HTTPHeaders` remain top-level types.

For tests, prefer `MockNetworkFetcher` or an injected `APIClientNetworkFetcher` over live networking.
