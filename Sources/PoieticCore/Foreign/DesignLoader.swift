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
resolveComposites      resolveObjectVersions
     ↓                         ↓
insertComposites       createObjects
     └────────────┬────────────┘
                  ↓
            finaliseDesign

 */


/// An object that loads a raw design or raw object versions into a design or composite draft.
///
/// The design loader is the primary way of constructing a whole design or its components from
/// foreign representations that were converted into raw design entities
/// (``RawObject``, ``RawComposite``, ``RawDesign``, ...).
///
/// The typical application use-cases for the design loader are:
///
/// - Create a design from an external representation such as a file. See ``JSONDesignReader`` and
///   ``load(_:)``.
/// - Import from another design or paste from a pasteboard during Copy & Paste operation:
///   ``load(_:into:identityStrategy:)``.
///
/// The main responsibilities of the design loader are:
///
/// - Validation of the raw design.
/// - Reservation of object identities.
/// - Resolution of entity references.
/// - Creation of design entities (object versions, composite versions, ...).
///
/// - SeeAlso: ``JSONDesignReader``, ``JSONDesignWriter``
public class DesignLoader {
    /// Metamodel that is used for lookup and validation during loading process.
    ///
    /// Main uses of metamodel in the design loader:
    ///
    /// - Assigning object types to object versions based on object type name.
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
    /// let draft: CompositeDraft // Draft into which we "paste"
    /// let loader = DesignLoader(metamodel: StockFlowMetamodel)
    ///
    /// try loader.load(rawDesign, into: draft, identityStrategy: .preserveOrCreate)
    /// ```
    ///
    public enum IdentityStrategy {
        /// Loading operation requires that all provided identities are preserved.
        ///
        /// Typical use-case is restoration of a whole design.
        case requireProvided
        
        // Identities are preserved, if they are available. Otherwise new identities will be
        // created. Typical use case is pasting from a pasteboard or importing into an
        // existing composite version.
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
        
        /// When an object version ID is a string, use it as a name attribute, if not present.
        public static let useIDAsNameAttribute = Options(rawValue: 1 << 0)

        /// Do not synthesise an initial history point when loading a content-only
        /// raw design as an implicit main composite.
        public static let noImplicitMainHistory = Options(rawValue: 1 << 1)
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
    /// 3. Create object versions and composites.
    /// 4. Create a new design.
    ///
    /// A raw design with objects but no composite versions, roots or history is
    /// loaded as a single implicit main composite. The loader synthesises the
    /// main composite, its version, the main root and, unless
    /// ``Options/noImplicitMainHistory`` is set, an initial history
    /// point selecting that version.
    ///
    public func load(_ rawDesign: RawDesign) throws (DesignLoaderError) -> Design {
        // The loader uses something similar to a pipeline pattern.
        // Stages are separate steps that use only relevant processing context and produce value for the next step.
        let design: Design = Design(metamodel: metamodel)

        // 1. Validate
        // -----------
        try validateMetamodel(rawDesign: rawDesign)
        try validate(rawDesign: rawDesign)

        // Content-only raw designs become an implicit main composite.
        if rawDesign.composites.isEmpty && !rawDesign.objects.isEmpty {
            guard rawDesign.roots.isEmpty,
                  rawDesign.isHistoryEmpty
            else {
                throw .design(.contentOnlyWithRootsOrHistory)
            }
            return try loadContentOnly(rawDesign, into: design)
        }

        // 2. Resolve identities
        // ---------------------

        let identities = try resolveIdentities(
            rawDesign: rawDesign,
            identityStrategy: .requireProvided,
            identityManager: design.identityManager
        )
        
        // 3. Resolve entities
        // -------------------

        let roots = try resolveRoots(rawDesign: rawDesign, identities: identities)
        let resolvedObjects = try resolveObjectVersions(rawDesign: rawDesign, identities: identities)
        let resolvedComposites = try resolveComposites(rawDesign: rawDesign, identities: identities)
        let resolvedHistory = try resolveHistory(rawDesign: rawDesign, identities: identities)
        
        // 4. Create entities
        // ------------------
        let snapshots = try createObjects(resolution: resolvedObjects)

        var snapshotMap: [ObjectVersionID:ObjectVersion] = [:]
        for snapshot in snapshots {
            snapshotMap[snapshot.versionID] = snapshot
        }

        try insertComposites(resolvedComposites.composites, objectVersionMap: snapshotMap, into: design)

        design._history = resolvedHistory
        
        try finaliseDesign(design: design, roots: roots)
        
        design.identityManager.use(reserved: identities.reserved)
        
        return design
    }
    
