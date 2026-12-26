# ``TOML``

A complete, spec-compliant TOML 1.0 / 1.1 library for Swift.

## Overview

`import TOML` gives you everything:

- **TOMLCore** — the parser, the value model (`TOMLValue`, `TOMLTable`, date and time types) and the serializer.
- **TOMLCoding** — `TOMLEncoder` and `TOMLDecoder` for `Codable` types.

Both modules can also be imported on their own. `TOMLCore` has no dependencies beyond the
Swift standard library.

```swift
import TOML

struct Config: Codable { var title: String; var port: Int }

let config = try TOMLDecoder().decode(Config.self, from: "title = 'demo'\nport = 8080")
print(try TOMLEncoder().encode(config))
```

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:ParsingDocuments>
- <doc:CodableSupport>
- <doc:SpecificationCompliance>
