//
//  CompositeVersion.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 10/11/2024.
//

public final class Composite: CustomStringConvertible, RCTableElement {
    public let compositeID: CompositeID
    public var storageKey: CompositeID { compositeID }

    public init(id: CompositeID) {
        self.compositeID = id
    }
    
    public var description: String { "composite(\(compositeID))" }
}

/// Version of a composite – immutable collection of objects.
///
/// Composite versions are created through transactions. To create a derivative composite version
/// from an existing composite version, begin a transaction with ``Design/beginTransaction()``
/// and use ``Transaction/create(deriving:requiredID:)``.
///
/// - SeeAlso: ``CompositeDraft``, ``Transaction``
///
public final class CompositeVersion: CompositeContent, RCTableElement {
    // TODO: [QUESTION] Is it worth to add per-trait and per-type index?

    // TODO: Add reference original version (from which this one was derived to track changes)
    public let compositeID: CompositeID
    
    /// ID of the composite version.
    ///
    /// ID is unique within the design.
    ///
    public let id: CompositeVersionID
    public var storageKey: CompositeVersionID { id }

    /// Object versions contained in the composite version.
    ///
    /// Object versions might be shared between composite versions.
    ///
    internal let _objects: [ObjectVersion]
    @usableFromInline
    internal let _lookup: [ObjectID:ObjectVersion]
    @usableFromInline
    internal let _graph: Graph<ObjectID, DesignObjectEdge>
   
    public var isEmpty: Bool { _objects.isEmpty }
    
    /// Create a new composite version with given ID and with list of objects.
    ///
    /// - Precondition: Objects must have referential integrity.
    ///
    init(compositeID: CompositeID, versionID: CompositeVersionID, objects: [ObjectVersion] = []) {
        // TODO: [IMPORTANT] Rename to init(design:id:unsafeObjects:)
        self.compositeID = compositeID
        self.id = versionID
        self._objects = objects
        let lookup = Dictionary(uniqueKeysWithValues: objects.map { ($0.objectID, $0 ) })
        let nodeKeys = objects.compactMap {
            if $0.topology == .node { $0.objectID }
            else { nil }
        }
        let edges: [DesignObjectEdge] = objects.compactMap {
            guard case let .edge(originID, targetID) = $0.topology else {
                return nil
            }
            guard let origin = lookup[originID], let target = lookup[targetID] else {
                return nil
            }
            return DesignObjectEdge($0, origin: origin, target: target)
        }
        self._graph = Graph(nodes: nodeKeys, edges: edges)
        self._lookup = lookup
        // TODO: [IMPORTANT] Enable this
        //        try! self.validateStructure()
    }
    
    /// Get a list of object versions.
    ///
    public var objects: [ObjectVersion] {
        return _objects
    }
    
    public var objectIDs: [ObjectID] {
        _objects.map { $0.objectID }
    }
    
    /// Returns `true` if the composite version contains an object with given object
    /// identity.
    ///
    public func contains(_ id: ObjectID) -> Bool {
        return _lookup[id] != nil
    }
    
    /// Filters the IDs and returns only those that are contained in the composite version.
    public func contained(_ ids: some Collection<ObjectID>) -> [ObjectID] {
        ids.filter { _lookup[$0] != nil }
    }
    
    /// Return an object version with given object ID.
    ///
    /// - Precondition: Composite version must contain object with given ID.
    ///
    public func object(_ id: ObjectID) -> ObjectVersion? {
        return _lookup[id]
    }
}

