//
//  DesignLoader+reservation.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 14/10/2025.
//

// TODO: Rename to +identity
// TODO: [IMPORTANT] Remove possibility to have empty IDs in the raw design

extension DesignLoader { // Reservation of identities

    /// Reserves identities for entities in the raw design, such as object versions, objects and composites.
    ///
    /// The identities are reserved according to the identity strategy
    /// (``DesignLoader.IdentityStrategy``).
    ///
    /// Strategy
    /// - Object version ID, composite version ID:
    ///     - some provided: ID will be reserved if available, if not then duplicate error is thrown.
    ///     - `nil`: New ID will be created and reserved; the object version is considered an orphan.
    /// - Object ID:
    ///     - some provided: ID will be reserved if available. If it is already used, it must be
    ///       an object ID, otherwise type mismatch error is thrown.
    ///     - `nil`: New ID will be created and reserved.
    ///
    /// You typically do not need to call this method, it is called in ``load(_:)``
    /// and ``load(_:into:identityStrategy:)``. It is provided for more customised loading.
    ///
    /// ## Orphans
    ///
    /// If ID is not provided, it will be generated. However, that object is considered an orphan
    /// and it will not be able to refer to it from other entities.
    ///
    /// Orphaned object versions will be ignored. Objects with orphaned object identity will be preserved.
    ///
    /// - Precondition: The context must be in the initialization phase.
    internal func resolveIdentities(rawDesign: RawDesign,
                                    identityStrategy: IdentityStrategy,
                                    identityManager: IdentityManager,
                                    unavailableIDs: Set<PersistentID> = Set())
        throws (DesignLoaderError) -> IdentityResolution
    {
        var reservation = ReservationContext(unavailableIDs: unavailableIDs)
        var completed = false
        defer {
            if !completed {
                identityManager.freeReservations(reservation.reserved)
            }
        }
        
        let historyPoints: [RawHistoryPoint] = rawDesign.history?.points ?? []
        
        let collections = [
            IdentityCollection(kind: .compositeVersion,
                               uniqueness: .unique,
                               collection: .composites,
                               rawIDs: rawDesign.composites.map(\.versionID)),
            IdentityCollection(kind: .composite,
                               uniqueness: .shared,
                               collection: .composites,
                               rawIDs: rawDesign.composites.map(\.compositeID)),
            IdentityCollection(kind: .objectVersion,
                               uniqueness: .unique,
                               collection: .objects,
                               rawIDs: rawDesign.objects.map(\.versionID)),
            IdentityCollection(kind: .object,
                               uniqueness: .shared,
                               collection: .objects,
                               rawIDs: rawDesign.objects.map(\.objectID)),
            IdentityCollection(kind: .historyPoint,
                               uniqueness: .unique,
                               collection: .history,
                               rawIDs: historyPoints.map(\.id)),
        ]
        
        // Reservation Phase 1: Reserve those IDs we can
        for collection in collections {
            switch identityStrategy {
            case .createNew:
                break // Nothing to create, all identities will be new
            case .preserveOrCreate:
                reserveAvailable(collection,
                                 reservation: &reservation,
                                 identityManager: identityManager)
            case .requireProvided:
                try reserveRequired(collection,
                                    reservation: &reservation,
                                    identityManager: identityManager)
            }
        }
        
        // Reservation Phase 2: Create those IDs we do not have
        var resolved: [IdentityKind:[PersistentID]] = [:]
        for collection in collections {
            let ids = finaliseReservation(
                ids: collection.rawIDs,
                type: collection.kind,
                reservation: &reservation,
                identityManager: identityManager
            )
            assert(resolved[collection.kind] == nil)
            resolved[collection.kind] = ids
        }
        
        guard let compositeIDs = resolved[.composite],
              let compositeVersionIDs = resolved[.compositeVersion],
              let objectIDs = resolved[.object],
              let objectVersionIDs = resolved[.objectVersion],
              let historyPointIDs = resolved[.historyPoint]
        else { fatalError("Malformed identity collections") }

        assert(compositeIDs.count == compositeVersionIDs.count)
        assert(objectIDs.count == objectVersionIDs.count)
        
        let compositeIdentities = zip(compositeVersionIDs, compositeIDs).map { CompositeIdentity(versionID: $0.0, compositeID: $0.1)}
        let objectIdentities = zip(objectVersionIDs, objectIDs).map { ObjectIdentity(versionID: $0.0, objectID: $0.1)}

        let result = IdentityResolution(
            reserved: reservation.reserved,
            rawIDMap: reservation.rawIDMap,
            compositeIdentities: compositeIdentities,
            objectIdentities: objectIdentities,
            historyPointIDs: historyPointIDs
        )
        completed = true
        return result
    }
   
