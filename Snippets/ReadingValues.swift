// snippet.hide
import TOML

// snippet.show
let table = try TOMLParser.parse(
    """
    name = "example"
    retries = 3
    ratio = 0.75
    verbose = false
    servers = ["alpha", "beta"]

    [limits]
    cpu = 4
    """)

// Pattern match when you need to branch on the type...
for (key, value) in table {
    switch value {
    case .string(let text): print("\(key) is the string \(text)")
    case .integer(let number): print("\(key) is the integer \(number)")
    case .float(let number): print("\(key) is the float \(number)")
    case .boolean(let flag): print("\(key) is the boolean \(flag)")
    case .array(let items): print("\(key) is an array of \(items.count) items")
    case .table(let nested): print("\(key) is a table with keys \(nested.keys)")
    default: print("\(key) is a \(value.typeName)")
    }
}

// ...or use optional typed accessors when you know what to expect.
let retries = table["retries"]?.integerValue ?? 1
let cpu = table[path: "limits", "cpu"]?.integerValue ?? 1
print(retries + cpu)
