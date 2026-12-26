/// A TOML table: a collection of key/value pairs.
///
/// TOML tables are semantically unordered, but this type remembers insertion
/// order so that parsed documents round-trip in a predictable, readable order.
/// Equality ignores order.
public struct TOMLTable: Sendable {
    @usableFromInline var orderedKeys: [String]
    @usableFromInline var storage: [String: TOMLValue]

    /// Creates an empty table.
    public init() {
        orderedKeys = []
        storage = [:]
    }

    /// Creates an empty table with room for `minimumCapacity` entries.
    public init(minimumCapacity: Int) {
        orderedKeys = []
        orderedKeys.reserveCapacity(minimumCapacity)
        storage = Dictionary(minimumCapacity: minimumCapacity)
    }

    /// The number of entries.
    public var count: Int { orderedKeys.count }
    public var isEmpty: Bool { orderedKeys.isEmpty }
    /// The keys in insertion order.
    public var keys: [String] { orderedKeys }

    /// Accesses the value for `key`. Assigning `nil` removes the entry.
    public subscript(key: String) -> TOMLValue? {
        get { storage[key] }
        set {
            if let newValue {
                if storage.updateValue(newValue, forKey: key) == nil {
                    orderedKeys.append(key)
                }
            } else if storage.removeValue(forKey: key) != nil {
                if let index = orderedKeys.firstIndex(of: key) {
                    orderedKeys.remove(at: index)
                }
            }
        }
    }

    /// Follows a path of nested table keys, e.g. `table[path: "server", "port"]`.
    public subscript(path keys: String...) -> TOMLValue? {
        guard let first = keys.first, var current = storage[first] else { return nil }
        for key in keys.dropFirst() {
            guard let next = current[key] else { return nil }
            current = next
        }
        return current
    }

    /// Whether the table contains `key`.
    public func contains(_ key: String) -> Bool { storage[key] != nil }

    /// Removes and returns the value for `key`.
    @discardableResult
    public mutating func removeValue(forKey key: String) -> TOMLValue? {
        let old = self[key]
        self[key] = nil
        return old
    }

    /// Inserts a value known not to be present; used by the parser.
    @inline(__always)
    mutating func appendUnchecked(key: String, value: TOMLValue) {
        orderedKeys.append(key)
        storage[key] = value
    }
}

extension TOMLTable: Sequence {
    public typealias Element = (key: String, value: TOMLValue)

    public struct Iterator: IteratorProtocol {
        let table: TOMLTable
        var index = 0
        public mutating func next() -> Element? {
            guard index < table.orderedKeys.count else { return nil }
            let key = table.orderedKeys[index]
            index += 1
            return (key, table.storage[key]!)
        }
    }

    public func makeIterator() -> Iterator { Iterator(table: self) }
    public var underestimatedCount: Int { orderedKeys.count }
}

extension TOMLTable: Equatable, Hashable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.storage == rhs.storage }
    public func hash(into hasher: inout Hasher) { hasher.combine(storage) }
}

extension TOMLTable: ExpressibleByDictionaryLiteral {
    /// Creates a table from a literal, preserving the literal's order.
    /// Later duplicates overwrite earlier values.
    public init(dictionaryLiteral elements: (String, TOMLValue)...) {
        self.init(minimumCapacity: elements.count)
        for (key, value) in elements { self[key] = value }
    }
}

extension TOMLTable: CustomStringConvertible {
    public var description: String {
        "[" + map { "\($0.key.debugDescription): \($0.value)" }.joined(separator: ", ") + "]"
    }
}
