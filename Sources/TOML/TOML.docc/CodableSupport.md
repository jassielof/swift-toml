# Codable Support

Decode TOML into your own types and encode them back.

## Decoding

@Snippet(path: "TOML/Snippets/DecodingStructs")

- Tables map to keyed containers and arrays to unkeyed containers.
- Integers decode into any fixed-width integer that can hold the value; out-of-range values throw
  a `DecodingError`.
- `Double` and `Float` accept both floats and integers.
- TOML has no `null`, so optional properties are `nil` when a key is absent.
- ``TOMLLocalDate``, ``TOMLLocalTime``, ``TOMLLocalDateTime`` and ``TOMLOffsetDateTime`` decode
  natively. With Foundation available, `Date` decodes from an offset date-time.
- ``TOMLValue`` and ``TOMLTable`` can be used as fields to keep part of a document dynamic.

## Encoding

@Snippet(path: "TOML/Snippets/EncodingStructs")

The top-level value must encode to a table. `nil` optionals are omitted. Arrays of tables are written
as `[[array]]` sections by default; set ``TOMLSerializationOptions/useArrayTableSyntax`` to
`false` for inline arrays instead.
