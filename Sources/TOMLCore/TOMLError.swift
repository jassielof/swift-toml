/// The category of a ``TOMLParseError``.
public enum TOMLErrorKind: Sendable, Hashable {
    /// The input is not valid UTF-8.
    case invalidUTF8
    /// A byte or token appeared where it is not allowed.
    case unexpectedToken
    /// The input ended in the middle of a construct.
    case unexpectedEndOfInput
    /// A key is malformed.
    case invalidKey
    /// A string contains an unknown or malformed escape sequence.
    case invalidEscape
    /// A string contains an invalid Unicode scalar value.
    case invalidUnicodeScalar
    /// A number is malformed or out of range.
    case invalidNumber
    /// A date or time is malformed or out of range.
    case invalidDateTime
    /// A key or table was defined more than once, or a definition conflicts with an earlier one.
    case duplicateDefinition
    /// Arrays or inline tables are nested beyond ``TOMLParseOptions/maximumNestingDepth``.
    case nestingTooDeep
}

/// An error produced while parsing TOML text.
///
/// Positions are 1-based; `column` counts Unicode scalars, not bytes.
public struct TOMLParseError: Error, Sendable, Hashable, CustomStringConvertible {
    public var kind: TOMLErrorKind
    public var message: String
    /// Byte offset into the UTF-8 input.
    public var offset: Int
    public var line: Int
    public var column: Int

    public init(kind: TOMLErrorKind, message: String, offset: Int, line: Int, column: Int) {
        self.kind = kind
        self.message = message
        self.offset = offset
        self.line = line
        self.column = column
    }

    public var description: String { "\(line):\(column): \(message)" }
}

/// An error produced while serializing values to TOML.
public enum TOMLSerializationError: Error, Sendable, Hashable, CustomStringConvertible {
    /// A date or time component is out of range.
    case invalidDateTime(String)

    public var description: String {
        switch self {
        case .invalidDateTime(let text): "invalid date or time: \(text)"
        }
    }
}
