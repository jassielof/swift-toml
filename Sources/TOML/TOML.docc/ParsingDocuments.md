# Parsing Documents

Work with the dynamic value model, dates and times, and parse errors.

## Reading values

``TOMLParser/parse(_:options:)`` returns a ``TOMLTable``. Every value is a ``TOMLValue``,
an enumeration with a case for each TOML type. Use pattern matching or the optional typed accessors
(`stringValue`, `integerValue`, `tableValue`, …). `value[path: "a", "b"]` follows nested tables.

@Snippet(path: "TOML/Snippets/ReadingValues")

Tables remember insertion order. TOML integers are `Int64`; floats are `Double` and keep
special values such as `inf` and `nan`.

## Dates and times

TOML has four date-time types, each with its own Swift type:
``TOMLOffsetDateTime``, ``TOMLLocalDateTime``, ``TOMLLocalDate`` and ``TOMLLocalTime``.
They have no dependency on Foundation.

@Snippet(path: "TOML/Snippets/DateTimes")

## Errors and versions

Parsing throws a ``TOMLParseError`` with the failure category, a message and a 1-based
line and column. Pass ``TOMLParseOptions`` to pick the specification version
(``TOMLVersion/v1_0`` or ``TOMLVersion/v1_1``, the default) or to change the nesting limit that
protects the stack against hostile input.

@Snippet(path: "TOML/Snippets/ErrorHandling")

## Performance notes

The parser scans UTF-8 bytes directly, avoids intermediate token streams, only allocates
when a string contains escapes, and never recurses deeper than
``TOMLParseOptions/maximumNestingDepth``.
