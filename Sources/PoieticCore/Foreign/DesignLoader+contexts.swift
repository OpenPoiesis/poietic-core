//
//  LoadingContext+NEW.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 15/10/2025.
//

extension DesignLoader {
    /// Stage 1 context: Validated raw design.
    ///
    /// Used as input for validation.
    ///
    /// Next stage: ``ReservationContext``.
    ///
    struct ValidationResolution {
        // TODO: Include translated object types for named references and lists
        let identityManager: IdentityManager
        /// Validated raw snapshots, no duplicate IDs.
        let rawSnapshots: [RawSnapshot]
        /// Validated raw planes, no duplicate IDs.
        let rawPlanes: [RawPlane]
//        let unavailableIDs: Set<EntityID.RawValue>

        internal init(identityManager: IdentityManager,
                      rawSnapshots: [RawSnapshot] = [],
                      rawPlanes: [RawPlane] = []) {
            self.identityManager = identityManager
            self.rawSnapshots = rawSnapshots
            self.rawPlanes = rawPlanes
        }
    }
  
    /// Context used during identity reservation.
    ///
    /// Result will be finalised as ``IdentityResolution``.
    ///
    struct ReservationContext {
        let unavailableIDs: Set<PersistentID>
        /// All reserved IDs regardless of their type. This collection is used to accept or release
        /// the reservations.
        ///
        var reserved: [PersistentID] = []
        
        /// Mapping between raw model references and their actual identities.
        ///
        var rawIDMap: [RawEntityID:PersistentID] = [:]
    }
    
    /// Gathered and reserved identities that will be used through the loading process.
    ///
    class IdentityResolution {
        static let MainRootName = "main"
        /// All reserved IDs regardless of their type. This collection is used to accept or release
        /// the reservations.
        ///
        let reserved: [PersistentID]
        
        /// Mapping between raw model references and their actual identities.
        ///
        let rawIDMap: [RawEntityID:PersistentID]
        
        /// Reserved identities for raw planes.
        ///
        /// The items correspond to ``ValidatedLoadingContext/rawPlanes``.
        ///
        let planeIDs: [CompositeVersionID]

        /// Reserved identities for all snapshots to be loaded.
        ///
        /// The items correspond to ``ValidatedLoadingContext/rawSnapshots``.
        ///
        let snapshotIDs: [ObjectVersionID]
        
        /// Reserved object identities of object snapshots.
        ///
        /// The items correspond to ``snapshotIDs``
        ///
        let objectIDs: [ObjectID]
        
        /// Mapping between snapshot ID and its index in the list of snapshots.
        ///
        /// This is used for plane content resolution and for error reporting.
        ///
        let snapshotIndex: [ObjectVersionID:Int]

        /// Map of named root composites.
        ///
        /// Known names:
        ///
        /// - `main` – composite containing the main model, content
        ///
        let roots: [String:CompositeID]

        internal init(reserved: [PersistentID],
                      rawIDMap: [RawEntityID : PersistentID],
                      planeIDs: [CompositeVersionID],
                      snapshotIDs: [ObjectVersionID],
                      objectIDs: [ObjectID],
                      snapshotIndex: [ObjectVersionID : Int],
                      roots: [String:CompositeID])
        {
            self.reserved = reserved
            self.rawIDMap = rawIDMap
            self.planeIDs = planeIDs
            self.snapshotIDs = snapshotIDs
            self.objectIDs = objectIDs
            self.snapshotIndex = snapshotIndex
            self.roots = roots
        }

        subscript(foreignID: RawEntityID) -> PersistentID? {
            return rawIDMap[foreignID]
        }
    }

    /// Data of an object snapshot where the references, topology type, topology references
    /// are resolved. Attributes are prepared.
    ///
    /// - Note: If the loader has option ``DesignLoader/Options/useIDAsNameAttribute``, and if the
    ///   corresponding raw object snapshot snapshot ID is defined as string, then the string ID
    ///   will be used as an attribute `name`, if it is not provided explicitly. This is a backward
    ///   compatibility feature that will be removed in the future.
    ///
    class ResolvedObjectSnapshot {
        /// Final object snapshot ID.
        ///
        /// If the phase is `Phase/empty` then the property contains an ID that is being requested.
        /// Actual reserved ID will depend on the identity strategy.
        ///
        let snapshotID: ObjectVersionID
        /// Requested or reserved object ID.
        ///
        /// If the phase is `Phase/empty` then the property contains an ID that is being requested.
        /// Actual reserved ID will depend on the identity strategy.
        ///
        let objectID: ObjectID
        
        let typeName: String
        
        let structureType: TopologyType?
        let structureReferences: [ObjectID]
        
        let attributes: [String:Variant]?
        
        internal init(snapshotID: ObjectVersionID,
                      objectID: ObjectID,
                      typeName: String,
                      structuralType: TopologyType?,
                      structureReferences: [ObjectID] = [],
                      attributes: [String:Variant]? = nil) {
            self.snapshotID = snapshotID
            self.objectID = objectID
            self.typeName = typeName
            self.structureType = structuralType
            self.structureReferences = structureReferences
            self.attributes = attributes
        }
    }
    
    /// Plane with assigned object snapshot IDs, so that the plane can be constructed.
    ///
    struct ResolvedPlane {
        let compositeID: CompositeID
        let versionID: CompositeVersionID
        let snapshots: [ObjectVersionID]
    }
    
    struct PlaneResolution {
        let planes: [ResolvedPlane]
    }
    
    /// All snapshots in the loading batch (from raw design or list of raw snapshots) that have
    /// all references resolved.
    ///
    struct SnapshotResolution {
        let objectSnapshots: [ResolvedObjectSnapshot]
        let identities: IdentityResolution
        
        subscript(id: ObjectVersionID) -> ResolvedObjectSnapshot? {
            guard let index = identities.snapshotIndex[id] else { return nil }
            return objectSnapshots[index]
        }
    }

    struct ResolvedNamedReferences {
        let systemLists: [String:NamedReferenceList]
        let systemReferences: [String:NamedReference]
        let userLists: [String:NamedReferenceList]
        let userReferences: [String:NamedReference]
    }
}
