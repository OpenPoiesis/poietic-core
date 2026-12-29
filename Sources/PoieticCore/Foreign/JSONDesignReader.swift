//
//  JSONFrameReader.swift
//  
//
//  Created by Stefan Urbanek on 30/06/2024.
//

import Foundation

/// Error raised by the design readers.
///
public enum RawDesignReaderError: Error, Equatable, CustomStringConvertible {

    public enum PathItem: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
        
        case int(Int)
        case string(String)
        
        var stringValue: String {
            switch self {
            case .int(let value): String(value)
            case .string(let value): value
            }
        }
        public var description: String { self.stringValue }
        
        public var debugDescription: String {
            switch self {
            case .int(let value): String(value)
            case .string(let value): "\"" + value + "\""
            }
        }
    }

    /// Context of an error that is typically coming from other libraries.
    ///
    public struct Context: Sendable, Equatable {
        /// Path to the item that caused the error, if known.
        public let path: [PathItem]
        /// Actual underlying foreign error, if known.
        public let underlyingError: (any Error)?
        
        /// Create a new context from a decoding error context.
        ///
        public init(_ decodingContext: DecodingError.Context) {
            var path: [PathItem] = []
            for item in decodingContext.codingPath {
                if let value = item.intValue {
                    path.append(.int(value))
                }
                else {
                    path.append(.string(item.stringValue))
                }
            }
            self.path = path
            self.underlyingError = decodingContext.underlyingError
        }
        
        /// Create a new foreign error context.
        ///
        public init(path: [PathItem] = [], underlyingError: (any Error)?) {
            self.path = path
            self.underlyingError = underlyingError
        }
        
        /// Loosely compares two errors.
        ///
        /// The foreign underlying errors are compared based on their
        /// description (string) representations. Used only for testing or debugging.
        ///
        /// Internal comparison only. Do not use for anything critical or user-oriented.
        ///
        public static func == (lhs: RawDesignReaderError.Context, rhs: RawDesignReaderError.Context) -> Bool {
            guard lhs.path == rhs.path else { return false }
            if lhs.underlyingError == nil && rhs.underlyingError == nil {
                return true
            }
            guard let lhsError = lhs.underlyingError, let rhsError = rhs.underlyingError else {
                return false
            }
            return "\(lhsError)" == "\(rhsError)"
        }
        public var debugDescription: String {
            let pathString = path.map { $0.debugDescription }.joined(separator: ",")
            let errorString = underlyingError.map { String(describing: $0) } ?? "(underlying error not specified)"
            return "[\(pathString)], \(errorString)"
        }
        
    }

    /// The data can not be read or parsed.
    ///
    case dataCorrupted(Context)
    case canNotReadData

    /// The design data is empty.
    case emptyData

    /// The design data is not valid JSON.
    case malformedJSON

    /// Error thrown when the reader can not read given version.
    ///
    /// Caller should catch this error and dispatch accordingly to other kinds of readers,
    /// if available.
    ///
    case unknownFormatVersion(String)

    case invalidDocumentRoot
    case typeMismatch(String, [String])
    case valueNotFound(String, [String])
    case propertyNotFound(String, [String])
    case unknownDecodingError(String)

    /// A variant value is malformed.
    case invalidVariant(String, [String])

    
    public var description: String {
        switch self {
        case .canNotReadData: "Can not read data"
        case .emptyData: "Design data is empty"
        case .malformedJSON: "Malformed JSON"
        case let .dataCorrupted(context):
            if context.path.isEmpty {
                "Data corrupted"
            }
            else {
                "Data corrupted at key path: " + context.path.map { $0.description }.joined(separator: ".")
            }
        case let .propertyNotFound(name, path): "Required property '\(name)' not found at \(path)"
        case .invalidDocumentRoot: "Design document must be a JSON object"
        case let .typeMismatch(type, path): "Type mismatch. Expected \(type) at \(path)"
        case let .unknownDecodingError(error): "Unknown decoding error: \(error)"
        case let .unknownFormatVersion(version): "Unknown format version '\(version)'"
        case let .valueNotFound(property, path): "Value for property '\(property)' not found at \(path)"
        case let .invalidVariant(message, path):
            if path.isEmpty {
                message
            }
            else {
                "\(message) at \(path.joined(separator: "."))"
            }
        }
    }
    
    public var hint: String {
        switch self {
        case .canNotReadData, .unknownDecodingError(_):
            "Report this error to the project developers"
        case .emptyData:
            "Check that the design file is not empty"
        case .malformedJSON:
            "Check the JSON syntax of the design file"
        case .dataCorrupted(_):
            "Use a JSON validation tool"
        case .invalidDocumentRoot:
            "Check that the file contains a design document as a JSON object"
        case .propertyNotFound(_,_), .typeMismatch(_,_), .valueNotFound(_,_):
            "Check the source of the foreign design or foreign design entity"
        case .invalidVariant(_, _):
            "Check the variant type and value encoding"
        case .unknownFormatVersion(_):
            "Convert the format to a known version"
        }
    }
    
    public var debugDescription: String {
        switch self {
        case .canNotReadData: "Can not read data"
        case .emptyData: "Design data is empty"
        case .malformedJSON: "Malformed JSON"
        case let .dataCorrupted(error): "Data corrupted. Underlying error: \(error)"
        case let .propertyNotFound(name, path): "Required property '\(name)' not found at \(path)"
        case .invalidDocumentRoot: "Design document must be a JSON object"
        case let .typeMismatch(type, path): "Type mismatch. Expected \(type) at \(path)"
        case let .unknownDecodingError(error): "Unknown decoding error: \(error)"
        case let .unknownFormatVersion(version): "Unknown format version '\(version)'"
        case let .valueNotFound(property, path): "Value for property '\(property)' not found at \(path)"
        case let .invalidVariant(message, path):
            path.isEmpty ? message : "\(message) at \(path.joined(separator: "."))"
        }
    }

    init(_ error: DecodingError) {
        switch error {
            
        case let .typeMismatch(type, context):
            let path = context.codingPath.map { $0.stringValue }
            if path.isEmpty && type.self is Dictionary<String, Any>.Type {
                self = .invalidDocumentRoot
            }
            else if type.self is Dictionary<String, Any>.Type {
                self = .typeMismatch("dictionary", path)
            }
            else if type.self is Array<Any>.Type {
                self = .typeMismatch("array", path)
            }
            else {
                self = .typeMismatch("\(type)", path)
            }

        case let .valueNotFound(key, context):
            let path = context.codingPath.map { $0.stringValue }
            self = .valueNotFound(String(describing: key), path)
            
        case let .keyNotFound(key, context):
            let path = context.codingPath.map { $0.stringValue }
            let key = key.stringValue
            self = .propertyNotFound(key, path)

        case let .dataCorrupted(context):
            if let variantError = context.underlyingError as? VariantCodingError {
                let path = context.codingPath.map { $0.stringValue }
                self = .invalidVariant(variantError.description, path)
            }
            else {
                self = .dataCorrupted(RawDesignReaderError.Context(context))
            }

        @unknown default:
            self = .unknownDecodingError(String(describing: error))
        }
    }
}


