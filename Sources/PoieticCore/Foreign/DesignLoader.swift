//
//  RawDesignLoader.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 04/05/2025.
//

// FIXME: Introduce DesignLoaderError.internalError and use instead of precondition failures (be nicer to the user)

/*
 
             validate
                 ↓
         resolveIdentities
                 ↓
     ┌────────────┴────────────┐
     ↓                         ↓
resolveFrames          resolveObjectSnapshots
     ↓                         ↓
     └────────────┬────────────┘
                  ↓
            createSnapshots
                  ↓
     ┌────────────┴────────────┐
     ↓                         ↓
insertFrames          plane.unsafeInsert
     ↓
resolveNamedReferences
     ↓
finaliseDesign

 */


/// Object that loads raw representation of design or raw object snapshots into a design.
///
/// The design loader is the primary way of constructing whole design or its components from
/// foreign representations that were converted into raw design entities
/// (``RawSnapshot``, ``RawPlane``, ``RawDesign``, ...).
///
/// The typical application use-cases for the design loader are:
///
/// - Create a design from an external representation such as a file. See ``JSONDesignReader`` and
///   ``load(_:)``.
/// - Import from another design or paste from a pasteboard during Copy & Paste operation:
///   ``load(_:into:identityStrategy:)``.
///
/// The main responsibilities of the deign loader are:
///
/// - Validation of raw design
/// - Reservation of object identities.
/// - Resolution of entity references
/// - Creation of entities (object snapshots, planes, ...)
///
/// - SeeAlso: ``JSONDesignReader``, ``JSONDesignWriter``
///
/// - Note: The loader uses the legacy interchange vocabulary: `plane` means composite version and `snapshot` means object version. The names are kept until the interchange format is migrated.
public class DesignLoader {
    /// Metamodel that is used for lookup and validation during loading process.
    ///
    /// Main uses of metamodel in the design loader:
    ///
    /// - Assigning object types to object snapshots based on object type name.
    /// - Providing default attribute values.
    /// - Determining default structural type
    ///
    public let metamodel: Metamodel
    
    let compatibilityVersion: SemanticVersion?
    static let MakeshiftJSONLoaderVersion = SemanticVersion(0, 0, 1)
    
    /// Options to control the loading process.
    public let options: Options
    
    /// Strategy how identities are reserved when loading the raw design.
    ///
    /// For example, when pasting from a pasteboard, we want to preserve if possible and
    /// create new so we do not cause conflicts.
    ///
    /// ```swift
    /// let rawDesign: RawDesign  // Raw design we decoded from pasteboard
    /// let trans: TransientPlane // Transaction into which we "paste"
    /// let loader = DesignLoader(metamodel: StockFlowMetamodel)
    ///
    /// try loader.load(rawDesign, identityStrategy: .preserveOrCreate)
    /// ```
    ///
    public enum IdentityStrategy {
        /// Loading operation requires that all provided identities are preserved.
        ///
        /// Typical use-case is restoration of a whole design.
        case requireProvided
        
        // Identities are preserved, if they are available. Otherwise new identities will be
        // created. Typical use case is pasting from a pasteboard or importing into existing plane.
        case preserveOrCreate
        
        /// All identities will be created as new.
        case createNew
    }
    
    /// Options of the loading process.
    ///
    public struct Options: OptionSet, Sendable {
        public typealias RawValue = Int
        
        public var rawValue: Int
        public init() {
            self.rawValue = 0
        }
        public init(rawValue: Int) {
            self.rawValue = rawValue
        }
        
        /// When snapshot ID is a string, use it as a name attribute, if not present.
        public static let useIDAsNameAttribute = Options(rawValue: 1 << 0)
        /// Collect orphaned snapshots into a single plane. The orphaned snapshots must satisfy
        /// structural integrity requirements.
        ///
        /// This option is used only when loading whole design. Has no effect on loading into a
        /// plane.
        public static let collectOrphans = Options(rawValue: 2 << 0)
    }
    
