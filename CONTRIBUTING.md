# Contributing

## Prerequisites

### Install Swift

Install Swift through Xcode from the MacOS store, or if you don't want to install Xcode download Swift from [here](https://www.swift.org/download/).

## Build the SDK and Install Dependencies

Xcode will automatically download all of the necessary dependencies on build. If you're not using Xcode, the following command will download dependencies:

```shell
swift build
```

## Running Locally

The `IntegrationTester` project is a small sample iOS app that shows examples of integrating `BasisTheoryElements` modules. By following the instructions below, you're able to run all tests and examples:

1. Ensure `IntegrationTester` scheme is set
2. Pick an iOS simulator to run
3. Copy the contents `Env.plist.example` to a `Env.plist` file in the same directory and replace all necessary secrets.

   1. The `privateBtApiKey` should have `token:read` permissions with a `reveal` transform, and the `btApiKey` should be a public key with `token:create` permissions
   2. `proxyKey` should have the `destination_url` set to `https://echo.basistheory.com/post` with `require_auth` set to `true`
   3. `proxyKeyNoAuth` should have the `destination_url` set to `https://echo.basistheory.com/get` with `require_auth` set to `false`
   4. `prodBtApiKey` and `privateProdBtApiKey` can be found in the shared vault on 1Pass under "iOS Card Reveal API keys"

4. Run the app! 🎉

## Running tests

Unit tests are under `IntegrationTester/UnitTests` and acceptance tests are under `IntegrationTester/AcceptanceTests`.

## Publishing a beta

A beta is a build of a branch that customers can install before the stable release. Run the **Publish Beta** workflow (Actions, Publish Beta, Run workflow) on `master`, name the branch, and give a prerelease identifier such as `beta.1`. The workflow then:

1. derives the version the branch's commits call for, with the same rules as a release, and refuses a branch with nothing to release;
2. names the beta `<version>-<identifier>`, for example `6.1.0-beta.1`, and refuses an identifier that is already tagged;
3. writes that version to `BasisTheoryElements.swift` on a commit only the tag reaches, and pushes the annotated tag.

Nothing is committed to the branch or to `master`, the CHANGELOG is untouched and the next stable release is exactly as it was, because releases ignore prerelease tags. A second beta of the same base takes the next identifier, `beta.2`; a tag is never moved.

Customers pin a beta by exact version, since `from:` and `upToNextMinor` ranges never resolve to a prerelease:

```swift
.package(url: "https://github.com/Basis-Theory/ios-elements", exact: "6.1.0-beta.1")
```
