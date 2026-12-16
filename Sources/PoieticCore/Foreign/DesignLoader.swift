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

        // 1. Validate
        // -----------
        let validationResolution = try validate(
            rawDesign: rawDesign,
            identityManager: design.identityManager
        )

        // 2. Resolve identities
        // ---------------------

        let identities = try resolveIdentities(
            resolution: validationResolution,
            identityStrategy: .requireProvided
        )
        
        // 3. Resolve entities
        // -------------------

        let roots = try resolveRoots(rawDesign: rawDesign, identities: identities)

        let resolvedObjects = try resolveObjectVersions(
            resolution: validationResolution,
            identities: identities,
        )

        let resolvedComposites = try resolveComposites(
            resolution: validationResolution,
            identities: identities,
        )
        
        let resolvedHistory = try resolveHistory(
            resolution: validationResolution,
            identities: identities
        )
        
        // 4. Create entities
        // ------------------
        let snapshots = try createObjects(resolution: resolvedObjects)

        var snapshotMap: [ObjectVersionID:ObjectVersion] = [:]
        for snapshot in snapshots {
            snapshotMap[snapshot.versionID] = snapshot
        }

        try insertPlanes(
            resolvedPlanes: resolvedComposites.planes,
            snapshotMap: snapshotMap,
            into: design
        )

        try appendHistory(resolvedHistory, into: design)
        
        // FIXME: [IMPORTANT] We need guarantee that the raw design corresponds to the identity reservations
        
        try finaliseDesign(design: design, roots: roots)
        
        design.identityManager.use(reserved: identities.reserved)
        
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
        var snapshots: [RawObject] = []
        
        if let currentFrameID = rawDesign.currentPlaneID {
            guard let planeIndex = rawDesign.planes.firstIndex(where: { $0.id == currentFrameID }) else {
                throw .design(.unknownPlaneID(currentFrameID))
            }
            
            let currentPlane = rawDesign.planes[planeIndex]
            
            for snapshotID in currentPlane.members {
                guard let snapshot = rawDesign.first(snapshotWithID: snapshotID) else {
                    throw .item(.planes, planeIndex, .unknownID(snapshotID))
                }
                snapshots.append(snapshot)
            }
        }
        else {
            guard rawDesign.composites.isEmpty else {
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
    internal func load(_ rawObjects: [RawObject],
                       into plane: CompositeDraft,
                       identityStrategy: IdentityStrategy = .requireProvided)
    throws (DesignLoaderError) -> [ObjectID] {
        let identityResolution: DesignLoader.IdentityResolution
        
        let rawDesign = RawDesign(objects: rawObjects)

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
        
        let objectResolution = try resolveObjectVersions(
            resolution: validationResolution,
            identities: identityResolution
        )
        
        // Validate duplicates of object ID within all snapshots. Design is considered single-plane
        var seen: Set<ObjectID> = Set()
        for (i, snapshot) in objectResolution.objectSnapshots.enumerated() {
            guard !seen.contains(snapshot.objectID) else {
                throw .item(.objects, i, .duplicateObject(i))
            }
            seen.insert(snapshot.objectID)
        }

        let snapshots = try createObjects(resolution: objectResolution)
        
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
    
    internal func resolveComposites(resolution: ValidationResolution,
                                    identities: IdentityResolution)
    throws (DesignLoaderError) -> CompositeResolution
    {
        assert(resolution.composites.count == identities.compositeIdentities.count)
        
        var resolvedComposites: [ResolvedComposite] = []
        
        var index = 0
        for (identity, rawComposite) in zip(identities.compositeIdentities, resolution.composites) {
            let ids: [ObjectVersionID]
            
            do {
                ids = try resolveComposite(rawComposite, identities: identities)
            }
            catch {
                throw .item(.composites, index, error)
            }
            let resolved = ResolvedComposite(compositeID: identity.compositeID,
                                             versionID: identity.versionID,
                                             members: ids)
            resolvedComposites.append(resolved)
            index += 1
        }
        
        return CompositeResolution(planes: resolvedComposites)
    }

    /// - Returns: List of indices of object snapshots in the list of all snapshots.
    ///
    internal func resolveComposite(_ raw: RawComposite, identities: IdentityResolution)
    throws (DesignLoaderError.ItemError) -> [ObjectVersionID]
    {
        var ids: [ObjectVersionID] = []
        var seenObjects: Set<ObjectID> = []

        for (objectIndex, rawObjectVersionID) in raw.members.enumerated() {
            guard let objectVersionID: ObjectVersionID = identities[rawObjectVersionID] else {
                throw .unknownObjectVersionID(rawObjectVersionID)
            }

            // Check for duplicate objects (same object with different snapshots in one plane)
            // Get objectID using the snapshot index
            guard let objectID = identities.versionToObjectMap[objectVersionID] else {
                assertionFailure("Identity resolution failed")
            }

            if seenObjects.contains(objectID) {
                throw .duplicateObject(objectIndex)
            }
            seenObjects.insert(objectID)

            ids.append(objectVersionID)
        }
        return ids
    }
    
    func resolveHistory() -> History {
        fatalError("not implemented")
    }
    
    internal func insertPlanes(resolvedPlanes: [ResolvedComposite],
                               snapshotMap: [ObjectVersionID:ObjectVersion],
                               into design: Design)
    throws (DesignLoaderError)
    {
        var planes: [CompositeVersion] = []
        
        for (i, resolvedPlane) in resolvedPlanes.enumerated() {
            precondition(!design.contains(version: resolvedPlane.versionID))
            let planeSnapshots = resolvedPlane.members.compactMap { snapshotMap[$0] }
            
            let version = CompositeVersion(compositeID: resolvedPlane.compositeID,
                                           versionID: resolvedPlane.versionID,
                                           objects: planeSnapshots)
            
            do {
                try StructuralValidator.validate(objects: planeSnapshots, in: version)
            }
            catch {
                throw .item(.composites, i, .brokenStructuralIntegrity(error))
            }
            planes.append(version)
        }
        for plane in planes {
            design.unsafeInsert(plane)
        }
    }
    
    
    // MARK: - Finalise
    
    func resolveRoots(rawDesign: RawDesign, identities: IdentityResolution)
    throws (DesignLoaderError) -> [String:PersistentID]
    {
        var roots: [String:PersistentID] = [:]
        for (name, rawID) in rawDesign.roots {
            guard let id = identities[rawID] else {
                // TODO: Update error to support a string not just index
                throw .item(.roots, 0, .unknownID(rawID))
            }
            roots[name] = id
        }
    }

    internal func finaliseDesign(design: Design,
                                 roots: [String:CompositeID])
    throws (DesignLoaderError)
    {
        // TODO: Are root IDs validated here?
        design._roots = roots
    }
}
