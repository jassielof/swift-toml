import TOMLCore

#if canImport(Foundation)
    import Foundation
#endif

/// Decodes `Decodable` values from TOML.
///
/// ```swift
/// struct Config: Decodable { var title: String; var port: Int }
/// let config = try TOMLDecoder().decode(Config.self, from: "title = 'demo'\nport = 8080")
/// ```
///
/// Mapping rules:
/// - TOML tables decode to keyed containers, arrays to unkeyed containers.
/// - Integers decode into any `FixedWidthInteger` that can represent the value exactly.
/// - `Double` and `Float` accept floats and integers.
/// - TOML has no `null`; optional properties are `nil` when their key is absent.
/// - ``TOMLLocalDate``, ``TOMLLocalTime``, ``TOMLLocalDateTime``,
///   ``TOMLOffsetDateTime``, ``TOMLValue`` and ``TOMLTable`` decode natively, and so does
///   Foundation's `Date` (from an offset date-time).
public struct TOMLDecoder: Sendable {
    /// Options passed to the underlying parser.
    public var parseOptions: TOMLParseOptions

    public init(parseOptions: TOMLParseOptions = .init()) {
        self.parseOptions = parseOptions
    }

    /// Parses `text` and decodes a value of the given type.
    public func decode<T: Decodable>(_ type: T.Type = T.self, from text: String) throws -> T {
        try decode(type, from: TOMLParser.parse(text, options: parseOptions))
    }

    /// Parses UTF-8 `bytes` and decodes a value of the given type.
    public func decode<T: Decodable>(_ type: T.Type = T.self, from bytes: [UInt8]) throws -> T {
        try decode(type, from: TOMLParser.parse(utf8: bytes, options: parseOptions))
    }

    /// Decodes a value of the given type from an already-parsed table.
    public func decode<T: Decodable>(_ type: T.Type = T.self, from table: TOMLTable) throws -> T {
        try DecoderImpl.unbox(.table(table), as: type, path: [])
    }
}

// MARK: - Implementation

struct AnyCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int?
    init(_ string: String) { stringValue = string }
    init?(stringValue: String) { self.stringValue = stringValue }
    init(index: Int) {
        stringValue = "Index \(index)"
        intValue = index
    }
    init?(intValue: Int) {
        stringValue = "Index \(intValue)"
        self.intValue = intValue
    }
}

private func mismatch<T>(_ type: T.Type, _ value: TOMLValue, _ path: [any CodingKey]) -> DecodingError {
    .typeMismatch(
        type, .init(codingPath: path, debugDescription: "expected \(type) but found a TOML \(value.typeName)"))
}

private final class DecoderImpl: Decoder {
    let value: TOMLValue
    let codingPath: [any CodingKey]
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    init(_ value: TOMLValue, path: [any CodingKey]) {
        self.value = value
        self.codingPath = path
    }

    static func unbox<T: Decodable>(
        _ value: TOMLValue, as type: T.Type, path: [any CodingKey]
    ) throws -> T {
        if let special = try unboxSpecial(value, as: type, path: path) { return special }
        return try T(from: DecoderImpl(value, path: path))
    }

    private static func unboxSpecial<T>(
        _ value: TOMLValue, as type: T.Type, path: [any CodingKey]
    ) throws -> T? {
        if type == TOMLValue.self { return value as? T }
        if type == TOMLTable.self {
            guard case .table(let t) = value else { throw mismatch(type, value, path) }
            return t as? T
        }
        if type == TOMLLocalDate.self {
            guard case .localDate(let v) = value else { throw mismatch(type, value, path) }
            return v as? T
        }
        if type == TOMLLocalTime.self {
            guard case .localTime(let v) = value else { throw mismatch(type, value, path) }
            return v as? T
        }
        if type == TOMLLocalDateTime.self {
            guard case .localDateTime(let v) = value else { throw mismatch(type, value, path) }
            return v as? T
        }
        if type == TOMLOffsetDateTime.self {
            guard case .offsetDateTime(let v) = value else { throw mismatch(type, value, path) }
            return v as? T
        }
        #if canImport(Foundation)
            if type == Date.self {
                guard case .offsetDateTime(let v) = value else { throw mismatch(type, value, path) }
                let date = Date(
                    timeIntervalSince1970: Double(v.unixSeconds) + Double(v.time.nanosecond) / 1e9)
                return date as? T
            }
        #endif
        return nil
    }

