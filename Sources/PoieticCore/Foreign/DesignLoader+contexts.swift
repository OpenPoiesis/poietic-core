//
//  LoadingContext+NEW.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 15/10/2025.
//

extension DesignLoader {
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
    
    enum IdentityUniqueness {
        case unique   // one raw item owns this identity
        case shared   // many raw items may name the same identity
    }
    struct IdentityCollection {
        let kind: IdentityKind
        let uniqueness: IdentityUniqueness
        let collection: DesignLoaderError.CollectionType
        let rawIDs: [RawEntityID?]
        
    }
    
    struct ObjectIdentity {
        let versionID: ObjectVersionID
        let objectID: ObjectID
    }

    struct CompositeIdentity {
        let versionID: CompositeVersionID
        let compositeID: CompositeID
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
        
        let compositeIdentities: [CompositeIdentity]
        let objectIdentities: [ObjectIdentity]
        let historyPointIDs: [HistoryPointID]

        // Caches/computed
        /// Mapping between object version ID and its index in the list of object versions.
        ///
        /// This is used for composite content resolution and for error reporting.
        ///
        let versionToObjectMap: [ObjectVersionID:ObjectID]
        let versionToCompositeMap: [CompositeVersionID:CompositeID]
        let compositeIDs: Set<CompositeID>

        internal init(reserved: [PersistentID],
                      rawIDMap: [RawEntityID : PersistentID],
                      compositeIdentities: [CompositeIdentity],
                      objectIdentities: [ObjectIdentity],
                      historyPointIDs: [HistoryPointID])
        {
            self.reserved = reserved
            self.rawIDMap = rawIDMap
            self.compositeIdentities = compositeIdentities
            self.objectIdentities = objectIdentities
            self.historyPointIDs = historyPointIDs

            var objMap: [ObjectVersionID:ObjectID] = [:]
            for identity in objectIdentities {
                assert(objMap[identity.versionID] == nil, "Duplicate object version ID \(identity.versionID)")
                objMap[identity.versionID] = identity.objectID
            }
            self.versionToObjectMap = objMap

            var compIDs: Set<CompositeID> = Set()
            var compMap: [CompositeVersionID:CompositeID] = [:]
            for identity in compositeIdentities {
                assert(compMap[identity.versionID] == nil, "Duplicate composite version ID \(identity.versionID)")
                compMap[identity.versionID] = identity.compositeID
                compIDs.insert(identity.compositeID)
            }
            self.versionToCompositeMap = compMap
            self.compositeIDs = compIDs
        }

        subscript(foreignID: RawEntityID) -> PersistentID? {
            return rawIDMap[foreignID]
        }
    }

    /// Data of an object version where the references, topology type, topology references
    /// are resolved. Attributes are prepared.
    ///
    /// - Note: If the loader has option ``DesignLoader/Options/useIDAsNameAttribute``, and if the
    ///   corresponding raw object version ID is defined as string, then the string ID
    ///   will be used as an attribute `name`, if it is not provided explicitly. This is a backward
    ///   compatibility feature that will be removed in the future.
    ///
    class ResolvedObjectVersion {
        /// Final object version ID.
        ///
        /// If the phase is `Phase/empty` then the property contains an ID that is being requested.
        /// Actual reserved ID will depend on the identity strategy.
        ///
        let versionID: ObjectVersionID
        /// Requested or reserved object ID.
        ///
        /// If the phase is `Phase/empty` then the property contains an ID that is being requested.
        /// Actual reserved ID will depend on the identity strategy.
        ///
        let objectID: ObjectID
        
        let typeName: String
        
        let topologyType: TopologyType?
        let topologyReferences: [ObjectID]
        
        let attributes: [String:Variant]?
        
        internal init(snapshotID: ObjectVersionID,
                      objectID: ObjectID,
                      typeName: String,
                      topologyType: TopologyType?,
                      topologyReferences: [ObjectID] = [],
                      attributes: [String:Variant]? = nil) {
            self.versionID = snapshotID
            self.objectID = objectID
            self.typeName = typeName
            self.topologyType = topologyType
            self.topologyReferences = topologyReferences
            self.attributes = attributes
        }
    }
    
    /// A composite with assigned object version IDs, so that the composite version can be constructed.
    ///
    struct ResolvedComposite {
        let compositeID: CompositeID
        let versionID: CompositeVersionID
        let members: [ObjectVersionID]
    }
    
    struct CompositeResolution {
        let composites: [ResolvedComposite]
    }
    
    /// All object versions in the loading batch (from raw design or list of raw objects) that have
    /// all references resolved.
    ///
    struct ObjectResolution {
        let objects: [ResolvedObjectVersion]
        let identities: IdentityResolution
//        
//        subscript(id: ObjectVersionID) -> ResolvedObjectVersion? {
//            guard let index = identities.versionToObjectMap[id] else { return nil }
//            return objects[index]
//        }
    }
}
