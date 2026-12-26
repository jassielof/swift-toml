#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#elseif canImport(Musl)
    import Musl
#elseif canImport(ucrt)
    import ucrt
#endif

/// Minimal binary stdin/stdout/stderr helpers that avoid linking Foundation
/// into the `toml-test` executables.
public enum StandardIO {
    #if os(Windows)
        private static var stdinFile: UnsafeMutablePointer<FILE>? { __acrt_iob_func(0) }
        private static var stdoutFile: UnsafeMutablePointer<FILE>? { __acrt_iob_func(1) }
        private static var stderrFile: UnsafeMutablePointer<FILE>? { __acrt_iob_func(2) }
    #else
        private static var stdinFile: UnsafeMutablePointer<FILE>? { stdin }
        private static var stdoutFile: UnsafeMutablePointer<FILE>? { stdout }
        private static var stderrFile: UnsafeMutablePointer<FILE>? { stderr }
    #endif

    public static func readAllStdin() -> [UInt8] {
        let stream = stdinFile
        #if os(Windows)
            _ = _setmode(_fileno(stream), _O_BINARY)
        #endif
        var result: [UInt8] = []
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            let count = fread(&buffer, 1, buffer.count, stream)
            if count > 0 {
                result.append(contentsOf: buffer[..<count])
            }
            if count < buffer.count {
                break
            }
        }
        return result
    }

    public static func writeStdout(_ text: String) {
        let stream = stdoutFile
        #if os(Windows)
            _ = _setmode(_fileno(stream), _O_BINARY)
        #endif
        var text = text
        text.withUTF8 { buffer in
            if let base = buffer.baseAddress, !buffer.isEmpty {
                _ = fwrite(base, 1, buffer.count, stream)
            }
        }
        fflush(stream)
    }

    public static func writeStderr(_ text: String) {
        let stream = stderrFile
        var text = text
        text.withUTF8 { buffer in
            if let base = buffer.baseAddress, !buffer.isEmpty {
                _ = fwrite(base, 1, buffer.count, stream)
            }
        }
        fflush(stream)
    }

    public static func exitProcess(_ code: Int32) -> Never {
        #if os(Windows)
            ucrt.exit(code)
        #elseif canImport(Darwin)
            Darwin.exit(code)
        #elseif canImport(Glibc)
            Glibc.exit(code)
        #elseif canImport(Musl)
            Musl.exit(code)
        #endif
    }
}