    // MARK: Primitive helpers

    static func bool(_ v: TOMLValue, _ path: [any CodingKey]) throws -> Bool {
        guard case .boolean(let b) = v else { throw mismatch(Bool.self, v, path) }
        return b
    }

    static func string(_ v: TOMLValue, _ path: [any CodingKey]) throws -> String {
        guard case .string(let s) = v else { throw mismatch(String.self, v, path) }
        return s
    }

    static func double(_ v: TOMLValue, _ path: [any CodingKey]) throws -> Double {
        switch v {
        case .float(let d): return d
        case .integer(let i): return Double(i)
        default: throw mismatch(Double.self, v, path)
        }
    }

    static func float(_ v: TOMLValue, _ path: [any CodingKey]) throws -> Float {
        Float(try double(v, path))
    }

    static func integer<T: FixedWidthInteger>(
        _ v: TOMLValue, _ type: T.Type, _ path: [any CodingKey]
    ) throws -> T {
        guard case .integer(let i) = v else { throw mismatch(type, v, path) }
        guard let r = T(exactly: i) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: path, debugDescription: "\(i) does not fit in \(type)"))
        }
        return r
    }

    // MARK: Decoder

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        guard case .table(let table) = value else {
            throw mismatch([String: Any].self, value, codingPath)
        }
        return KeyedDecodingContainer(KeyedContainer<Key>(table: table, path: codingPath))
    }

    func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
        guard case .array(let items) = value else { throw mismatch([Any].self, value, codingPath) }
        return UnkeyedContainer(items: items, path: codingPath)
    }

    func singleValueContainer() throws -> any SingleValueDecodingContainer {
        SingleContainer(value: value, codingPath: codingPath)
    }
}

private struct SingleContainer: SingleValueDecodingContainer {
    let value: TOMLValue
    let codingPath: [any CodingKey]

    func decodeNil() -> Bool { false }
    func decode(_ type: Bool.Type) throws -> Bool { try DecoderImpl.bool(value, codingPath) }
    func decode(_ type: String.Type) throws -> String { try DecoderImpl.string(value, codingPath) }
    func decode(_ type: Double.Type) throws -> Double { try DecoderImpl.double(value, codingPath) }
    func decode(_ type: Float.Type) throws -> Float { try DecoderImpl.float(value, codingPath) }
    func decode(_ type: Int.Type) throws -> Int { try DecoderImpl.integer(value, type, codingPath) }
    func decode(_ type: Int8.Type) throws -> Int8 { try DecoderImpl.integer(value, type, codingPath) }
    func decode(_ type: Int16.Type) throws -> Int16 { try DecoderImpl.integer(value, type, codingPath) }
    func decode(_ type: Int32.Type) throws -> Int32 { try DecoderImpl.integer(value, type, codingPath) }
    func decode(_ type: Int64.Type) throws -> Int64 { try DecoderImpl.integer(value, type, codingPath) }
    func decode(_ type: UInt.Type) throws -> UInt { try DecoderImpl.integer(value, type, codingPath) }
    func decode(_ type: UInt8.Type) throws -> UInt8 { try DecoderImpl.integer(value, type, codingPath) }
    func decode(_ type: UInt16.Type) throws -> UInt16 { try DecoderImpl.integer(value, type, codingPath) }
    func decode(_ type: UInt32.Type) throws -> UInt32 { try DecoderImpl.integer(value, type, codingPath) }
    func decode(_ type: UInt64.Type) throws -> UInt64 { try DecoderImpl.integer(value, type, codingPath) }
    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        try DecoderImpl.unbox(value, as: type, path: codingPath)
    }
}

