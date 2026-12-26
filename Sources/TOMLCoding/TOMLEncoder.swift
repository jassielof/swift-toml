import TOMLCore

#if canImport(Foundation)
    import Foundation
#endif

/// Encodes `Encodable` values as TOML.
///
/// ```swift
/// struct Config: Encodable { var title: String; var port: Int }
/// let text = try TOMLEncoder().encode(Config(title: "demo", port: 8080))
/// ```
///
/// The top-level value must encode to a table (a struct, class or dictionary
/// with string keys). `nil` optionals are omitted, since TOML has no null.
public struct TOMLEncoder: Sendable {
    public var serializationOptions: TOMLSerializationOptions

    public init(serializationOptions: TOMLSerializationOptions = .init()) {
        self.serializationOptions = serializationOptions
    }

    /// Encodes `value` to TOML text.
    public func encode<T: Encodable>(_ value: T) throws -> String {
        try TOMLSerializer.serialize(encodeToTable(value), options: serializationOptions)
    }

    /// Encodes `value` to a ``TOMLTable`` without producing text.
    public func encodeToTable<T: Encodable>(_ value: T) throws -> TOMLTable {
        let encoded = try EncoderImpl.box(value, path: [])
        guard case .table(let table) = encoded.resolve() else {
            throw EncodingError.invalidValue(
                value,
                .init(codingPath: [], debugDescription: "the top-level value must encode to a TOML table"))
        }
        return table
    }
}

// MARK: - Implementation

private final class TableBox {
    var keys: [String] = []
    var slots: [String: Slot] = [:]

    func set(_ key: String, _ slot: Slot) {
        if slots.updateValue(slot, forKey: key) == nil { keys.append(key) }
    }
}

private final class ArrayBox {
    var slots: [Slot] = []
}

private enum Slot {
    case value(TOMLValue)
    case table(TableBox)
    case array(ArrayBox)
    case deferred(EncoderImpl)

    func resolve() -> TOMLValue {
        switch self {
        case .value(let v): return v
        case .table(let box):
            var table = TOMLTable(minimumCapacity: box.keys.count)
            for key in box.keys { table[key] = box.slots[key]!.resolve() }
            return .table(table)
        case .array(let box): return .array(box.slots.map { $0.resolve() })
        case .deferred(let encoder): return (encoder.slot ?? .table(TableBox())).resolve()
        }
    }
}

private final class EncoderImpl: Encoder {
    let codingPath: [any CodingKey]
    var userInfo: [CodingUserInfoKey: Any] { [:] }
    var slot: Slot?

    init(path: [any CodingKey]) { codingPath = path }

    static func box<T: Encodable>(_ value: T, path: [any CodingKey]) throws -> Slot {
        if let v = try special(value, path: path) { return .value(v) }
        let encoder = EncoderImpl(path: path)
        try value.encode(to: encoder)
        return encoder.slot ?? .table(TableBox())
    }

    private static func special<T>(_ value: T, path: [any CodingKey]) throws -> TOMLValue? {
        switch value {
        case let v as TOMLValue: return v
        case let v as TOMLTable: return .table(v)
        case let v as TOMLLocalDate: return .localDate(v)
        case let v as TOMLLocalTime: return .localTime(v)
        case let v as TOMLLocalDateTime: return .localDateTime(v)
        case let v as TOMLOffsetDateTime: return .offsetDateTime(v)
        default: break
        }
        #if canImport(Foundation)
            if let date = value as? Date {
                let seconds = date.timeIntervalSince1970.rounded(.down)
                let nanos = Int(((date.timeIntervalSince1970 - seconds) * 1e9).rounded())
                // Rounding may carry into the next second.
                let carry = nanos >= 1_000_000_000 ? 1 : 0
                return .offsetDateTime(
                    TOMLOffsetDateTime(
                        unixSeconds: Int(seconds) + carry, nanosecond: nanos - carry * 1_000_000_000))
            }
        #endif
        return nil
    }

