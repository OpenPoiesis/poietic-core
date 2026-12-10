//
//  TransientPlane.swift
//  
//
//  Created by Stefan Urbanek on 23/03/2023.
//

/// Error thrown when validating and accepting a draft.
///
/// - SeeAlso: ``StructuralValidator/validate(_:in:)``
///
public enum StructuralIntegrityError: Error {
    /// The draft contains references to objects that are not present in the draft.
    ///
    /// Use ``StructuralValidator/brokenReferences(_:in:)-method`` to investigate.
    ///
    case brokenStructureReference
    case edgeEndpointNotANode // TODO: Rename to invalidStructureReferenceTargetType (or simpler)
}

/// Transient plane that represents a change transaction.
///
/// Designated way of creating transient planes is with ``Design/createVersion(deriving:id:)``.
/// The draft needs to be accepted to the design to be considered valid and to be used
/// by other parts of the library.
///
/// ```swift
/// let design: Design
///
/// let draft = design.createVersion()
///
/// let note = draft.create(ObjectType.Note)
/// note["text"] = "Important note"
///
/// do {
///     try design.accept(draft)
/// }
/// catch { // Handle error
///     design.discard(draft)
/// }
/// ```
///
/// Multiple changes are applied to a transient plane, which can be then
/// validated and turned into a composite version using ``Design/accept(_:appendHistory:)``.
/// If the changes can not be validated or for any other reason the changes
/// are not to be accepted, the draft can be discarded by ``Design/discard(_:)``.
///
/// Transient planes are not persisted, they exist only during runtime.
///
/// The changes that can be performed with the transient plane:
///
/// - Mutate existing objects in the draft using
///   ``TransientPlane/mutate(_:)``.
/// - Add objects with ``TransientPlane/create(_:objectID:versionID:topology:attributes:)``
///    or ``TransientPlane/insert(_:)``.
///
/// Once a transient plane is accepted or discarded, it can no longer be modified.
///
public final class TransientPlane: CompositeContent {
    /// Design with which this draft is associated.
    ///
    public unowned let design: Design
    
    /// ID of the draft.
    ///
    /// The ID is unique within the design.
    ///
    public let id: CompositeVersionID
    
    
    /// State of the transient plane.
    ///
    public enum State {
        /// The draft is transient and can be modified.
        case transient
        /// The draft has been accepted and can not be modified any more.
        case accepted
        /// The draft has been discarded and can not be modified any more.
        case discarded
    }
    /// Current state of the transient plane.
    ///
    /// Draft can be modified if it is in ``State/transient``.
    ///
    var state: State = .transient
    
    // validate also version IDs
    @usableFromInline
    var _objects: RCTable<_TransientSnapshotBox>
    @usableFromInline
    var _versionIDs: Set<ObjectVersionID>
    
    @usableFromInline
    var _removedObjects: Set<ObjectID>
    var _reservations: Set<PersistentID>
    public var removedObjects: [ObjectID] { Array(_removedObjects) }
    
    // MARK: - Properties and Inspection
    public var objectIDs: [ObjectID] {
        _objects.map { $0.objectID }
    }

    /// List of object versions in the draft.
    ///
    /// - Note: The order of the object versions is arbitrary. Do not rely on it.
    ///
    public var objects: [ObjectVersion] {
        // TODO: [DEPRECATE] Review necessity of this, seems like used in tests only.
        _objects.map { $0.asVersion() }
    }
    
    /// Returns `true` if the draft contains an object with given object ID.
    ///
    public func contains(_ objectID: ObjectID) -> Bool {
        _objects[objectID] != nil
    }
    public func contains(versionID: ObjectVersionID) -> Bool {
        _versionIDs.contains(versionID)
    }
    /// Get an object with identity `id`.
    ///
    /// Returns an object in its mutation state as it was a the time of the call. If the requested
    /// object was not mutated at the time of the call, but was mutated later, then returned value
    /// still refers to the original object.
    ///
    /// - Returns: Transient object in a state at the time of the call.
    ///
    /// - Precondition: Draft must contain object with given ID.
    ///
    public func object(_ id: ObjectID) -> ObjectVersion? {
        // TODO: [DEPRECATE] Review necessity of this.
        guard let box = _objects[id] else {
            return nil
        }
        return box.asVersion()
    }
    