private struct KeyedContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
    let table: TOMLTable
    let codingPath: [any CodingKey]

    init(table: TOMLTable, path: [any CodingKey]) {
        self.table = table
        self.codingPath = path
    }

    var allKeys: [Key] { table.keys.compactMap { Key(stringValue: $0) } }
    func contains(_ key: Key) -> Bool { table.contains(key.stringValue) }

    private func entry(_ key: Key) throws -> (TOMLValue, [any CodingKey]) {
        guard let value = table[key.stringValue] else {
            throw DecodingError.keyNotFound(
                key, .init(codingPath: codingPath, debugDescription: "no value for key '\(key.stringValue)'"))
        }
        return (value, codingPath + [key])
    }

    func decodeNil(forKey key: Key) throws -> Bool {
        _ = try entry(key)
        return false
    }
    func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool {
        let (v, p) = try entry(key)
        return try DecoderImpl.bool(v, p)
    }
    func decode(_ type: String.Type, forKey key: Key) throws -> String {
        let (v, p) = try entry(key)
        return try DecoderImpl.string(v, p)
    }
    func decode(_ type: Double.Type, forKey key: Key) throws -> Double {
        let (v, p) = try entry(key)
        return try DecoderImpl.double(v, p)
    }
    func decode(_ type: Float.Type, forKey key: Key) throws -> Float {
        let (v, p) = try entry(key)
        return try DecoderImpl.float(v, p)
    }
    func decode(_ type: Int.Type, forKey key: Key) throws -> Int { try int(type, key) }
    func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 { try int(type, key) }
    func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 { try int(type, key) }
    func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 { try int(type, key) }
    func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 { try int(type, key) }
    func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt { try int(type, key) }
    func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 { try int(type, key) }
    func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 { try int(type, key) }
    func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 { try int(type, key) }
    func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 { try int(type, key) }
    func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
        let (v, p) = try entry(key)
        return try DecoderImpl.unbox(v, as: type, path: p)
    }

    private func int<T: FixedWidthInteger>(_ type: T.Type, _ key: Key) throws -> T {
        let (v, p) = try entry(key)
        return try DecoderImpl.integer(v, type, p)
    }

    func nestedContainer<NestedKey: CodingKey>(
        keyedBy type: NestedKey.Type, forKey key: Key
    ) throws -> KeyedDecodingContainer<NestedKey> {
        let (v, p) = try entry(key)
        return try DecoderImpl(v, path: p).container(keyedBy: type)
    }

    func nestedUnkeyedContainer(forKey key: Key) throws -> any UnkeyedDecodingContainer {
        let (v, p) = try entry(key)
        return try DecoderImpl(v, path: p).unkeyedContainer()
    }

    func superDecoder() throws -> any Decoder {
        DecoderImpl(.table(table), path: codingPath)
    }

    func superDecoder(forKey key: Key) throws -> any Decoder {
        let (v, p) = try entry(key)
        return DecoderImpl(v, path: p)
    }
}

private struct UnkeyedContainer: UnkeyedDecodingContainer {
    let items: [TOMLValue]
    let codingPath: [any CodingKey]
    private(set) var currentIndex = 0

    init(items: [TOMLValue], path: [any CodingKey]) {
        self.items = items
        self.codingPath = path
    }

    var count: Int? { items.count }
    var isAtEnd: Bool { currentIndex >= items.count }

    private var path: [any CodingKey] { codingPath + [AnyCodingKey(index: currentIndex)] }