    static func integer<T: FixedWidthInteger>(_ v: T, path: [any CodingKey]) throws -> TOMLValue {
        guard let i = Int64(exactly: v) else {
            throw EncodingError.invalidValue(
                v, .init(codingPath: path, debugDescription: "\(v) does not fit in a TOML integer"))
        }
        return .integer(i)
    }

    static func float(_ v: Float) -> TOMLValue {
        // Use the shortest decimal form so 0.1 stays 0.1 rather than 0.10000000149011612.
        .float(Double("\(v)") ?? Double(v))
    }

    // MARK: Encoder

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        let box: TableBox
        if case .table(let existing)? = slot {
            box = existing
        } else {
            box = TableBox()
            slot = .table(box)
        }
        return KeyedEncodingContainer(KeyedContainer<Key>(box: box, path: codingPath))
    }

    func unkeyedContainer() -> any UnkeyedEncodingContainer {
        let box: ArrayBox
        if case .array(let existing)? = slot {
            box = existing
        } else {
            box = ArrayBox()
            slot = .array(box)
        }
        return UnkeyedContainer(box: box, path: codingPath)
    }

    func singleValueContainer() -> any SingleValueEncodingContainer {
        SingleContainer(encoder: self)
    }
}

private struct SingleContainer: SingleValueEncodingContainer {
    let encoder: EncoderImpl
    var codingPath: [any CodingKey] { encoder.codingPath }

    func encodeNil() throws {
        throw EncodingError.invalidValue(
            (), .init(codingPath: codingPath, debugDescription: "TOML cannot represent nil"))
    }
    func encode(_ value: Bool) throws { encoder.slot = .value(.boolean(value)) }
    func encode(_ value: String) throws { encoder.slot = .value(.string(value)) }
    func encode(_ value: Double) throws { encoder.slot = .value(.float(value)) }
    func encode(_ value: Float) throws { encoder.slot = .value(EncoderImpl.float(value)) }
    func encode(_ value: Int) throws { try int(value) }
    func encode(_ value: Int8) throws { try int(value) }
    func encode(_ value: Int16) throws { try int(value) }
    func encode(_ value: Int32) throws { try int(value) }
    func encode(_ value: Int64) throws { try int(value) }
    func encode(_ value: UInt) throws { try int(value) }
    func encode(_ value: UInt8) throws { try int(value) }
    func encode(_ value: UInt16) throws { try int(value) }
    func encode(_ value: UInt32) throws { try int(value) }
    func encode(_ value: UInt64) throws { try int(value) }
    func encode<T: Encodable>(_ value: T) throws {
        encoder.slot = try EncoderImpl.box(value, path: codingPath)
    }

    private func int<T: FixedWidthInteger>(_ value: T) throws {
        encoder.slot = .value(try EncoderImpl.integer(value, path: codingPath))
    }
}

