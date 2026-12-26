# TOML

[![CI](https://github.com/jassielof/swift-toml/actions/workflows/ci.yml/badge.svg)](https://github.com/jassielof/swift-toml/actions/workflows/ci.yml)

A fast, strict, spec-compliant [TOML](https://toml.io) 1.0 / 1.1 library for Swift 6.

## Modules

| Module | Description |
| --- | --- |
| `TOML` | Umbrella module re-exporting `TOMLCore` and `TOMLCoding`. |
| `TOMLCore` | Zero-dependency parser, serializer, `TOMLValue`, `TOMLTable`, and date/time types. |
| `TOMLCoding` | `TOMLDecoder` and `TOMLEncoder` for `Codable` types. |

## Installation

Add the package to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/jassielof/swift-toml", from: "0.1.0"),
]
```

Then add `TOML` (or `TOMLCore` / `TOMLCoding`) to your target dependencies.

## Documentation & Examples

- **Documentation**: See the DocC catalogs in `Sources/` or the published [documentation site](https://jassielof.github.io/swift-toml/documentation/toml/).
- **Examples**: Runnable examples are in [`Snippets/`](Snippets).
- **Contributing**: Building, testing, and conformance instructions are in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MPL-2.0](LICENSE)