    /// Get an object version of object with identity `id`.
    ///
    public subscript(id: ObjectID) -> ObjectVersion? {
        get { object(id) }
    }
    
    /// Flag whether the draft has any changes.
    public var hasChanges: Bool {
        return !removedObjects.isEmpty || _objects.contains { $0.hasChanges }
    }
    
    // - MARK: - Initialisation
    /// Create a new transient plane bound to a design.
    ///
    /// - Parameters:
    ///     - design: The design the draft will be associated with.
    ///     - id: ID of the draft. Must be unique within the design.
    ///     - objects: List of object versions that are included in the draft.
    ///
    /// - Precondition: Object versions must have structural integrity and IDs must be unique.
    ///
    public init(design: Design,
                id: CompositeVersionID,
                objects: [ObjectVersion]? = nil) {
        // TODO: Either validate after init or rename argument objects: to unsafeObjects:
        self.design = design
        self.id = id
        self._objects = RCTable()
        self._removedObjects = Set()
        self._reservations = []
        self._versionIDs = Set()
        
        if let objects {
            for object in objects {
                let box = _TransientSnapshotBox(object, isOriginal: false)
                _objects.insert(box)
                _versionIDs.insert(object.versionID)
            }
        }
    }
    
    // MARK: - Finalisation
    /// Mark the draft as accepted and use the ID reservations in the design identity manager.
    ///
    /// You typically do not need to call this method, it is called by
    /// ``Design/accept(_:appendHistory:)``.
    ///
    /// - SeeAlso: ``discard()``
    ///
    internal func accept() {
        precondition(state == .transient)
        self.state = .accepted
    }
    
    /// Mark the draft as accepted and release ID reservations in the design identity manager.
    ///
    /// You typically do not need to call this method, it is called by
    /// ``Design/discard(_:)``.
    ///
    /// - SeeAlso: ``accept()``
    ///
    internal func discard() {
        precondition(state == .transient)
        self.state = .discarded
    }
   
    // MARK: - Object Creation
    /// Create a new object within the draft.
    ///
    /// The method creates a new object and assigns default values as defined
    /// in the type.
    ///
    /// If object ID or version ID are provided, they are used, otherwise
    /// they are generated.
    ///
    /// - Parameters:
    ///     - type: Object type.
    ///     - objectID: Proposed object ID. If not provided, one will be generated.
    ///     - versionID: Proposed version ID. If not provided, one will be generated.
    ///     - attributes: Attribute dictionary to be used for object
    ///       initialisation.
    ///     - topology: Structural component of the new object. If not provided,
    ///       then unstructured is used.
    ///
    /// - Note: Attributes are not checked according to the object type during
    ///   object creation. The object is not yet required to satisfy any
    ///   constraints.
    ///
    /// - SeeAlso: ``TransientPlane/insert(_:)``
    ///
    /// - Precondition: If `id` or `versionID` is provided, it must not exist
    ///   in the draft.
    ///
    @discardableResult
    public func create(_ type: ObjectType,
                       objectID: ObjectID? = nil,
                       versionID: ObjectVersionID? = nil,
                       topology: Topology? = nil,
                       attributes: [String:Variant]=[:]) -> ObjectDraft {
        // IMPORTANT: Sync the logic (especially preconditions) as in RawDesignLoader.create(...)
        // TODO: Consider throwing an exception instead of having runtime errors
        precondition(state == .transient)
       
        let actualVersionID: ObjectVersionID
        if let versionID {
            let success = design.identityManager.reserve(versionID, type: .objectVersion)
            precondition(success, "Duplicate snapshot ID: \(versionID)")
            actualVersionID = versionID
        }
        else {
            actualVersionID = design.identityManager.reserveNew(type: .objectVersion)
        }
        _reservations.insert(actualVersionID)

        let actualID: ObjectID
        if let id = objectID {
            let success = design.identityManager.reserveIfNeeded(id, type: .object)
            precondition(success, "Entity type mismatch for ID \(id)")
            precondition(!self.contains(id), "Duplicate ID \(id)")
            actualID = id
        }
        else {
            actualID = design.identityManager.reserveNew(type: .object)
        }
        _reservations.insert(actualID)

        let actualTopology = topology ?? .unstructured
        var actualAttributes = attributes
        
        // FIXME: [WIP] Is this the right place to add default attributes?
        for attribute in type.attributes {
            if actualAttributes[attribute.name] == nil {
                actualAttributes[attribute.name] = attribute.defaultValue
            }
        }
        
        let draft = ObjectDraft(type: type,
                                       versionID: actualVersionID,
                                       objectID: actualID,
                                       topology: actualTopology,
                                       attributes: actualAttributes)
        let box = _TransientSnapshotBox(draft, isOriginal: false)
        _objects.insert(box)
        _versionIDs.insert(draft.versionID)
        self._removedObjects.remove(actualID)
        
        return draft
    }
    
