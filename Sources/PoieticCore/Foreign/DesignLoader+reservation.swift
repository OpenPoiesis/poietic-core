//
//  DesignLoader+reservation.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 14/10/2025.
//

// TODO: Rename to +identity
// TODO: [IMPORTANT] Remove possibility to have empty IDs in the raw design

extension DesignLoader { // Reservation of identities

    /// Reserves identities for entities in the raw design, such as snapshots, objects and planes.
    ///
    /// The identities are reserved according to the identity strategy
    /// (``DesignLoader.IdentityStrategy``).
    ///
    /// Strategy
    /// - Snapshot ID, Plane ID:
    ///     - some provided: ID will be reserved if available, if not then duplicate error is thrown.
    ///     - `nil`: New ID will be created and reserved, snapshot will be considered an orphan.
    /// - Object ID:
    ///     - some provided: ID will be reserved if available. If it is already used, it must be
    ///       an object ID, otherwise type mismatch error is thrown.
    ///     - `nil`: New ID will be created and reserved.
    ///
    /// You typically do not need to call this method, it is called in ``load(_:)``
    /// and ``load(_:into:)-1o6qf``. It is provided for more customised loading.
    ///
    /// ## Orphans
    ///
    /// If ID is not provided, it will be generated. However, that object is considered an orphan
    /// and it will not be able to refer to it from other entities.
    ///
    /// Orphaned snapshots will be ignored. Objects with orphaned object identity will be preserved.
    ///
    /// - Precondition: The context must be in the initialization phase.
    internal func resolveIdentities(resolution: ValidationResolution,
                                    identityStrategy: IdentityStrategy,
                                    unavailableIDs: Set<PersistentID> = Set())
        throws (DesignLoaderError) -> IdentityResolution
    {
        var reservation = ReservationContext(unavailableIDs: unavailableIDs)
        
        // Reservation Phase 1: Reserve those IDs we can
        switch identityStrategy {
        case .createNew:
            break // Nothing to create, all identities will be new
        case .preserveOrCreate:
            try reserveIdentitiesWithAutoStrategy(resolution, reservation: &reservation)
        case .requireProvided:
            try reserveIdentitiesWithRequireStrategy(resolution, reservation: &reservation)
        }

        // Reservation Phase 2: Create those IDs we do not have
        let rawPlaneIDs: [RawEntityID?]
        if options == .collectOrphans && resolution.rawPlanes.isEmpty {
            rawPlaneIDs = [nil] // Request one new ID for the orphan's plane
        }
        else {
            rawPlaneIDs = resolution.rawPlanes.map { $0.id }
        }
        let rawSnapshotIDs = resolution.rawSnapshots.map { $0.snapshotID }
        let rawObjectIDs = resolution.rawSnapshots.map { $0.objectID }

        let planeIDs: [CompositeVersionID] = finaliseReservation(
            ids: rawPlaneIDs,
            type: .compositeVersion,
            reservation: &reservation,
            identityManager: resolution.identityManager
        )
        let snapshotIDs: [ObjectVersionID] = finaliseReservation(
            ids: rawSnapshotIDs,
            type: .objectVersion,
            reservation: &reservation,
            identityManager: resolution.identityManager
        )
        let objectIDs: [ObjectID] = finaliseReservation(
            ids: rawObjectIDs,
            type: .object,
            reservation: &reservation,
            identityManager: resolution.identityManager
        )
        // Sanity checks
        assert(planeIDs.count == rawPlaneIDs.count)
        assert(snapshotIDs.count == rawSnapshotIDs.count)
        assert(objectIDs.count == rawObjectIDs.count)

        // Create snapshot index – used for resolving planes
        var snapshotIndex: [ObjectVersionID:Int] = [:]
        for (index, id) in snapshotIDs.enumerated() {
            assert(snapshotIndex[id] == nil, "Duplicate snapshot ID \(id)")
            snapshotIndex[id] = index
        }

        let mainID = resolution.identityManager.reserveNew(type: .composite)
        reservation.reserved.append(mainID)
        let roots: [String:CompositeID] = [
            IdentityResolution.MainRootName: mainID
        ]
        
        return IdentityResolution(
            reserved: reservation.reserved,
            rawIDMap: reservation.rawIDMap,
            planeIDs: planeIDs,
            snapshotIDs: snapshotIDs,
            objectIDs: objectIDs,
            snapshotIndex: snapshotIndex,
            roots: roots
        )
    }
    
    internal func reserveIdentitiesWithAutoStrategy(_ context: ValidationResolution,
                                                    reservation: inout ReservationContext)
        throws (DesignLoaderError)
    {
        let planeIDs = context.rawPlanes.compactMap { $0.id }
        let snapshotIDs = context.rawSnapshots.compactMap { $0.snapshotID }
        let objectIDs = context.rawSnapshots.compactMap { $0.objectID }

        reserveAvailable(ids: planeIDs,
                         type: .compositeVersion,
                         reservation: &reservation,
                         identityManager: context.identityManager)
        reserveAvailable(ids: snapshotIDs,
                         type: .objectVersion,
                         reservation: &reservation,
                         identityManager: context.identityManager)
        reserveAvailableObjectIDs(ids: objectIDs,
                         reservation: &reservation,
                         identityManager: context.identityManager)
    }