    private mutating func next() throws -> (TOMLValue, [any CodingKey]) {
        guard !isAtEnd else {
            throw DecodingError.valueNotFound(
                Any.self, .init(codingPath: path, debugDescription: "unkeyed container is at end"))
        }
        defer { currentIndex += 1 }
        return (items[currentIndex], path)
    }

    mutating func decodeNil() throws -> Bool {
        guard !isAtEnd else {
            throw DecodingError.valueNotFound(
                Any.self, .init(codingPath: path, debugDescription: "unkeyed container is at end"))
        }
        return false
    }

    mutating func decode(_ type: Bool.Type) throws -> Bool {
        let (v, p) = try next()
        return try DecoderImpl.bool(v, p)
    }
    mutating func decode(_ type: String.Type) throws -> String {
        let (v, p) = try next()
        return try DecoderImpl.string(v, p)
    }
    mutating func decode(_ type: Double.Type) throws -> Double {
        let (v, p) = try next()
        return try DecoderImpl.double(v, p)
    }
    mutating func decode(_ type: Float.Type) throws -> Float {
        let (v, p) = try next()
        return try DecoderImpl.float(v, p)
    }
    mutating func decode(_ type: Int.Type) throws -> Int { try int(type) }
    mutating func decode(_ type: Int8.Type) throws -> Int8 { try int(type) }
    mutating func decode(_ type: Int16.Type) throws -> Int16 { try int(type) }
    mutating func decode(_ type: Int32.Type) throws -> Int32 { try int(type) }
    mutating func decode(_ type: Int64.Type) throws -> Int64 { try int(type) }
    mutating func decode(_ type: UInt.Type) throws -> UInt { try int(type) }
    mutating func decode(_ type: UInt8.Type) throws -> UInt8 { try int(type) }
    mutating func decode(_ type: UInt16.Type) throws -> UInt16 { try int(type) }
    mutating func decode(_ type: UInt32.Type) throws -> UInt32 { try int(type) }
    mutating func decode(_ type: UInt64.Type) throws -> UInt64 { try int(type) }
    mutating func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let (v, p) = try next()
        return try DecoderImpl.unbox(v, as: type, path: p)
    }

    private mutating func int<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        let (v, p) = try next()
        return try DecoderImpl.integer(v, type, p)
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy type: NestedKey.Type
    ) throws -> KeyedDecodingContainer<NestedKey> {
        let (v, p) = try next()
        return try DecoderImpl(v, path: p).container(keyedBy: type)
    }

    mutating func nestedUnkeyedContainer() throws -> any UnkeyedDecodingContainer {
        let (v, p) = try next()
        return try DecoderImpl(v, path: p).unkeyedContainer()
    }

    mutating func superDecoder() throws -> any Decoder {
        let (v, p) = try next()
        return DecoderImpl(v, path: p)
    }
}

// MARK: - Codable conformances for the date types

private func parseDateLiteral(_ text: String, from decoder: any Decoder) throws -> TOMLValue {
    guard let table = try? TOMLParser.parse("v = \(text)"), let value = table["v"] else {
        throw DecodingError.dataCorrupted(
            .init(codingPath: decoder.codingPath, debugDescription: "invalid TOML date/time '\(text)'"))
    }
    return value
}

extension TOMLLocalDate: Codable {
    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard case .localDate(let v) = try parseDateLiteral(text, from: decoder) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "not a local date: '\(text)'"))
        }
        self = v
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

extension TOMLLocalTime: Codable {
    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard case .localTime(let v) = try parseDateLiteral(text, from: decoder) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "not a local time: '\(text)'"))
        }
        self = v
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

extension TOMLLocalDateTime: Codable {
    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard case .localDateTime(let v) = try parseDateLiteral(text, from: decoder) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "not a local date-time: '\(text)'"))
        }
        self = v
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

extension TOMLOffsetDateTime: Codable {
    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard case .offsetDateTime(let v) = try parseDateLiteral(text, from: decoder) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "not an offset date-time: '\(text)'"))
        }
        self = v
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
