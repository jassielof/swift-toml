// snippet.hide
import TOML

// snippet.show
let source = """
    title = "TOML Example"

    [owner]
    name = "Tom Preston-Werner"

    [database]
    ports = [8000, 8001, 8002]
    enabled = true
    """

// Parse a document into a `TOMLTable`.
let document = try TOMLParser.parse(source)

// Navigate it with subscripts and typed accessors.
print(document["title"]?.stringValue ?? "untitled")
print(document[path: "owner", "name"]?.stringValue ?? "unknown")
print(document[path: "database", "ports"]?.arrayValue?.count ?? 0)