    /// Loads the current composite version of a raw design into a composite draft.
    ///
    /// This is used for foreign design imports and for performing paste from a pasteboard
    /// (clipboard).
    ///
    /// The raw design must satisfy one of the following:
    ///
    /// - If the raw design has composites, the history head must select one version of the main
    ///   composite; the members of that version are loaded.
    /// - If the raw design has no composites, all raw objects are loaded.
    ///
    /// - Parameters:
    ///     - raw: Raw design whose current main composite version will be loaded.
    ///     - draft: Composite draft into which the selected object versions will be loaded.
    ///     - identityStrategy: Strategy used to generate or preserve provided raw IDs.
    ///
    /// - Returns: List of object IDs of the inserted object versions.
    ///
    @discardableResult
    public func load(_ raw: RawDesign,
                     into draft: CompositeDraft,
                     identityStrategy: IdentityStrategy = .preserveOrCreate)
    throws (DesignLoaderError) -> [ObjectID]
    {
        try validateMetamodel(rawDesign: raw)

        var snapshots: [RawObject] = []
       
        if let mainID = raw.roots["main"],
           let history = raw.history,
           let head = history.head
        {
            guard let pointIndex = history.points.firstIndex(where: { $0.id == head }) else {
                throw .design(.unknownHistoryHead(head))
            }
            let point = history.points[pointIndex]

            var selectedCompositeIndex: Int? = nil
            var duplicateVersionID: RawEntityID? = nil
            for versionID in point.state {
                let index = raw.composites.firstIndex {
                    $0.compositeID == mainID && $0.versionID == versionID
                }
                guard let index else { continue }
                
                if selectedCompositeIndex != nil {
                    duplicateVersionID = versionID
                    break
                }
                selectedCompositeIndex = index
            }

            guard let compositeIndex = selectedCompositeIndex else {
                throw .design(.missingCurrentMainVersion(mainID))
            }
            if let duplicateVersionID {
                throw .item(.history, pointIndex, .duplicateCompositeSelection(duplicateVersionID))
            }
            let composite = raw.composites[compositeIndex]
            
            for objectVersionID in composite.members {
                guard let index = raw.objects.firstIndex(where: { $0.versionID == objectVersionID}) else {
                    throw .item(.composites, compositeIndex, .unknownObjectVersionID(objectVersionID))
                }
                let object = raw.objects[index]
                snapshots.append(object)
            }
        }
        else if raw.composites.isEmpty {
            snapshots = raw.objects
        }
        else if raw.roots["main"] == nil {
            throw .design(.missingMainRoot)
        }
        else if raw.history == nil {
            throw .design(.missingHistory)
        }
        else {
            throw .design(.missingHistoryHead)
        }
        return try load(snapshots, into: draft, identityStrategy: identityStrategy)
    }
    
    /// Load raw object versions into a composite draft.
    ///
    /// This method is intended to be used when importing external composites or for pasting in the
    /// Copy & Paste mechanism.
    ///
    /// - Parameters:
    ///     - rawObjects: List of raw objects to be loaded into the composite draft.
    ///     - draft: Composite draft into which the object versions will be loaded.
    ///     - identityStrategy: Strategy used to generate or preserve provided raw IDs.
    ///       Recommended to use ``IdentityStrategy/preserveOrCreate`` strategy.
    ///
    /// - Returns: List of object IDs of inserted object versions. Caller might do adjustments
    ///   to the imported object versions, for example offset their location on consecutive paste
    ///   operation.
    ///
    /// Loading process:
    ///
    /// 1. Validate object versions for duplicate IDs.
    /// 2. Reserve identities according to provided ``IdentityStrategy``.
    /// 3. Resolve object version references.
    /// 4. Create object version instances.
    /// 5. Insert object versions into the composite draft.
    ///
    /// - Note: The references of ``rawObjects`` are resolved _only_ within the provided object
    ///  versions. Any references from ``rawObjects`` that are not contained in the input
    ///  parameter are considered invalid. As a consequence, there can not be references to existing
    ///  objects in the ``draft``.
    ///
    @discardableResult
    internal func load(_ rawObjects: [RawObject],
                       into draft: CompositeDraft,
                       identityStrategy: IdentityStrategy = .requireProvided)
    throws (DesignLoaderError) -> [ObjectID] {
        let rawDesign = RawDesign(objects: rawObjects)
        let identityManager = draft.transaction.design.identityManager
        
        try validate(rawDesign: rawDesign)
        
        // resolveIdentities cleans up its own reservations if it fails.
        let identities = try resolveIdentities(
            rawDesign: rawDesign,
            identityStrategy: identityStrategy,
            identityManager: identityManager,
            unavailableIDs: Set(draft.objectIDs)
        )

        // The reservations belong to the loader until they are handed to the
        // transaction. Release them if anything fails before the handoff.
        var handedOff = false
        defer {
            if !handedOff {
                identityManager.freeReservations(identities.reserved)
            }
        }

        let resolvedObjects = try resolveObjectVersions(rawDesign: rawDesign, identities: identities)
        
        // Validate duplicates of object ID within all object versions. The design is
        // considered single-composite
        var seen: Set<ObjectID> = Set()
        for (i, object) in resolvedObjects.objects.enumerated() {
            guard !seen.contains(object.objectID) else {
                throw .item(.objects, i, .duplicateObject(object.objectID, index: i))
            }
            seen.insert(object.objectID)
        }

        let objectVersions = try createObjects(resolution: resolvedObjects)

        // identities.reserved contains only identities of rawObjects.
        // See above: we created a new raw design
        draft.unsafeInsert(objectVersions, reservations: identities.reserved)
        handedOff = true
        
        do {
            // TODO: [WIP] Is this needed? The caller is validating the composite anyway before commit.
            try StructuralValidator.validate(objects: objectVersions, in: draft)
        }
        catch {
            throw .item(.composites, 0, .brokenStructuralIntegrity(error))
        }
        return objectVersions.map { $0.objectID }
    }
    
    // MARK: - Finalise
    
    func resolveRoots(rawDesign: RawDesign, identities: IdentityResolution)
    throws (DesignLoaderError) -> [String:CompositeID]
    {
        var roots: [String:CompositeID] = [:]
        for (name, rawID) in rawDesign.roots {
            guard let id = identities[rawID],
                  identities.compositeIDs.contains(id)
            else {
                throw .design(.unknownRoot(name, rawID))
            }
            roots[name] = id
        }
        return roots
    }

    internal func finaliseDesign(design: Design,
                                 roots: [String:CompositeID])
    throws (DesignLoaderError)
    {
        // Root values are validated against composite identities in resolveRoots.
        design._roots = roots
    }
}