    internal func reserveIdentitiesWithRequireStrategy(_ context: ValidationResolution,
                                                       reservation: inout ReservationContext)
        throws (DesignLoaderError)
    {
        let rawPlaneIDs = context.rawPlanes.map { $0.id }
        let rawSnapshotIDs = context.rawSnapshots.map { $0.snapshotID }
        let rawObjectIDs = context.rawSnapshots.map { $0.objectID }

        // Reservation Phase 1: Reserve those IDs we can
        do {
            try reserveRequired(
                ids: rawSnapshotIDs,
                type: .objectVersion,
                reservation: &reservation,
                identityManager: context.identityManager
            )
        }
        catch {
            throw .item(.objectSnapshots, error.index, error.error)
        }

        do {
            try reserveRequired(
                ids: rawPlaneIDs,
                type: .compositeVersion,
                reservation: &reservation,
                identityManager: context.identityManager
            )
        }
        catch {
            throw .item(.planes, error.index, error.error)
        }

        do {
            try reserveRequiredObjectIDs(
                ids: rawObjectIDs,
                reservation: &reservation,
                identityManager: context.identityManager
            )
        }
        catch {
            throw .item(.objectSnapshots, error.index, error.error)
        }
    }

    /// Reserve IDs from the list of foreign IDs if possible.
    ///
    /// Only IDs that are convertible to ``EntityID/RawValue`` are considered, non-convertible
    /// are ignored.
    ///
    /// The reserved ID is stored in the context ID map (``LoadingContext/rawIDMap``)
    ///
    internal func reserveAvailable(
        ids foreignIDs: some Collection<RawEntityID>,
        type: IdentityKind,
        reservation: inout ReservationContext,
        identityManager: IdentityManager)
    {
        for foreignID in foreignIDs {
            guard let entityID = foreignID.designEntityID() else { continue }
            if identityManager.reserve(entityID, type: type) {
                precondition(reservation.rawIDMap[foreignID] == nil) // Validation failed
                reservation.rawIDMap[foreignID] = entityID
                reservation.reserved.append(entityID)
            }
        }
    }

    internal func reserveAvailableObjectIDs(
        ids foreignIDs: some Collection<RawEntityID>,
        reservation: inout ReservationContext,
        identityManager: IdentityManager)
    {
        for foreignID in foreignIDs {
            guard let objectID = foreignID.designEntityID() else { continue }
            guard !reservation.unavailableIDs.contains(objectID) else { continue }
            if identityManager.reserveIfNeeded(objectID, type: .object) {
                precondition(reservation.rawIDMap[foreignID] == nil) // Validation failed
                reservation.rawIDMap[foreignID] = objectID
                reservation.reserved.append(objectID)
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
    internal func reserveRequired(
        ids foreignIDs: some Collection<RawEntityID?>,
        type: IdentityKind,
        reservation: inout ReservationContext,
        identityManager: IdentityManager)
    throws (DesignLoaderError.IndexedItemError)
    {
        // TODO: Rethink the error signalling. Returning first offensive seems a bit weird and not very intuitive.
        for (index, foreignID) in foreignIDs.enumerated() {
            guard let foreignID,
                  let entityID = foreignID.designEntityID()
            else { continue }
            
            precondition(reservation.rawIDMap[foreignID] == nil, "Failed validation")

            guard identityManager.reserve(entityID, type: type) else {
                throw DesignLoaderError.IndexedItemError(index, .reservationConflict(type, foreignID))
            }
            reservation.rawIDMap[foreignID] = entityID
            reservation.reserved.append(entityID)
        }
    }
    
    /// Reserve IDs as object IDs from the list of foreign IDs if possible.
    ///
    /// Only IDs that are convertible to ``EntityID/RawValue`` are considered, non-convertible
    /// are ignored.
    ///
    /// Foreign IDs that are contained in the unavailable list (``LoadingContext/unavailableIDs``)
    /// do not satisfy requirement for reservation.
    ///
    /// Otherwise the foreign ID will be ignored.
    ///
    /// - Returns: `nil` if all possible reservations went through, otherwise an index of first ID
    ///   that is convertible but can not be reserved.
    ///
    internal func reserveRequiredObjectIDs(
        ids foreignIDs: some Collection<RawEntityID?>,
        reservation: inout ReservationContext,
        identityManager: IdentityManager)
    throws (DesignLoaderError.IndexedItemError)
    {
        for (index, foreignID) in foreignIDs.enumerated() {
            guard let foreignID,
                  let objectID = foreignID.designEntityID()
            else { continue }
            
            if let existing = reservation.rawIDMap[foreignID],
               identityManager.type(existing) == .object
            {
                continue
            }
            
            else if !reservation.unavailableIDs.contains(objectID),
                    identityManager.reserve(objectID, type: .object) {
            }
            else {
                throw DesignLoaderError.IndexedItemError(index, .reservationConflict(.object, foreignID))
            }
            reservation.rawIDMap[foreignID] = objectID
            reservation.reserved.append(objectID)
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
