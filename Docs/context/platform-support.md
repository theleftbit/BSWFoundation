# Platform Support

`BSWFoundation` is Apple-first and has an explicit Skip/Android path for the subset that can run without Apple-only frameworks.

Persistence dependency overrides use native Swift `swift-dependencies` on Apple and Skip/Android. Both platforms have in-memory test clients; live storage continues to use the platform-specific defaults and keychain implementations. See [persistence](../features/persistence.md) for namespace and type-support differences.

Networking exposes the same scoped `bswNetwork` transport factory across platforms. Its live implementation retains the platform's existing URLSession support and session delegate behavior. An explicit or scoped custom fetcher is required where URLSession is unavailable; the test/preview fallback never uses live networking. See [APIClient](../features/api-client.md).

## Apple Platforms

The package declares iOS, tvOS, macOS, Mac Catalyst and watchOS support in `Package.swift`. The dependency condition also includes visionOS for Apple-only dependencies, but `visionOS` is not currently listed as a minimum package platform. Apple OS-only functionality is guarded with `#if os(anyAppleOS)` or framework availability checks.

Apple-specific areas include:

- `AuthStorage`, backed by `KeychainAccess`. The JWT decoding helpers in the same file are currently included in this AppleOS-only guard.
- `LocationFetcher`, backed by CoreLocation.
- `ProgressObserver`, backed by Foundation KVO.
- `Throttler`, backed by Dispatch.
- `UIApplication.isRunningTests`, available only on iOS.
- `KeychainAccess` is used only on Apple platforms through a target dependency condition.

## Android Via Skip

When `SKIP_ENABLED` is present, the package adds Skip dependencies and Android-specific imports:

- `skip-fuse`
- `skip-keychain`
- `FoundationEssentials`
- `FoundationNetworking`
- `FoundationInternationalization`
- Android logging and platform APIs where needed.

The README states that all features except `AuthStorage` and `LocationFetcher` are intended to be available on Android. `KeychainBacked` uses `SkipKeychain` on Android when Skip dependencies are enabled. The JWT helpers currently live under the `AuthStorage.swift` Apple OS guard, so their intended Android availability should be clarified before relying on them from Skip code.

## Compatibility Rule

New shared APIs should compile on all declared Apple platforms unless intentionally guarded. New APIs meant to be available on Android should avoid AppleOS-only dependencies or provide Android-specific branches.