    /// Create a design loader for design that conform to given metamodel.
    ///
    public init(metamodel: Metamodel, options: Options = Options(), compatibilityVersion version: SemanticVersion? = nil) {
        self.metamodel = metamodel
        self.compatibilityVersion = version
        self.options = options
    }

    // MARK: - Loading
    
    /// Loads a raw design and creates new design.
    ///
    /// The loader goes through following process:
    ///
    /// 1. Validate the raw design for duplicates.
    /// 2. Reserve identities.
    /// 2. Create snapshots and planes.
    /// 4. Create a new design.
    ///
    public func load(_ rawDesign: RawDesign) throws (DesignLoaderError) -> Design {
        // The loader uses something similar to a pipeline pattern.
        // Stages are separate steps that use only relevant processing context and produce value for the next step.
        let design: Design = Design(metamodel: metamodel)
        let validationResolution = try validate(
            rawDesign: rawDesign,
            identityManager: design.identityManager
        )

        let identityResolution = try resolveIdentities(
            resolution: validationResolution,
            identityStrategy: .requireProvided
        )

        let snapshotResolution = try resolveObjectSnapshots(
            resolution: validationResolution,
            identities: identityResolution,
        )
        

        let frameResolution: PlaneResolution
        if options == .collectOrphans && validationResolution.rawPlanes.count == 0 {
            frameResolution = try resolveOrphansPlane(
                resolution: validationResolution,
                identities: identityResolution,
            )
        }
        else {
            frameResolution = try resolvePlanes(
                resolution: validationResolution,
                identities: identityResolution,
            )
        }
        
        let snapshots = try createSnapshots(resolution: snapshotResolution)

        var snapshotMap: [ObjectVersionID:ObjectVersion] = [:]
        for snapshot in snapshots {
            snapshotMap[snapshot.versionID] = snapshot
        }

        try insertPlanes(
            resolvedPlanes: frameResolution.planes,
            snapshotMap: snapshotMap,
            into: design
        )

        // FIXME: [IMPORTANT] We need guarantee that the raw design corresponds to the identity reservations
        let namedReferences = try resolveNamedReferences(
            rawDesign: rawDesign,
            identities: identityResolution
        )
        
        try finaliseDesign(design: design,
                           roots: identityResolution.roots,
                           namedReferences: namedReferences)
        
        design.identityManager.use(reserved: identityResolution.reserved)
        
        return design
    }
    
    /// Loads current plane of the design into a transient plane.
    ///
    /// This is used for foreign design imports and for performing paste from a pasteboard
    /// (clipboard).
    ///
    /// Requirements for the raw design:
    ///
    /// - If the raw design has one or more planes, then current plane must be set and that plane will be loaded.
    /// - If the raw design has no planes: All snapshots will be treated as snapshot of a single plane.
    ///
    @discardableResult
    public func load(_ rawDesign: RawDesign,
                     into plane: CompositeDraft,
                     identityStrategy: IdentityStrategy = .preserveOrCreate)
    throws (DesignLoaderError) -> [ObjectID]
    {
        var snapshots: [RawSnapshot] = []
        
        if let currentFrameID = rawDesign.currentPlaneID {
            guard let planeIndex = rawDesign.planes.firstIndex(where: { $0.id == currentFrameID }) else {
                throw .design(.unknownPlaneID(currentFrameID))
            }
            
            let currentPlane = rawDesign.planes[planeIndex]
            
            for snapshotID in currentPlane.snapshots {
                guard let snapshot = rawDesign.first(snapshotWithID: snapshotID) else {
                    throw .item(.planes, planeIndex, .unknownID(snapshotID))
                }
                snapshots.append(snapshot)
            }
        }
        else {
            guard rawDesign.planes.isEmpty else {
                throw .design(.missingCurrentPlane)
            }
            snapshots = rawDesign.snapshots
        }
        return try load(snapshots, into: plane, identityStrategy: identityStrategy)
    }
    
