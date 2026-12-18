//
//  Identity.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 25/09/2025.
//

public enum IdentityKind: Sendable, CustomStringConvertible {
    case object
    case objectVersion
    case composite
    case compositeVersion
    case historyPoint
    case port

    public var description: String {
        switch self {
        case .object: "object"
        case .objectVersion: "objectVersion"
        case .composite: "composite"
        case .compositeVersion: "compositeVersion"
        case .historyPoint: "historyPoint"
        case .port: "port"
        }
    }
}

/// Persistent identity of design entities.
///
/// The ID uniquely identifies all design entities such as objects, object versions, composites etc.
/// The identity is persisted with the design and is valid between runtime sessions.
///
/// When design entities are included in the ``World``, they are represented by ephemeral
/// ``RuntimeID``s which are valid only during the runtime.
///
/// - SeeAlso ``RuntimeID``, ``IdentityManager``, ``CompositeDraft/create(_:objectID:versionID:topology:attributes:)``.
///
public struct PersistentID:
    Hashable,
    Codable,
    Sendable,
    CustomStringConvertible
{
    public private(set) var rawValue: UInt64
    
    /// Create a new ID from an int.
    ///
    public init(intValue value: UInt64) {
        self.rawValue = value
    }

    /// Create a new ID from a string representation of an unsigned 64bit integer.
    public init?(_ string: String) {
        guard let value = UInt64(string) else { return nil }
        self.rawValue = value
    }
    
    public var stringValue: String { String(rawValue) }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        self.rawValue = try container.decode(UInt64.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var description: String { stringValue }
}

/// Identity of a design object.
///
/// A design object might have multiple versions. See ``ObjectVersionID``.
///
public typealias ObjectID = PersistentID

/// Identity of a design object version.
///
/// - SeeAlso: ``ObjectID``
///
public typealias ObjectVersionID = PersistentID

/// Identity of a composite version.
///
/// A composite version ID is unique within the design.
///
public typealias CompositeVersionID = PersistentID

// TODO: New identities (reservation)
public typealias CompositeID = PersistentID
public typealias PortID = PersistentID
public typealias HistoryPointID = PersistentID