    /// Insert an object version into a draft while maintaining referential
    /// integrity.
    ///
    /// - Parameters:
    ///     - object: Object version to be inserted.
    ///
    /// Requirements for the object version:
    ///
    /// - ID and version ID must not be present in the draft
    /// - mutable must be owned, immutable must not be owned
    /// - structural dependencies must be satisfied
    ///
    /// If the requirements are not met, then it is considered a programming
    /// error.
    ///
    /// - Precondition: References such as edge endpoints must be valid within the draft.
    /// - SeeAlso: ``StructuralValidator/validate(_:in:)``,
    ///
    public func insert(_ version: ObjectVersion) {
        // TODO: Make insert() function throwing (StructuralIntegrityError)
        do {
            try StructuralValidator.validate(version, in: self)
        }
        catch {
            preconditionFailure("Structural integrity error")
        }
        
        unsafeInsert(version)
    }

    /// Unsafely insert an object version into the draft, not checking for structural
    /// references.
    ///
    /// This method is intended to be used by batch-loading of objects
    /// into the draft where the caller adds objects in an order when
    /// referential integrity might not be assured unless the whole
    /// batch is loaded. Draft with broken referential integrity can not
    /// be accepted by the object design (``Design/accept(_:appendHistory:)``.
    ///
    /// It is rather rare to use this method. Typically one would
    /// use the ``insert(_:)`` method.
    ///
    /// - Parameters:
    ///     - object: Object version to be inserted.
    ///
    /// - Precondition: Draft must be transient, must not contain object version with
    ///   the same ID or with the same version ID.
    ///
    /// - SeeAlso: ``TransientPlane/insert(_:)``
    ///
    internal func unsafeInsert(_ version: ObjectVersion) {
        precondition(state == .transient)
        precondition(!_objects.contains(version.objectID),
                     "Inserting duplicate object ID \(version.objectID) to plane \(id)")
        precondition(!_versionIDs.contains(version.versionID),
                     "Inserting duplicate snapshot ID \(version.versionID) to plane \(id)")
        precondition(_objects.allSatisfy { $0.versionID != version.versionID },
                     "Inserting duplicate snapshot ID \(version.objectID) to plane \(id)")
        
        let box = _TransientSnapshotBox(version, isOriginal: false)
        _objects.insert(box)
        _versionIDs.insert(version.versionID)
    }
    