    /// Load raw snapshots into a transient plane.
    ///
    /// This method is intended to be used when importing external planes or for pasting in the
    /// Copy & Paste mechanism.
    ///
    /// - Parameters:
    ///     - rawSnapshots: List of raw snapshots to be loaded into the plane.
    ///     - plane: Plane into which the object snapshots will be loaded.
    ///     - identityStrategy: Strategy used to generate or preserve provided raw IDs.
    ///       Recommended to use ``IdentityStrategy/preserveOrCreate`` strategy.
    ///
    /// - Returns: List of object IDs of inserted object snapshots. Caller might do adjustments
    ///   to the imported snapshots, for example offset their location on consecutive paste
    ///   operation.
    ///
    /// Loading process:
    ///
    /// 1. Validate snapshots for duplicate IDs.
    /// 2. Reserve identities according to provided ``IdentityStrategy``.
    /// 3. Resolve snapshot references.
    /// 4. Create object snapshot instances.
    /// 5. Insert snapshots into plane.
    ///
    /// - Note: The references of ``rawSnapshots`` are resolved _only_ within the provided object
    ///  snapshots. Any references from ``rawSnapshots`` that are not contained in the input
    ///  parameter are considered invalid. As a consequence, there can not be references to existing
    ///  objects in the ``plane``.
    ///
    @discardableResult
    internal func load(_ rawSnapshots: [RawSnapshot],
                       into plane: CompositeDraft,
                       identityStrategy: IdentityStrategy = .requireProvided)
    throws (DesignLoaderError) -> [ObjectID] {
        let identityResolution: DesignLoader.IdentityResolution
        
        let rawDesign = RawDesign(snapshots: rawSnapshots)

        let validationResolution = try validate(
            rawDesign: rawDesign,
            identityManager: plane.transaction.design.identityManager
        )
        
        // FIXME: [IMPORTANT] Release reservations from here:
        identityResolution = try resolveIdentities(
            resolution: validationResolution,
            identityStrategy: identityStrategy,
            unavailableIDs: Set(plane.objectIDs)
        )
        
        let snapshotResolution = try resolveObjectSnapshots(
            resolution: validationResolution,
            identities: identityResolution
        )
        
        // Validate duplicates of object ID within all snapshots. Design is considered single-plane
        var seen: Set<ObjectID> = Set()
        for (i, snapshot) in snapshotResolution.objectSnapshots.enumerated() {
            guard !seen.contains(snapshot.objectID) else {
                throw .item(.objectSnapshots, i, .duplicateObject(i))
            }
            seen.insert(snapshot.objectID)
        }

        let snapshots = try createSnapshots(resolution: snapshotResolution)
        
        // FIXME: [IMPORTANT] Release reservations above ^^ to here.

        plane.unsafeInsert(snapshots, reservations: snapshotResolution.identities.reserved)
        
        do {
            // TODO: [WIP] Is this needed? The caller is validating the plane anyway before accept().
            try StructuralValidator.validate(objects: snapshots, in: plane)
        }
        catch {
            throw .item(.planes, 0, .brokenStructuralIntegrity(error))
        }
        return snapshots.map { $0.objectID }
    }
    
    // MARK: - Planes
    
    internal func resolvePlanes(resolution: ValidationResolution,
                                identities: IdentityResolution)
    throws (DesignLoaderError) -> PlaneResolution
    {
        guard let mainCompositeID = identities.roots[IdentityResolution.MainRootName] else {
            // TODO: This precondition is temporary before we fully migrate to composites.
            preconditionFailure("Missing root composite named 'main'")
        }
        precondition(resolution.rawPlanes.count == identities.planeIDs.count)
        
        var resolvedPlanes: [ResolvedPlane] = []
        
        var planeIndex = 0
        for (planeID, rawFrame) in zip(identities.planeIDs, resolution.rawPlanes) {
            let ids: [ObjectVersionID]
            
            do {
                ids = try resolvePlane(rawFrame, identities: identities)
            }
            catch {
                throw .item(.planes, planeIndex, error)
            }
            let resolved = ResolvedPlane(compositeID: mainCompositeID,
                                         versionID: planeID,
                                         snapshots: ids)
            resolvedPlanes.append(resolved)
            planeIndex += 1
        }
        
        return PlaneResolution(planes: resolvedPlanes)
    }

