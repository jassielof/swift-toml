// snippet.hide
import TOML

// snippet.show
// Build a document with literals...
var document: TOMLTable = [
    "title": "Generated",
    "ports": [80, 443],
]

// ...and edit it like a dictionary. Insertion order is preserved.
document["debug"] = false
document["server"] = ["host": "localhost", "port": 8080]

// Serialize it. Output is deterministic and parses back to an equal table.
let text = try TOMLSerializer.serialize(document)
print(text)

let reparsed = try TOMLParser.parse(text)
print(reparsed == document)   // true
