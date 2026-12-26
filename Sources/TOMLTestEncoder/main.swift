import TOMLCore
import TOMLTestSupport

// A `toml-test` encoder: reads tagged JSON on stdin, writes TOML on stdout.

let input = StandardIO.readAllStdin()
do {
    let table = try TaggedJSON.decodeTable(JSON.parse(input))
    StandardIO.writeStdout(try TOMLSerializer.serialize(table))
} catch {
    StandardIO.writeStderr("error: \(error)\n")
    StandardIO.exitProcess(1)
}
