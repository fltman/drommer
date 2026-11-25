import Foundation

/// A parameter schema, written once: it becomes the JSON Schema in `GET /api/v1/operations` and it checks a call
/// before anything runs (SIBLINGS §3). Every object is closed: a name the schema doesn't know is refused by name.
public indirect enum Schema: Sendable {
    case string(Text)
    case integer(Integer)
    case boolean(description: String?)
    case array(description: String?, items: Schema, minItems: Int, maxItems: Int)
    case object(Object)

    public struct Text: Sendable {
        public var description: String?
        public var minLength = 0
        public var maxLength: Int
        public var allowed: [String]?
        public var nullable = false
        public var format: String?
    }

    public struct Integer: Sendable {
        public var description: String?
        public var minimum: Int
        public var maximum: Int
    }

    public struct Property: Sendable {
        public var name: String
        public var schema: Schema
        /// Where an endpoint takes it (SIBLINGS §3 `x-in`); nil is the body.
        public var location: String?
        public init(_ name: String, _ schema: Schema, in location: String? = nil) {
            self.name = name
            self.schema = schema
            self.location = location
        }
    }

    public struct Object: Sendable {
        public var description: String?
        public var properties: [Property]
        public var required: [String]
        public var nullable: Bool
        /// Settings that depend on a selector property (`x-byType`, keyed by `x-byTypeKey`).
        public var byType: ByType?
    }

    public struct ByType: Sendable {
        public var key: String
        public var cases: [(value: String, properties: [Property], required: [String])]
    }

    // MARK: Builders

    public static func string(_ description: String?, max: Int, min: Int = 0, oneOf: [String]? = nil, nullable: Bool = false, format: String? = nil) -> Schema {
        .string(Text(description: description, minLength: min, maxLength: max, allowed: oneOf, nullable: nullable, format: format))
    }
    public static func integer(_ description: String?, min: Int, max: Int) -> Schema {
        .integer(Integer(description: description, minimum: min, maximum: max))
    }
    public static func bool(_ description: String?) -> Schema { .boolean(description: description) }
    public static func strings(_ description: String?, maxItems: Int, itemMax: Int, minItems: Int = 0) -> Schema {
        .array(description: description, items: .string(nil, max: itemMax), minItems: minItems, maxItems: maxItems)
    }
    public static func object(_ description: String?, _ properties: [Property], required: [String] = [], nullable: Bool = false, byType: ByType? = nil) -> Schema {
        .object(Object(description: description, properties: properties, required: required, nullable: nullable, byType: byType))
    }

    // MARK: JSON Schema

    public var json: [String: Any] {
        switch self {
        case .string(let t):
            var d: [String: Any] = ["type": t.nullable ? ["string", "null"] : "string", "maxLength": t.maxLength]
            if t.minLength > 0 { d["minLength"] = t.minLength }
            if let a = t.allowed { d["enum"] = t.nullable ? a as [Any] + [NSNull()] : a }
            if let f = t.format { d["format"] = f }
            if let s = t.description { d["description"] = s }
            return d
        case .integer(let i):
            var d: [String: Any] = ["type": "integer", "minimum": i.minimum, "maximum": i.maximum]
            if let s = i.description { d["description"] = s }
            return d
        case .boolean(let s):
            var d: [String: Any] = ["type": "boolean"]
            if let s { d["description"] = s }
            return d
        case .array(let s, let items, let minItems, let maxItems):
            var d: [String: Any] = ["type": "array", "items": items.json, "maxItems": maxItems]
            if minItems > 0 { d["minItems"] = minItems }
            if let s { d["description"] = s }
            return d
        case .object(let o):
            var d = Self.objectJSON(o.properties, required: o.required)
            if o.nullable { d["type"] = ["object", "null"] }
            if let s = o.description { d["description"] = s }
            if let b = o.byType {
                d["x-byTypeKey"] = b.key
                d["x-byType"] = Dictionary(uniqueKeysWithValues: b.cases.map { ($0.value, Self.objectJSON($0.properties, required: $0.required)) })
            }
            return d
        }
    }

    static func objectJSON(_ properties: [Property], required: [String]) -> [String: Any] {
        var props: [String: Any] = [:]
        for p in properties {
            var j = p.schema.json
            if let l = p.location { j["x-in"] = l }
            props[p.name] = j
        }
        var d: [String: Any] = ["type": "object", "properties": props, "additionalProperties": false]
        if !required.isEmpty { d["required"] = required }
        return d
    }

    /// The property names, for the guide.
    public var propertyNames: [String] {
        guard case .object(let o) = self else { return [] }
        return o.properties.map(\.name)
    }

    // MARK: Checking

    public struct Failure: Error, Equatable, Sendable, CustomStringConvertible {
        public var path: String
        public var message: String
        public var description: String { path.isEmpty ? message : "\(path): \(message)" }
    }

    /// The name every operation accepts and ignores: why the agent made the call (SIBLINGS §3).
    public static let rationale = "rationale"

    /// Checks a decoded JSON value (from JSONSerialization). `topLevel` lets `rationale` through.
    public func check(_ value: Any, at path: String = "", topLevel: Bool = false) throws(Failure) {
        if value is NSNull {
            guard isNullable else { throw Failure(path: path, message: "can't be null") }
            return
        }
        switch self {
        case .string(let t):
            guard let s = value as? String else { throw Failure(path: path, message: "must be a string") }
            guard s.count <= t.maxLength else { throw Failure(path: path, message: "is longer than \(t.maxLength) characters") }
            guard s.count >= t.minLength else { throw Failure(path: path, message: t.minLength == 1 ? "can't be empty" : "needs at least \(t.minLength) characters") }
            if let a = t.allowed, !a.contains(s) { throw Failure(path: path, message: "must be one of \(a.joined(separator: ", ")), not \"\(s)\"") }
        case .integer(let i):
            guard let n = value as? NSNumber, !n.isBool, n.doubleValue == n.doubleValue.rounded(), abs(n.doubleValue) < 1e15 else {
                throw Failure(path: path, message: "must be a whole number")
            }
            guard n.intValue >= i.minimum, n.intValue <= i.maximum else { throw Failure(path: path, message: "must be between \(i.minimum) and \(i.maximum)") }
        case .boolean:
            guard let n = value as? NSNumber, n.isBool else { throw Failure(path: path, message: "must be true or false") }
        case .array(_, let items, let minItems, let maxItems):
            guard let a = value as? [Any] else { throw Failure(path: path, message: "must be an array") }
            guard a.count <= maxItems else { throw Failure(path: path, message: "can have at most \(maxItems) items") }
            guard a.count >= minItems else { throw Failure(path: path, message: "needs at least \(minItems) items") }
            for (i, v) in a.enumerated() { try items.check(v, at: "\(path)[\(i)]") }
        case .object(let o):
            guard let d = value as? [String: Any] else { throw Failure(path: path, message: "must be an object") }
            var props = o.properties
            var required = o.required
            if let b = o.byType {
                guard let selector = d[b.key] as? String, let c = b.cases.first(where: { $0.value == selector }) else {
                    let p = path.isEmpty ? b.key : "\(path).\(b.key)"
                    throw Failure(path: p, message: "must be one of \(b.cases.map(\.value).joined(separator: ", "))")
                }
                props += c.properties
                required += c.required
            }
            for key in d.keys.sorted() where !props.contains(where: { $0.name == key }) {
                if topLevel, key == Self.rationale, d[key] is String { continue }
                let known = props.map(\.name)
                throw Failure(path: path.isEmpty ? key : "\(path).\(key)",
                              message: "isn't a parameter here. Known: \(known.isEmpty ? "none" : known.joined(separator: ", ")).")
            }
            for name in required where d[name] == nil {
                throw Failure(path: path.isEmpty ? name : "\(path).\(name)", message: "is required")
            }
            for p in props {
                if let v = d[p.name] { try p.schema.check(v, at: path.isEmpty ? p.name : "\(path).\(p.name)") }
            }
        }
    }

    var isNullable: Bool {
        switch self {
        case .string(let t): t.nullable
        case .object(let o): o.nullable
        default: false
        }
    }
}

extension NSNumber {
    /// JSONSerialization gives booleans as NSNumber too; this tells them apart.
    var isBool: Bool { CFGetTypeID(self) == CFBooleanGetTypeID() }
}
