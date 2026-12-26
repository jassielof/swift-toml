# ``TOMLCore``

The TOML value model, a strict and fast parser, and a serializer.

## Overview

`TOMLCore` depends only on the Swift standard library. Parse text with
``TOMLParser``, inspect the resulting ``TOMLTable`` and ``TOMLValue``, edit it, and write it
back with ``TOMLSerializer``.

```swift
let table = try TOMLParser.parse("name = 'demo'\nports = [80, 443]")
print(table["name"]?.stringValue ?? "")
```

The parser implements TOML 1.0.0 and 1.1.0 (selectable through
``TOMLParseOptions/version``) and passes the complete official
[toml-test](https://github.com/toml-lang/toml-test) suite.

## Topics

### Parsing

- ``TOMLParser``
- ``TOMLParseOptions``
- ``TOMLVersion``
- ``TOMLParseError``
- ``TOMLErrorKind``

### Values

- ``TOMLValue``
- ``TOMLTable``

### Dates and times

- ``TOMLLocalDate``
- ``TOMLLocalTime``
- ``TOMLLocalDateTime``
- ``TOMLOffsetDateTime``

### Serializing

- ``TOMLSerializer``
- ``TOMLSerializationOptions``
- ``TOMLSerializationError``