private struct KeyedContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let box: TableBox
    let codingPath: [any CodingKey]

    init(box: TableBox, path: [any CodingKey]) {
        self.box = box
        self.codingPath = path
    }

    private func set(_ key: Key, _ value: TOMLValue) { box.set(key.stringValue, .value(value)) }

    mutating func encodeNil(forKey key: Key) throws {}  // TOML has no null: omit the key.
    mutating func encode(_ value: Bool, forKey key: Key) throws { set(key, .boolean(value)) }
    mutating func encode(_ value: String, forKey key: Key) throws { set(key, .string(value)) }
    mutating func encode(_ value: Double, forKey key: Key) throws { set(key, .float(value)) }
    mutating func encode(_ value: Float, forKey key: Key) throws { set(key, EncoderImpl.float(value)) }
    mutating func encode(_ value: Int, forKey key: Key) throws { try int(value, key) }
    mutating func encode(_ value: Int8, forKey key: Key) throws { try int(value, key) }
    mutating func encode(_ value: Int16, forKey key: Key) throws { try int(value, key) }
    mutating func encode(_ value: Int32, forKey key: Key) throws { try int(value, key) }
    mutating func encode(_ value: Int64, forKey key: Key) throws { try int(value, key) }
    mutating func encode(_ value: UInt, forKey key: Key) throws { try int(value, key) }
    mutating func encode(_ value: UInt8, forKey key: Key) throws { try int(value, key) }
    mutating func encode(_ value: UInt16, forKey key: Key) throws { try int(value, key) }
    mutating func encode(_ value: UInt32, forKey key: Key) throws { try int(value, key) }
    mutating func encode(_ value: UInt64, forKey key: Key) throws { try int(value, key) }
    mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
        box.set(key.stringValue, try EncoderImpl.box(value, path: codingPath + [key]))
    }

    private func int<T: FixedWidthInteger>(_ value: T, _ key: Key) throws {
        set(key, try EncoderImpl.integer(value, path: codingPath + [key]))
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy keyType: NestedKey.Type, forKey key: Key
    ) -> KeyedEncodingContainer<NestedKey> {
        let child = TableBox()
        box.set(key.stringValue, .table(child))
        return KeyedEncodingContainer(KeyedContainer<NestedKey>(box: child, path: codingPath + [key]))
    }

    mutating func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
        let child = ArrayBox()
        box.set(key.stringValue, .array(child))
        return UnkeyedContainer(box: child, path: codingPath + [key])
    }

    mutating func superEncoder() -> any Encoder {
        let encoder = EncoderImpl(path: codingPath + [AnyCodingKey("super")])
        box.set("super", .deferred(encoder))
        return encoder
    }

    mutating func superEncoder(forKey key: Key) -> any Encoder {
        let encoder = EncoderImpl(path: codingPath + [key])
        box.set(key.stringValue, .deferred(encoder))
        return encoder
    }
}

private struct UnkeyedContainer: UnkeyedEncodingContainer {
    let box: ArrayBox
    let codingPath: [any CodingKey]

    init(box: ArrayBox, path: [any CodingKey]) {
        self.box = box
        self.codingPath = path
    }

    var count: Int { box.slots.count }
    private var path: [any CodingKey] { codingPath + [AnyCodingKey(index: count)] }

    mutating func encodeNil() throws {
        throw EncodingError.invalidValue(
            (), .init(codingPath: path, debugDescription: "TOML arrays cannot contain nil"))
    }
    private func append(_ v: TOMLValue) { box.slots.append(.value(v)) }
    mutating func encode(_ value: Bool) throws { append(.boolean(value)) }
    mutating func encode(_ value: String) throws { append(.string(value)) }
    mutating func encode(_ value: Double) throws { append(.float(value)) }
    mutating func encode(_ value: Float) throws { append(EncoderImpl.float(value)) }
    mutating func encode(_ value: Int) throws { try int(value) }
    mutating func encode(_ value: Int8) throws { try int(value) }
    mutating func encode(_ value: Int16) throws { try int(value) }
    mutating func encode(_ value: Int32) throws { try int(value) }
    mutating func encode(_ value: Int64) throws { try int(value) }
    mutating func encode(_ value: UInt) throws { try int(value) }
    mutating func encode(_ value: UInt8) throws { try int(value) }
    mutating func encode(_ value: UInt16) throws { try int(value) }
    mutating func encode(_ value: UInt32) throws { try int(value) }
    mutating func encode(_ value: UInt64) throws { try int(value) }
    mutating func encode<T: Encodable>(_ value: T) throws {
        box.slots.append(try EncoderImpl.box(value, path: path))
    }

    private func int<T: FixedWidthInteger>(_ value: T) throws {
        append(try EncoderImpl.integer(value, path: path))
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy keyType: NestedKey.Type
    ) -> KeyedEncodingContainer<NestedKey> {
        let child = TableBox()
        let childPath = path
        box.slots.append(.table(child))
        return KeyedEncodingContainer(KeyedContainer<NestedKey>(box: child, path: childPath))
    }

    mutating func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer {
        let child = ArrayBox()
        let childPath = path
        box.slots.append(.array(child))
        return UnkeyedContainer(box: child, path: childPath)
    }

    mutating func superEncoder() -> any Encoder {
        let encoder = EncoderImpl(path: path)
        box.slots.append(.deferred(encoder))
        return encoder
    }
}
