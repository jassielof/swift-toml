// snippet.hide
import TOML

// snippet.show
struct Database: Decodable {
    var host: String
    var port: Int
    var replicas: [String] = []
}

struct AppConfig: Decodable {
    var name: String
    var debug: Bool?
    var database: Database
}

let toml = """
    name = "my-app"

    [database]
    host = "db.internal"
    port = 5432
    replicas = ["r1", "r2"]
    """

let config = try TOMLDecoder().decode(AppConfig.self, from: toml)
print(config.name, config.database.host, config.database.port)
print(config.debug ?? false)   // absent keys decode as nil for optionals
