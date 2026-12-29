//
//  DesignLoaderError.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 18/10/2025.
//

/// Error thrown by the design loader.
///
/// - SeeAlso: ``DesignLoader/load(_:)``, ``DesignLoader/load(_:into:identityStrategy:)``
///
public enum DesignLoaderError: Error, Equatable, Sendable, CustomStringConvertible {
    // TODO: Add CustomStringConvertible
    case design(DesignError)
    /// Error with a collection as a whole
    case collection(CollectionType, CollectionError)
    /// Error with a particular item in a collection of raw (foreign) objetcs.
    ///
    /// Elements of the case: collection type, index of the offending item, concrete item error.
    case item(CollectionType, Int, ItemError)
    
    public var description: String {
        switch self {
        case let .design(error): error.description
        case let .collection(type, error): "Error in \(type): " + error.description
        case let .item(type, index, error): "Error in \(type) at index \(index): " + error.description
        }
    }
    
    public var hint: String? {
        switch self {
        case let .design(error): error.hint
        case let .collection(_, error): error.hint
        case let .item(_, _, error): error.hint
        }
    }

    /// Error of unspecified type that should be caught and wrapped as .item error by the caller.
    struct IndexedItemError: Error, Equatable {
        let index: Int
        let error: ItemError
        init(_ index: Int, _ error: ItemError) {
            self.index = index
            self.error = error
        }
    }
    
    public enum CollectionType: Sendable, Equatable, CustomStringConvertible {
        case objects
        case composites
        case history
        
        public var description: String {
             switch self {
             case .objects: "object versions"
             case .composites: "composite versions"
             case .history: "history points"
             }
        }
    }

    // TODO: Do we still need this?
    public enum CollectionError: Error, Equatable, Sendable, CustomStringConvertible {
        
        public var description: String {
            "unknown error"
        }
        public var hint:String? { nil }
    }
    
    public enum ItemError: Error, Equatable, Sendable, CustomStringConvertible {
        case unknownEntityType(String)
        case unknownID(RawEntityID)
        
        // Identity
        /// Unable to reserve requested foreign ID as given type.
        case reservationConflict(IdentityKind, RawEntityID)
        case duplicateForeignID(RawEntityID)
        
        // Object version-specific
        case missingObjectType
        case unknownObjectType(String)
        case unknownTopologyType(String)
        case invalidTopologyType
        case topologyTypeMismatch(TopologyType)
        
        // Composite-specific
        case unknownObjectVersionID(RawEntityID)
        case duplicateObject(ObjectID, index: Int)
        case brokenStructuralIntegrity(StructuralIntegrityError)

        // Other
        case duplicateName(String)
        case duplicateSequence(Int)
        case duplicateCompositeSelection(RawEntityID)
        case unknownBaseHistoryPoint(RawEntityID)
        case baseHistoryPointNotEarlier(RawEntityID)

        public var description: String {
            switch self {
            case let .unknownEntityType(type): "Unknown design entity type '\(type)'"
            case let .unknownID(id): "Unknown ID '\(id)'"

            // Identity reservation
            case let .reservationConflict(type, id): "Conflict during ID reservation for '\(id)' of type \(type)"
            case let .duplicateForeignID(id): "Duplicate ID '\(id)'"

            // Object version-specific
            case .missingObjectType: "Missing object type name"
            case let .unknownObjectType(type): "Unknown object type '\(type)'"
            case let .unknownTopologyType(type): "Unknown topology type '\(type)'"
            case .invalidTopologyType: "Invalid topology type"
            case let .topologyTypeMismatch(type): "Topology type mismatch for type '\(type)'"

            // Composite-specific
            case let .unknownObjectVersionID(id): "Unknown object version ID '\(id)'"
            case let .duplicateObject(id, index): "Duplicate object identity '\(id)' at index \(index)"
            case let .brokenStructuralIntegrity(error): "Broken structural integrity: \(error)"

            case let .duplicateName(name): "Duplicate name '\(name)'"
                
            case let .duplicateSequence(seq): "Duplicate sequence number \(seq)"
            case let .duplicateCompositeSelection(id): "Duplicate composite selection for version '\(id)'"
            case let .unknownBaseHistoryPoint(id): "Unknown base history point \(id)"
            case let .baseHistoryPointNotEarlier(id): "Base history point \(id) is not earlier than its dependent point"
            }
        }
        
        public var hint: String? {
            switch self {
            case .unknownEntityType(_): nil
            case .unknownID(_): nil

            // Identity reservation
            case .reservationConflict(_,_): "Try different identity strategy or check entity references"
            case .duplicateForeignID(_): "Make sure that the ID is unique"

            // Object version-specific
            case .missingObjectType: "Provide a correct object type name according to the metamodel the design conforms to"
            case .unknownObjectType(_): "Check design metamodel for available object types"
            case .unknownTopologyType(_):
                "Check foreign/raw design format documentation for valid topology types"
            case .invalidTopologyType,
                 .topologyTypeMismatch(_):  "Check foreign/raw design format documentation"

            // Composite-specific
            case .unknownObjectVersionID(_): "Make sure all references are valid within the loaded raw design/object versions"
            case .duplicateObject(_, _): "Object ID must be unique in a composite or a loading batch"
            case .brokenStructuralIntegrity(_): "The loaded batch is either of a different version, different metamodel or it is corrupted"

            case .duplicateName(_): nil
            case .duplicateSequence(_): nil
            case .duplicateCompositeSelection(_): nil
            case .unknownBaseHistoryPoint(_): nil
            case .baseHistoryPointNotEarlier(_): "A history point's base must refer to an earlier point"
            }
        }


    }
    
    public enum DesignError: Error, Equatable, Sendable, CustomStringConvertible {
        case namedReferenceTypeMismatch(String)
        case unknownCompositeVersion(RawEntityID)
        case unknownHistoryHead(RawEntityID)
        case missingHistoryHead
        case missingHistory
        case missingMainRoot
        case missingCurrentMainVersion(RawEntityID)
        case unknownRedoPoint(RawEntityID)
        case unknownRoot(String, RawEntityID)
        case contentOnlyWithRootsOrHistory
        case unknownMetamodel(String, expected: String)

        public var description: String {
            switch self {
            case .namedReferenceTypeMismatch(let name): "Named reference '\(name)' is of different type than existing ID"
            case .unknownCompositeVersion(let id): "Unknown composite version '\(id)'"
            case .unknownRoot(let name, let id): "Unknown composite '\(id)' for root '\(name)'"
            case .contentOnlyWithRootsOrHistory: "Content-only raw design has roots or history without composite versions"
            case .unknownMetamodel(let name, let expected): "Unknown metamodel '\(name)' (expected '\(expected)')"
            case .unknownHistoryHead(let id): "Unknown history head \(id)"
            case .missingHistoryHead: "Missing history head"
            case .missingHistory: "Missing history"
            case .missingMainRoot: "Missing main root"
            case .missingCurrentMainVersion(let id): "History head does not select a current version of main composite '\(id)'"
            case .unknownRedoPoint(let id): "Unknown redo point \(id)"
            }
        }
        
        public var hint:String? {
            switch self {
            case .missingHistoryHead: "Non-empty history requires a head"
            case .contentOnlyWithRootsOrHistory: "Remove roots and history from a content-only raw design"
            case .missingHistory: "Provide history with a head that selects the current versions"
            case .missingMainRoot: "Add a 'main' root or import a fragment without composite versions"
            case .missingCurrentMainVersion(_): "The state of the head history point must select a version of the main composite"
            default: nil
            }
            
        }

    }
}