/// An object for reading raw designs from JSON.
///
/// The reader dispatches on the `format_version` field. The current format is
/// ``JSONDesignReader/CurrentFormatVersion``. The reader also supports the legacy v0.2.0
/// and v0.1 formats.
///
/// - Important: Hand-writing raw designs in JSON is discouraged, as they may become
///   complex very quickly. It is not the purpose of this toolkit to
///   process and maintain raw human-written textual representations of designs. Use the
///   `poietic` command-line tool for headless design file editing.
///
/// A current-format design has the following top-level keys:
///
/// - `format_version` _(required, string)_: Version of the JSON encoding format. Currently
///   `"0.3.0"`. See ``JSONDesignReader/CurrentFormatVersion``.
/// - `metamodel`: Name of the metamodel the design content conforms to. See ``Metamodel``.
///   If not present, the default metamodel of the tool or application is assumed. It is always
///   preferred to include the metamodel name.
/// - `metamodel_version`: Version of the metamodel. If not provided, the latest version is
///   assumed by the application or tool.
/// - `objects`: The object versions contained in the raw design. See ``RawObject``.
/// - `composites`: The composite versions contained in the raw design. See ``RawComposite``.
/// - `history`: The history points and redo entries. See ``RawHistory``.
/// - `roots`: Named references to composites, for example the `main` root.
///
/// ## Objects
///
/// The JSON representation of an object version is a dictionary with the following
/// keys and their corresponding values:
///
/// - `type`: Name of the object type. The type must exist in the metamodel that the
///   design conforms to.
/// - `version_id` _(recommended)_: Object version ID. If not provided, one is generated during
///   loading. Can be an int or a string.
/// - `object_id` _(recommended)_: Object ID. If not provided, one is generated during
///   loading, but the object cannot be referenced within structural references (edges).
///   Can be an int or a string.
/// - `topology` _(recommended)_: Topology type: `node`, `edge` or `unstructured`. See
///   ``RawTopology``.
/// - `references`: For an edge, the ordered pair of object IDs for the origin and target.
/// - `attributes`: A dictionary where keys are attribute names and values are
///   variants. See below how variants are encoded.
///
/// ## Composites
///
/// A composite version is represented by:
///
/// - `composite_id`: ID of the composite.
/// - `version_id`: ID of this composite version.
/// - `members`: Object version IDs contained in the composite version.
///
/// ## History
///
/// A history point contains:
///
/// - `id`: History point ID.
/// - `sequence`: Sequence number of the point.
/// - `base`: Optional ID of the point it is derived from.
/// - `state`: IDs of the selected composite versions, one per composite.
///
/// A history contains a `head` point ID, a list of `points`, and a list of `redo` point IDs.
/// The state selects composite versions; it does not store composite IDs directly.
///
/// ## Roots
///
/// The roots dictionary maps root names to composite IDs.
///
/// ## Variants
///
/// Variant values are encoded as dictionaries with two keys. Required are two keys:
/// `type` – denotes the variant type and `value` denotes variant data content.
///
/// - Variant atom types `bool`, `int`, `float`, `string`, `point`.
/// - Variant array types `bool_array`, `int_array`, `float_array`, `string_array`, `point_array`.
///
/// Validation and requirements:
///
/// - For array variants all items must be of the same type.
/// - For int or float variants or arrays of ints or floats, any int or float convertible value is
///   accepted. If the value is not exactly convertible, the value is invalid.
/// - Point is represented as a two-item array of numeric values. Empty, one item or array with more
///   items is considered invalid.
/// - Array of points is an array of two-item arrays of numeric values.
///
/// Examples:
///
/// | JSON value | Variant | Example | Note |
/// |---|---|:---|:---|
/// | `{"type": "bool", "value": true}` | bool | `true` | |
/// | `{"type": "int", "value": 10}` | int | 10 | Any convertible JSON numeric value is allowed.|
/// | `{"type": "float", "value": 1.5}` | float | 1.5 | Any convertible JSON numeric value is allowed. |
/// | `{"type": "point", "value": [10, 20]}` | point | Point(x: 10.0, y: 20.0) | Must be an array of exactly two numbers. |
/// | `{"type": "int_array", "value": [10, 20, 30]}` | array of ints | `[10, 20, 30]`| All items must be of the same type. |
/// | `{"type": "point_array", "value": [[10, 20], [30, 40]]}` | array of ints | `[Point(x:10, y:20), Point(x:30, y:40)]`| |
///
public final class JSONDesignReader {
    // NOTE: Update in the JSONDesignReader class documentation
    public static let CurrentFormatVersion = SemanticVersion(0, 3, 0)
    