    internal func resolveOrphansPlane(resolution: ValidationResolution,
                                      identities: IdentityResolution)
    throws (DesignLoaderError) -> PlaneResolution
    {
        guard let mainCompositeID = identities.roots[IdentityResolution.MainRootName] else {
            // TODO: This precondition is temporary before we fully migrate to composites.
            preconditionFailure("Missing root composite named 'main'")
        }
        precondition(resolution.rawPlanes.count == 0) // We have no planes requested ...
        precondition(identities.planeIDs.count == 1) // ... yet we reserved one ID for us here.

        let resolved = ResolvedPlane(compositeID: mainCompositeID,
                                     versionID: identities.planeIDs[0],
                                     snapshots: identities.snapshotIDs)
        
        return PlaneResolution(planes: [resolved])
    }

    
    /// - Returns: List of indices of object snapshots in the list of all snapshots.
    ///
    internal func resolvePlane(_ plane: RawPlane, identities: IdentityResolution)
    throws (DesignLoaderError.ItemError) -> [ObjectVersionID]
    {
        var ids: [ObjectVersionID] = []
        var seenObjects: Set<ObjectID> = []

        for (objectIndex, foreignSnapshotID) in plane.snapshots.enumerated() {
            guard let snapshotID: ObjectVersionID = identities[foreignSnapshotID] else {
                throw .unknownSnapshotID(foreignSnapshotID)
            }

            // Check for duplicate objects (same object with different snapshots in one plane)
            // Get objectID using the snapshot index
            guard let snapshotIndex = identities.snapshotIndex[snapshotID] else {
                preconditionFailure("Snapshot ID must be in index")
            }
            let objectID = identities.objectIDs[snapshotIndex]

            if seenObjects.contains(objectID) {
                throw .duplicateObject(objectIndex)
            }
            seenObjects.insert(objectID)

            ids.append(snapshotID)
        }
        return ids
    }
    
    internal func insertPlanes(resolvedPlanes: [ResolvedPlane],
                               snapshotMap: [ObjectVersionID:ObjectVersion],
                               into design: Design)
    throws (DesignLoaderError)
    {
        var planes: [CompositeVersion] = []
        
        for (i, resolvedPlane) in resolvedPlanes.enumerated() {
            precondition(!design.contains(version: resolvedPlane.versionID))
            let planeSnapshots = resolvedPlane.snapshots.compactMap { snapshotMap[$0] }
            
            let version = CompositeVersion(compositeID: resolvedPlane.compositeID,
                                           versionID: resolvedPlane.versionID,
                                           objects: planeSnapshots)
            
            do {
                try StructuralValidator.validate(objects: planeSnapshots, in: version)
            }
            catch {
                throw .item(.planes, i, .brokenStructuralIntegrity(error))
            }
            planes.append(version)
        }
        for plane in planes {
            design.unsafeInsert(plane)
        }
    }
    
    
    // MARK: - Finalise
    
    struct NamedReference {
        let type: IdentityKind
        let id: PersistentID
    }
    struct NamedReferenceList {
        let type: IdentityKind
        let ids: [PersistentID]
    }
    func resolveNamedReferences(
        rawDesign: RawDesign,
        identities: IdentityResolution
    )
    throws (DesignLoaderError) -> ResolvedNamedReferences
    {
        // FIXME: [IMPORTANT] We need guarantee that the raw design corresponds to the identity reservations
        let systemReferences: [String:NamedReference]
        let userReferences: [String:NamedReference]
        let systemLists: [String:NamedReferenceList]
        let userLists: [String:NamedReferenceList]
        
        do {
            try systemReferences = makeNamedReferences(rawDesign.systemReferences,
                                                       identities: identities)
        }
        catch {
            throw .item(.systemReferences, error.index, error.error)
        }
        
        
        do {
            try userReferences = makeNamedReferences(rawDesign.userReferences,
                                                     identities: identities)
        }
        catch {
            throw .item(.userReferences, error.index, error.error)
        }
        
        do {
            try systemLists = makeNamedReferenceList(rawDesign.systemLists,
                                                     identities: identities)
        }
        catch {
            throw .item(.systemLists, error.index, error.error)
        }
        do {
            try userLists = makeNamedReferenceList(rawDesign.userLists,
                                                   identities: identities)
        }
        catch {
            throw .item(.userLists, error.index, error.error)
        }
        
        return ResolvedNamedReferences(
            systemLists: systemLists,
            systemReferences: systemReferences,
            userLists: userLists,
            userReferences: userReferences
        )
    }
    
