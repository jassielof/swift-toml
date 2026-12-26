# Specification Compliance

How the library is verified against the TOML specification.

## Versions

Both TOML 1.0.0 and 1.1.0 are implemented. TOML 1.1 adds, and ``TOMLVersion/v1_0`` rejects:

- the `\e` and `\xHH` string escapes,
- seconds being optional in times (`07:32`),
- newlines, comments and trailing commas inside inline tables.

## Test suite

The repository vendors the official [toml-test](https://github.com/toml-lang/toml-test)
fixtures (`Tests/Fixtures`) and runs every applicable valid and invalid case for both
versions, plus serialization round trips, using Swift Testing (`swift test`).

Continuous integration also builds the `toml-test-decoder` and `toml-test-encoder` executables
and runs the upstream `toml-test` binary against them:

```sh
swift build -c release
toml-test test -toml 1.1 \
  -decoder ".build/release/toml-test-decoder" \
  -encoder ".build/release/toml-test-encoder"
```

## Deliberate behaviour

- Multi-line strings normalise `\r\n` to `\n`.
- A leading UTF-8 byte-order mark is ignored.
- Leap seconds (`:60`) are accepted, as permitted by RFC 3339.
- Fractional seconds beyond nanosecond precision are truncated.
