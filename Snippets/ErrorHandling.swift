// snippet.hide
import TOML

// snippet.show
let broken = """
    name = "ok"
    ports = [1,,2]
    """

do {
    _ = try TOMLParser.parse(broken)
} catch {
    // Errors carry a kind, a message and a 1-based position.
    print("line \(error.line), column \(error.column): \(error.message)")
    print(error.kind)
}

// Choose which version of the specification to accept.
let strict = TOMLParseOptions(version: .v1_0)
let modern = """
    point = {
      x = 1,
      y = 2,   # TOML 1.1 allows newlines and trailing commas
    }
    """
print((try? TOMLParser.parse(modern, options: strict)) == nil)   // true
print((try? TOMLParser.parse(modern)) != nil)                    // true
