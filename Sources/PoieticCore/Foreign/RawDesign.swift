//
//  ForeignDesign.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 01/05/2025.
//

protocol RawDesignConvertible {
    /// Convert this version-specific representation to a raw design.
    func asRawDesign() -> RawDesign
}

protocol RawDesignWriteable {
    /// Create a version-specific representation from a raw design for writing.
    init(rawDesign: RawDesign)
}

/// Object ID retrieved from a foreign interface.
///
/// Raw object ID is a foreign representation of Object ID that can be in one of three forms:
/// as an int, as a string or an explicit ``ObjectID``.
///
public enum RawEntityID:
    Hashable,
    Codable,
    Sendable,
    CustomStringConvertible,
    CustomDebugStringConvertible
{
    /// Native Object ID representation
    case id(PersistentID)
    /// Representation as an integer.
    ///
    /// Known applications that use integer representation:
    ///
    /// - Poietic Playground
    ///
    case int(Int64)
    
    /// Representation as a string.
    ///
    case string(String)
    
    public func designEntityID() -> PersistentID? {
        switch self {
        case .id(let value): value
        case .int(let value): PersistentID(intValue: UInt64(bitPattern: value))
        case .string(let value): PersistentID(value)
        }
    }
    
    public var description: String {
        switch self {
        case .id(let value): value.stringValue
        case .int(let value): String(value)
        case .string(let value): value
        }
    }
    
    public var debugDescription: String {
        switch self {
        case .id(let value): "RawObjectID.id(\(value))"
        case .int(let value): "RawObjectID.int(\(value))"
        case .string(let value): "RawObjectID.string(\(value))"
        }
    }
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(PersistentID.self) {
            self = .id(value)
        }
        else if let value = try? container.decode(String.self) {
            self = .string(value)
        }
        else {
            let value = try container.decode(Int64.self)
            self = .int(value)
        }
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .id(value): try container.encode(value)
        case let .int(value): try container.encode(value)
        case let .string(value): try container.encode(value)
        }
    }
}

extension PersistentID {
    init?(_ raw: RawEntityID) {
        switch raw {
        case let .id(value):
            self = value
        case let .int(rawValue: value):
            self.init(intValue: UInt64(bitPattern: value))
        case let .string(stringValue):
            self.init(stringValue)
        }
    }
}

/// Raw representation of a design.
///
/// Raw design representation contains all entities from which a design can be constructed.
/// Raw design does not have to conform to metamodel. The structural integrity is not guaranteed
/// neither checked.
///
/// - Note: The interchange types in this file use the legacy vocabulary: `plane` means composite version and `snapshot` means object version. The names are kept until the interchange format is migrated.
public class RawDesign {
    /// Name of the metamodel the raw design represents.
    ///
    /// When loading, the metamodel of the raw design must match metamodel expected by the
    /// application. Metamodel name mismatch should result either in a loading error or in an
    /// upgrade/migration request, if possible.
    ///
    /// When metamodel name is not provided, application should expect the metamodel name to be
    /// as expected by the application. Same for a special metamodel name `"default"`.
    ///
    public let metamodelName: String?

    /// Version of the metamodel within the raw design.
    ///
    /// When the version is not matching application expectations, the application should offer
    /// an upgrade to the user, if possible. Otherwise version mismatch should result in an error
    /// and should prevent loading.
    ///
    /// When metamodel version is not provided, application should expect the metamodel version to be
    /// as expected by the application. Guessing a version is considered an act of optional kindness.
    ///
    public let metamodelVersion: SemanticVersion?

    /// List of snapshots contained in the raw design.
    ///
    /// Snapshots are expected to be used by the planes. Any snapshot not used by a plane within the
    /// raw design should be discarded during loading process.
    ///
    public let objects: [RawObject]

    /// List of planes.
    ///
    public let composites: [RawComposite]
    public let history: RawHistory?
    public let roots: [String:RawEntityID]