    /// Create a JSON design reader.
    ///
    public init() {
        // Nothing here for now
    }
    
    /// Read a raw design from a JSON file at given URL.
    ///
    /// See the class documentation for more information about the format.
    ///
    /// See ``read(data:)`` for more information about reading and version handling.
    ///
    public func read(fileAtURL url: URL) throws (RawDesignReaderError) -> RawDesign {
        var data: Data
        do {
            data = try Data(contentsOf: url)
        }
        catch {
            throw .canNotReadData
        }
        return try read(data: data)
    }
    
    /// Read a raw design from JSON data.
    ///
    /// - Note: See the class documentation for more information about the format.
    ///
    /// The reader selects the decoder from the top-level `format_version` field
    /// before decoding the document. A document that declares an unknown
    /// version is rejected; it is not tried with older readers.
    ///
    public func read(data: Data) throws (RawDesignReaderError) -> RawDesign {
        // TODO: [IMPORTANT] Add diagnostics diagnose(data, version:) -> full error

        guard !data.isEmpty else {
            throw .emptyData
        }

        // Decoding version dispatch

        let versionString = try readFormatVersion(from: data)

        if let version = SemanticVersion(versionString) {
            if version == SemanticVersion(0, 3, 0) {
                if let raw = try read_V0_3(data) { return raw }
            }
            else if version == SemanticVersion(0, 2, 0) {
                if let raw = try read_V0_2(data) { return raw }
            }
            else if version == SemanticVersion(0, 1, 0) {
                if let raw = try read_V0_1(data) { return raw }
            }
        }

        throw RawDesignReaderError.unknownFormatVersion(versionString)
    }