    /// Insert object versions into the transient plane together with reservations.
    ///
    /// This method is used by the loader. It consumes the reservations from the loader and takes
    /// responsibility for using them or releasing them.
    ///
    internal func unsafeInsert(_ versions: [ObjectVersion], reservations: some Collection<PersistentID>) {
        for object in versions {
            unsafeInsert(object)
        }
        _reservations.formUnion(reservations)
    }
    
    /// Remove an object from the draft and all its dependants.
    ///
    /// The method removes the object with given object ID. Then traverses
    /// and removes all the objects that depend on the removed object.
    ///
    /// - Returns: A list of objects removed from the draft except the object
    ///   asked to be removed.
    /// - Complexity: Worst case O(n^2), typically O(n).
    /// - Precondition: The draft state must be ``State/transient``.
    ///
    @discardableResult
    public func removeCascading(_ objectID: ObjectID) -> Set<ObjectID> {
        precondition(state == .transient)
        guard contains(objectID) else { return Set() }
        
        var removed: Set<ObjectID> = Set()
        var scheduled: Set<ObjectID> = [objectID]
        
        while !scheduled.isEmpty {
            let garbageID = scheduled.removeFirst()
            let garbage = _objects[garbageID]!

            _objects.remove(garbage.objectID)
            _versionIDs.remove(garbage.versionID)
            _removedObjects.insert(garbage.objectID)
            
            if garbage.isOriginal {
                // FIXME: [WIP] [IMPORTANT] Implement this
                fatalError("Should add removed ")
                // _removedObjects[garbageID] = garbage
            }
            
            removed.insert(garbageID)
            
            // Check for dependants (edges)
            //
            for dependant in objects where !removed.contains(dependant.objectID) {
                switch dependant.topology {
                case let .edge(origin, target):
                    if origin == garbageID || target == garbageID {
                        scheduled.insert(dependant.objectID)
                    }
                case .unstructured:
                    break
                case .node:
                    break
                }
            }
        }
        return removed
    }

    // MARK: - Object Mutation
    /// Make an object mutable within the draft.
    ///
    /// If the object is already a draft and is owned by the draft, then it is
    /// returned as is. If it is not owned by the draft, then a draft is
    /// derived first and the derived draft is returned.
    ///
    /// - Parameters:
    ///     - id: Object ID of the object to be derived.
    ///
    /// The new draft will be assigned a new version ID from the shared
    /// identity generator of the associated design.
    ///
    /// - Returns: Newly derived object draft.
    /// - Precondition: The draft must contain an object with given ID.
    /// - Precondition: The draft state must be ``State/transient``.
    ///
    public func mutate(_ id: ObjectID) -> ObjectDraft {
        precondition(state == .transient)
        
        guard let current = _objects[id] else {
            preconditionFailure("No object with ID \(id) in plane ID \(self.id)")
        }
        switch current.content {
        case .draft(let draft):
            return draft
        case .version(let original):
            let derivedVersionID: ObjectVersionID = design.identityManager.reserveNew(type: .objectVersion)
            let derived = ObjectDraft(original: original, versionID: derivedVersionID)
            let box = _TransientSnapshotBox(derived, isOriginal: current.isOriginal)
            _objects.replace(box)
            _reservations.insert(derivedVersionID)
            _versionIDs.remove(original.versionID)
            _versionIDs.insert(derivedVersionID)
            return derived
        }
    }
    
    /// Checks whether the object is marked as mutable.
    ///
    /// - SeeAlso: ``mutate(_:)``
    ///
    public func isDraft(_ id: ObjectID) -> Bool {
        guard let cell = _objects[id] else {
            preconditionFailure("Plane \(self.id) has no object \(id)")
        }
        return cell.isDraft
    }
    
    // - MARK: - Graph Protocol
    public var edgeIDs: [ObjectID] {
        _objects.compactMap {
            $0.topology.type == .edge ? $0.objectID : nil
        }
    }

    public var nodeIDs: [ObjectID] {
        _objects.compactMap {
            $0.topology.type == .node ? $0.objectID : nil
        }
    }
}