    internal func reserveAvailable(
        _ collection: IdentityCollection,
        reservation: inout ReservationContext,
        identityManager: IdentityManager)
    {
        switch collection.uniqueness {
        case .unique:
            for rawID in collection.rawIDs {
                guard let rawID else { continue }
                guard let persistentID = rawID.designEntityID() else { continue }
                if identityManager.reserve(persistentID, type: collection.kind) {
                    precondition(reservation.rawIDMap[rawID] == nil) // Validation failed
                    reservation.rawIDMap[rawID] = persistentID
                    reservation.reserved.append(persistentID)
                }
            }
        case .shared:
            for rawID in collection.rawIDs {
                guard let rawID else { continue }
                guard let sharedID = rawID.designEntityID() else { continue }
                guard !reservation.unavailableIDs.contains(sharedID) else { continue }
                if let existing = reservation.rawIDMap[rawID],
                   identityManager.type(existing) == collection.kind {
                    continue
                }
                if identityManager.reserveIfNeeded(sharedID, type: collection.kind) {
                    precondition(reservation.rawIDMap[rawID] == nil) // Validation failed
                    reservation.rawIDMap[rawID] = sharedID
                    reservation.reserved.append(sharedID)
                }
            }
        }
    }
    /// Reserve IDs from the list of foreign IDs if possible.
    ///
    /// Only IDs that are convertible to ``EntityID/RawValue`` are considered, non-convertible
    /// are ignored.
    ///
    internal func reserveRequired(
        _ collection: IdentityCollection,
        reservation: inout ReservationContext,
        identityManager: IdentityManager)
    throws (DesignLoaderError)
    {
        switch collection.uniqueness {
        case .unique:
            for (index, rawID) in collection.rawIDs.enumerated() {
                guard let rawID,
                      let persistentID = rawID.designEntityID()
                        else { continue }
                
                precondition(reservation.rawIDMap[rawID] == nil, "Failed validation")
                
                guard identityManager.reserve(persistentID, type: collection.kind) else {
                    throw .item(collection.collection, index, .reservationConflict(collection.kind, rawID))
                }
                reservation.rawIDMap[rawID] = persistentID
                reservation.reserved.append(persistentID)
            }
        case .shared:
            for (index, rawID) in collection.rawIDs.enumerated() {
                guard let rawID,
                      let sharedID = rawID.designEntityID()
                else { continue }
                
                if let existing = reservation.rawIDMap[rawID],
                   identityManager.type(existing) == collection.kind
                {
                    continue
                }
                
                else if !reservation.unavailableIDs.contains(sharedID),
                        identityManager.reserve(sharedID, type: collection.kind) {
                }
                else {
                    throw .item(collection.collection, index, .reservationConflict(collection.kind, rawID))
                }
                reservation.rawIDMap[rawID] = sharedID
                reservation.reserved.append(sharedID)
            }
        }
    }
    
    /// Reserve IDs from the list of foreign IDs if possible.
    ///
    /// Only IDs that are convertible to ``EntityID/RawValue`` are considered, non-convertible
    /// are ignored.
    ///
    /// - Returns: `nil` if all possible reservations went through, otherwise an index of first ID
    ///   that is convertible but can not be reserved.
    ///
    @discardableResult
    internal func finaliseReservation(
        ids foreignIDs: some Collection<RawEntityID?>,
        type: IdentityKind,
        reservation: inout ReservationContext,
        identityManager: IdentityManager) -> [PersistentID]
    {
        var result: [PersistentID] = []
        
        for foreignID in foreignIDs {
            let id: PersistentID
            if let foreignID {
                if let reservedID = reservation.rawIDMap[foreignID] {
                    assert(identityManager.type(reservedID) == type)
                    id = reservedID
                }
                else {
                    id = identityManager.reserveNew(type: type)
                    reservation.rawIDMap[foreignID] = id
                    reservation.reserved.append(id)
                }
            }
            else {
                id = identityManager.reserveNew(type: type)
                reservation.reserved.append(id)
            }
            result.append(id)
        }
        return result
    }

}
