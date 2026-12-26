import TOMLCore
import TOMLTestSupport

// A `toml-test` decoder: reads TOML on stdin, writes tagged JSON on stdout.
// Pass `--toml 1.0` to restrict the accepted syntax to TOML 1.0.

var options = TOMLParseOptions()
let arguments = CommandLine.arguments
if let index = arguments.firstIndex(where: { $0 == "--toml" || $0 == "-toml" }), index + 1 < arguments.count {
    options.version = arguments[index + 1].hasPrefix("1.0") ? .v1_0 : .v1_1
}

let input = StandardIO.readAllStdin()
do {
    let table = try TOMLParser.parse(utf8: input, options: options)
    StandardIO.writeStdout(TaggedJSON.encode(table).serialized())
} catch {
    StandardIO.writeStderr("error: \(error)\n")
    StandardIO.exitProcess(1)
}
