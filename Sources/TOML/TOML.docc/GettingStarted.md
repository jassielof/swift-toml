# Getting Started

Add the package and parse your first document.

## Add the dependency

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/jassielof/swift-toml", from: "0.1.0"),
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "TOML", package: "swift-toml"),
    ]),
]
```

Depend on `TOMLCore` alone if you do not need `Codable` support, or on `TOMLCoding` for
the encoder and decoder (it brings `TOMLCore` along).

## Parse a document

@Snippet(path: "TOML/Snippets/ParsingBasics")

## Build and write a document

@Snippet(path: "TOML/Snippets/BuildAndSerialize")

## Next steps

- <doc:ParsingDocuments> covers value access, dates and errors.
- <doc:CodableSupport> shows how to map TOML onto your own types.