    private struct FormatVersionProbe: Decodable {
        let formatVersion: String

        enum CodingKeys: String, CodingKey {
            case formatVersion = "format_version"
        }
    }

    /// Read the declared format version from the top-level document.
    private func readFormatVersion(from data: Data) throws (RawDesignReaderError) -> String {
        let decoder = JSONDecoder()
        do {
            return try decoder.decode(FormatVersionProbe.self, from: data).formatVersion
        }
        catch let error as DecodingError {
            if case .dataCorrupted = error {
                throw .malformedJSON
            }
            throw RawDesignReaderError(error)
        }
        catch {
            throw .unknownDecodingError(String(describing: error))
        }
    }
    
    // Naming convention: read_XXX where XXX is version name. Keep the underscore as a
    // visual separator for something internal. Easier to read here and we want to see it clearly.
    
    func read_V0_3(_ data: Data) throws (RawDesignReaderError) -> RawDesign? {
        let decoder = JSONDecoder()
        decoder.userInfo[Variant.DecodingTypeKey] = Variant.DecodingType.dictionary
        return try decodeJSON(RawDesignV0_3.self, from: data, using: decoder)
    }
    func read_V0_2(_ data: Data) throws (RawDesignReaderError) -> RawDesign? {
        let decoder = JSONDecoder()
        decoder.userInfo[Variant.DecodingTypeKey] = Variant.DecodingType.dictionary
        return try decodeJSON(RawDesignV0_2.self, from: data, using: decoder)
    }
    func read_V0_1(_ data: Data) throws (RawDesignReaderError) -> RawDesign? {
        let decoder = JSONDecoder()
        decoder.userInfo[Variant.DecodingTypeKey] = Variant.DecodingType.dictionaryWithFallback
        return try decodeJSON(RawDesignV0_1.self, from: data, using: decoder)
    }

    /// Tries to decode data for given raw design.
    ///
    /// - Returns: Decoded raw design or `nil` if it is not of version that matches the type version.
    /// - Throws: ``RawDesignReaderError`` derived from the decoding error.
    ///
    /// - Note: The ``RawDesignReaderError/unknownFormatVersion`` never propagates out of this
    ///   method, it becomes `nil` return value.
    ///
    func decodeJSON<T>(_ type: T.Type, from data: Data, using decoder: JSONDecoder) throws (RawDesignReaderError)
    -> RawDesign?
    where T: RawDesignConvertible & Decodable
    {
        do {
            let result = try decoder.decode(type, from: data)
            return result.asRawDesign()
        }
        catch RawDesignReaderError.unknownFormatVersion {
            // Not this version — try the next
            return nil
        }
        catch let error as DecodingError {
            // This version owns it, but is corrupt -> propagate
            throw RawDesignReaderError(error)
        }
        catch {
            throw .unknownDecodingError(String(describing: error))
        }
    }
}
