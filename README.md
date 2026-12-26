# TOML

[![CI](https://github.com/jassielof/swift-toml/actions/workflows/ci.yml/badge.svg)](https://github.com/jassielof/swift-toml/actions/workflows/ci.yml)

A fast, strict and complete [TOML](https://toml.io) library for Swift 6, ported from
[toml-zig](https://github.com/jassielof/toml-zig).

- **Spec compliant** – TOML 1.0.0 and 1.1.0, verified against the official
  [toml-test](https://github.com/toml-lang/toml-test) suite.
- **Fast** – scans UTF-8 bytes directly, allocates only when strings contain escapes, bounded recursion.
- **Modern Swift** – typed throws, Swift Testing, strict concurrency (`Sendable` everywhere), no Foundation in the core.
- **Two levels of API** – a dynamic value model (`TOMLValue`, `TOMLTable`) and `Codable` support.

## Modules

| Import        | Contents                                                              |
| ------------- | --------------------------------------------------------------------- |
| `TOML`        | Everything below.                                                     |
| `TOMLCore`    | Parser, serializer, `TOMLValue`, `TOMLTable`, date and time types.    |
| `TOMLCoding`  | `TOMLEncoder` and `TOMLDecoder` for `Codable` types.                  |

## Installation

```swift
.package(url: "https://github.com/jassielof/swift-toml", from: "0.1.0")
// then: .product(name: "TOML", package: "swift-toml")
```

## Usage

```swift
import TOML

// Dynamic access
let table = try TOMLParser.parse("""
    title = "demo"
    [server]
    port = 8080
    """)
print(table[path: "server", "port"]?.integerValue ?? 0)   // 8080

// Codable
struct Config: Codable { var title: String; var server: Server }
struct Server: Codable { var port: Int }

let config = try TOMLDecoder().decode(Config.self, from: """
    title = "demo"
    [server]
    port = 8080
    """)
print(try TOMLEncoder().encode(config))
```

More runnable examples live in [`Snippets/`](Snippets) (run any of them with `swift run ParsingBasics`,
etc.), and the DocC documentation covers each topic in depth:

```sh
swift package --disable-sandbox preview-documentation --target TOML
```

## Choosing a TOML version

```swift
try TOMLParser.parse(text, options: .init(version: .v1_0))   // strict 1.0
try TOMLParser.parse(text)                                   // 1.1 (default)
```

## Testing

```sh
swift test
```

runs unit tests plus the vendored toml-test fixtures (`Tests/Fixtures`). To run the upstream runner
against the real executables:

```sh
swift build -c release
toml-test test -toml 1.1 \
  -decoder .build/release/toml-test-decoder \
  -encoder .build/release/toml-test-encoder
```

## License

[MPL-2.0](LICENSE).