    /// Create a new raw design.
    public init(metamodelName: String? = nil,
                metamodelVersion: SemanticVersion? = nil,
                objects: [RawObject] = [],
                composites: [RawComposite] = [],
                history: RawHistory? = nil,
                roots: [String:RawEntityID] = [:]) {
        self.metamodelName = metamodelName
        self.metamodelVersion = metamodelVersion
        self.objects = objects
        self.composites = composites
        self.history = history
        self.roots = roots
    }
    
//    func first(snapshotWithID id: RawEntityID) -> RawObject? {
//        return objects.first { $0.versionID == id }
//    }
}

public struct RawTopology: Equatable {
    public let type: String?
    public let references: [RawEntityID]

    public init(_ topology: Topology) {
        switch topology {
        case .unstructured:
            self.type = "unstructured"
            self.references = []
        case .node:
            self.type = "node"
            self.references = []
        case .edge(let origin, let target):
            self.type = "edge"
            self.references = [.id(origin), .id(target)]
        }
    }
    public init(_ type: String? = nil, references: [RawEntityID] = []) {
        self.type = type
        self.references = references
    }
    
    /// Create a raw structure representing an edge.
    public init(origin: RawEntityID, target: RawEntityID) {
        self.type = "edge"
        self.references = [origin, target]
    }
}

/// Raw representation of a snapshot.
///
/// Raw snapshot can be freely mutated and does not have to conform to any constraints, neither
/// has to have referential integrity with other snapshots within any other raw structure, unless
/// needed to be loaded.
///
public class RawObject: CustomDebugStringConvertible {
    
    /// Name of object type.
    ///
    /// Used to look-up object type in a metamodel ``Metamodel/objectType(name:)``.
    ///
    public let typeName: String?
    
    /// Raw representation of snapshot ID.
    ///
    /// If not provided, it will be typically generated.
    ///
    public let versionID: RawEntityID?

    /// Raw representation of snapshot ID.
    ///
    /// If not provided, it will be typically generated.
    ///
    /// If ``DesignLoader/Options-swift.struct/useIDAsNameAttribute`` option is set for a design
    /// loader, if the ID is a string and if the attributes do not contain `name` key,
    /// then the string ID value will be also used as the `name` attribute.
    ///
    public let objectID: RawEntityID?
    
    /// Raw topology representation.
    ///
    /// - Note: When raw snapshot is encoded, then the `edge` topology type will result in two
    ///   additional keys `origin` and `target` that are part of the raw topology references.
    ///
    public let topology: RawTopology
    // Must be ObjectID convertible

    /// Dictionary of object attributes.
    ///
    /// See also note about `name` in the ``objectID`` property description.
    ///
    public let attributes: [String:Variant]
    
    /// Create a new raw snapshot.
    ///
    public init(typeName: String? = nil,
                versionID: RawEntityID? = nil,
                objectID: RawEntityID? = nil,
                topology: RawTopology = RawTopology(nil, references: []),
                attributes: [String:Variant] = [:])
    {
        self.typeName = typeName
        self.versionID = versionID
        self.objectID = objectID
        self.topology = topology
        self.attributes = attributes
    }

    public var debugDescription: String {
        let typeName = self.typeName ?? "(no type)"
        let versionID = self.versionID ?? .string("(no snapshot ID)")
        let objectID = self.objectID ?? .string("(no object ID)")
        return "RawSnapshot(typeName: \(typeName), versionID: \(versionID), objectID: \(objectID), topology: \(topology), attributes: \(attributes)"
    }
    
    /// Create a raw snapshot from a design object.
    ///
    public init(_ snapshot: ObjectVersion) {
        self.typeName = snapshot.type.name
        self.versionID = .id(snapshot.versionID)
        self.objectID = .id(snapshot.objectID)
        self.attributes = snapshot.attributes
        switch snapshot.topology {
        case .unstructured:
            self.topology = RawTopology("unstructured")
        case .node:
            self.topology = RawTopology("node")
        case let .edge(origin, target):
            self.topology = RawTopology("edge", references: [.id(origin), .id(target)])
        }
    }

    subscript(key: String) -> Variant? {
        return attributes[key]
    }
}