    internal func makeNamedReferences(_ refs: [RawNamedReference],
                                      identities: IdentityResolution)
    throws (DesignLoaderError.IndexedItemError) -> [String:NamedReference]
    {
        var map: [String:NamedReference] = [:]
        for (index, ref) in refs.enumerated() {
            guard let type = entityType(ref.type) else { preconditionFailure("Validation failed") }
            guard let idValue = identities[ref.id] else {
                throw DesignLoaderError.IndexedItemError(index, .unknownID(ref.id))
            }
            map[ref.name] = NamedReference(type: type, id: idValue)
        }
        return map
    }
    
    func makeNamedReferenceList(_ lists: [RawNamedList],
                                identities: IdentityResolution)
    throws (DesignLoaderError.IndexedItemError) -> [String:NamedReferenceList]
    {
        var result: [String:NamedReferenceList] = [:]
        
        for (listIndex, list) in lists.enumerated() {
            guard let type = entityType(list.itemType) else {
                throw DesignLoaderError.IndexedItemError(listIndex, .unknownEntityType(list.itemType))
            }
            
            var values: [PersistentID] = []
            
            for rawID in list.ids {
                guard let idValue = identities[rawID] else {
                    throw DesignLoaderError.IndexedItemError(listIndex, .unknownID(rawID))
                }
                values.append(idValue)
            }
            result[list.name] = NamedReferenceList(type: type, ids: values)
        }
        return result
    }
    
    func entityType(_ string: String) -> IdentityKind? {
        // Note: This is version-dependent. Currently 0.0.1
        switch string {
        case "object": .object
        case "plane": .compositeVersion
        case "snapshot": .objectVersion
        default: nil
        }
    }

    internal func finaliseDesign(design: Design,
                                 roots: [String:CompositeID],
                                 namedReferences: ResolvedNamedReferences)
    throws (DesignLoaderError)
    {
        // Precondition: IDs must be validated
        if let list = namedReferences.systemLists["undo"] {
            guard list.type == .compositeVersion else {
                throw .design(.namedReferenceTypeMismatch("undo"))
            }
            design.undoList = list.ids
        }
        if let list = namedReferences.systemLists["redo"] {
            guard list.type == .compositeVersion else {
                throw .design(.namedReferenceTypeMismatch("redo"))
            }
            design.redoList = list.ids
        }
        if options == .collectOrphans && design.versions.count == 1,
           let onlyFrameID = design.versions.first?.id
        {
            design.currentVersionID = onlyFrameID
        }
        else if let ref = namedReferences.systemReferences["current_plane"] {
            guard ref.type == .compositeVersion else {
                throw .design(.namedReferenceTypeMismatch("current_plane"))
            }
            design.currentVersionID = ref.id
        }

        if let id = roots["main"] {
            design.mainCompositeID = id
        }
        
        // CurrentFrameID must be set when there is history.
        if design.currentVersion == nil
            && (!design.undoList.isEmpty || !design.redoList.isEmpty)
        {
            throw .design(.missingCurrentPlane)
        }

        for (name, ref) in namedReferences.userReferences {
            if ref.type == .compositeVersion {
                design.unsafeAssignName(name: name, versionID: ref.id)
            }
        }

    }
}
