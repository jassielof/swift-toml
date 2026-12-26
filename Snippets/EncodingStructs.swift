// snippet.hide
import TOML

// snippet.show
struct Package: Encodable {
    var name: String
    var version: String
    var authors: [String]
    var released: TOMLLocalDate
    var dependencies: [String: String]
}

let package = Package(
    name: "demo",
    version: "1.2.0",
    authors: ["Ada", "Grace"],
    released: TOMLLocalDate(year: 2024, month: 5, day: 1),
    dependencies: ["toml": "1.0"])

let text = try TOMLEncoder().encode(package)
print(text)