public class RawComposite {
    // TODO: Add parent/original
    public let versionID: RawEntityID?
    public let compositeID: RawEntityID?
    public let members: [RawEntityID]
    public init(versionID: RawEntityID? = nil, compositeID:  RawEntityID? = nil, members: [RawEntityID] = []) {
        self.versionID = versionID
        self.compositeID = compositeID
        self.members = members
    }
}

@available(*, deprecated, message: "Dropped in v0.3 and later")
public struct RawNamedReference: Equatable {
    public let name: String
    /// Known types: `plane`, `object`
    public let type: String
    public let id: RawEntityID

    public init(_ name: String, type: String, id: RawEntityID) {
        self.name = name
        self.type = type
        self.id = id
    }
}

@available(*, deprecated, message: "Dropped in v0.3 and later")
public struct RawNamedList: Equatable {
    public let name: String
    /// Known types: `plane`
    public let itemType: String
    public let ids: [RawEntityID]

    public init(_ name: String, itemType: String, ids: [RawEntityID]) {
        self.name = name
        self.itemType = itemType
        self.ids = ids
    }
}

// MARK: - History


public struct RawHistory: Equatable {
    static let LegacyIDPrefix = "%history_point_"
    static let LegacyHeadID = RawEntityID.string("%history_head")

    public let points: [RawHistoryPoint]
    public let head: RawEntityID?
    public let redo: [RawEntityID]

    init(_ history: History) {
        self.head = history.head.map { RawEntityID.id($0.id) }
        self.redo = history.redoPoints.map { RawEntityID.id($0.id) }
        self.points = history.points.map { RawHistoryPoint($0) }
    }
    
    init(legacyComposite compositeID: RawEntityID,
         current: RawEntityID,
         undo: [RawEntityID],
         redo: [RawEntityID])
    {
        var sequence: Int = 1
        var points: [RawHistoryPoint] = []
        var historyRedo: [RawEntityID] = []
        var previousPointID: RawEntityID? = nil

        for id in undo {
            let selection = [compositeID:id]
            let pointID = RawEntityID.string(Self.LegacyIDPrefix + String(sequence))
            let point = RawHistoryPoint(id: pointID,
                                        sequence: sequence,
                                        base: previousPointID,
                                        selection: selection)
            points.append(point)
            previousPointID = pointID
            sequence += 1
        }
        
        let selection = [compositeID:current]
        let point = RawHistoryPoint(id: Self.LegacyHeadID,
                                    sequence: sequence,
                                    base: previousPointID,
                                    selection: selection)
        points.append(point)
        previousPointID = Self.LegacyHeadID
        sequence += 1
        for id in redo {
            let selection = [compositeID:id]
            let pointID = RawEntityID.string(Self.LegacyIDPrefix + String(sequence))
            let point = RawHistoryPoint(id: pointID,
                                        sequence: sequence,
                                        base: previousPointID,
                                        selection: selection)
            points.append(point)
            historyRedo.append(pointID)
            previousPointID = pointID
            sequence += 1
        }

        self.points = points
        self.head = Self.LegacyHeadID
        self.redo = historyRedo
        
    }
    public init(points: [RawHistoryPoint] = [], head: RawEntityID? = nil, redo: [RawEntityID]) {
        self.points = points
        self.head = head
        self.redo = redo
    }
}

public struct RawHistoryPoint: Equatable {
    public let id: RawEntityID?
    public let sequence: Int?
    public let base: RawEntityID?
    public var state: [RawEntityID:RawEntityID]

    public init(_ point: HistoryPoint) {
        self.id = .id(point.id)
        self.sequence = point.sequence
        self.base = point.base.map { .id($0.id) }

        var state: [RawEntityID:RawEntityID] = [:]
        for (key, value) in point.state {
            state[.id(key)] = .id(value)
        }
        self.state = state
    }
    
    public init(id: RawEntityID? = nil, sequence: Int? = nil, base: RawEntityID? = nil, selection: [RawEntityID : RawEntityID] = [:]) {
        self.id = id
        self.sequence = sequence
        self.base = base
        self.state = selection
    }
}
