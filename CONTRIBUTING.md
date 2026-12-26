# Contributing

## Prerequisites

- Swift 6.0 or newer
- Optional: Go and [`toml-test`](https://github.com/toml-lang/toml-test) (`go install github.com/toml-lang/toml-test/v2/cmd/toml-test@latest`) to run the upstream conformance CLI directly.

## Building & Testing

Build the package and run all unit and vendored conformance tests:

```sh
swift build --build-tests
swift test
```

Run any runnable example in `Snippets/`:

```sh
swift run ParsingBasics
```

## Official `toml-test` Suite

Build the release decoder and encoder executables and run `toml-test` for TOML 1.0 and 1.1:

```sh
swift build -c release --product toml-test-decoder
swift build -c release --product toml-test-encoder

BIN="$(swift build -c release --show-bin-path)"
toml-test test -toml 1.0 \
  -decoder "$BIN/toml-test-decoder --toml 1.0" \
  -encoder "$BIN/toml-test-encoder"

toml-test test -toml 1.1 \
  -decoder "$BIN/toml-test-decoder --toml 1.1" \
  -encoder "$BIN/toml-test-encoder"
```

## Documentation

Preview the DocC documentation locally (macOS and Linux):

```sh
swift package --disable-sandbox preview-documentation --target TOML
```

Build the static combined documentation site:

```sh
swift package --allow-writing-to-directory ./docs \
  generate-documentation \
  --enable-experimental-combined-documentation \
  --target TOML --target TOMLCore --target TOMLCoding \
  --disable-indexing --transform-for-static-hosting \
  --hosting-base-path swift-toml --output-path ./docs
```
