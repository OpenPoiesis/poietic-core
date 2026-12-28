//
//  CompositeDraft.swift
//
//
//  Created by Stefan Urbanek on 23/03/2023.
//

/// Error thrown when validating and committing a draft.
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

/// Draft of a composite version.
///
/// A draft is created by a transaction with
/// ``Transaction/createComposite(requiredCompositeID:requiredVersionID:)``,
/// ``Transaction/create(versionOf:requiredID:)`` or ``Transaction/create(deriving:requiredID:)``.
/// Multiple changes are applied to the
/// draft, which is then validated and committed as a composite version using
/// ``Design/commit(_:appendHistory:)``. If the changes are not to be committed, the
/// transaction is aborted with ``Design/abortTransaction(_:)``.
///
/// ```swift
/// let design: Design
///
/// let transaction = design.beginTransaction()
/// let draft = transaction.createComposite()
///
/// let note = draft.create(ObjectType.Note)
/// note["text"] = "Important note"
///
/// do {
///     try design.commit(transaction)
/// }
/// catch { // Handle error
///     design.abortTransaction(transaction)
/// }
/// ```
///
/// Drafts are not persisted, they exist only during runtime.
///
/// The changes that can be performed with the draft:
///
/// - Mutate existing objects in the draft using ``CompositeDraft/mutate(_:)``.
/// - Add objects with ``CompositeDraft/create(_:objectID:versionID:topology:attributes:)``
///    or ``CompositeDraft/insert(_:)``.
///
/// Once the transaction is committed or aborted, the draft can no longer be modified.
///
public final class CompositeDraft: CompositeContent {
    /// Design with which this draft is associated.
    ///
    public unowned let transaction: Transaction
    
    // TODO: Add tests for changes
    public let original: CompositeVersion?
    /// ID of the draft.
    ///
    /// The ID is unique within the design.
    ///
    public let id: CompositeVersionID
    public let compositeID: CompositeID
    
    // validate also version IDs
    @usableFromInline
    var _objects: RCTable<_ObjectDraftBox>
    @usableFromInline
    var _versionIDs: Set<ObjectVersionID>
    
    @available(*, deprecated, renamed: "changes.removed", message: "Use full changes")
    public var removedObjects: [ObjectID] {
        return changes.removed
    }
    
    public struct Changes {
        public let removed: [ObjectID]
        public let added: [ObjectID]
        public let changed: [ObjectID]
        
        var isEmpty: Bool { removed.isEmpty && added.isEmpty && changed.isEmpty}
    }

    // TODO: Needs tests
    public var changes: Changes {
        let removed: [ObjectID]
        var added: [ObjectID] = []
        var changed: [ObjectID] = []

        if let original {
            removed = original.objectIDs.filter { !_objects.contains($0) }

            for object in _objects {
                if let other = original[object.objectID] {
                    if !object.isContentEqual(to: other) {
                        changed.append(object.objectID)
                    }
                }
                else {
                    added.append(object.objectID)
                }
            }
        }
        else {
            removed = []
            added = self.objectIDs
            changed = []
        }

        return Changes(removed: removed, added: added, changed: changed)
    }

    /// Flag whether the draft has any changes.
    ///
    /// Empty draft without an original is new on its own, therefore is considered as having
    /// changes.
    ///
    public var hasChanges: Bool {
        return self.original == nil || !changes.isEmpty
    }

    // MARK: - Properties and Inspection
    public var objectIDs: [ObjectID] {
        _objects.map { $0.objectID }
    }

    /// List of object versions in the draft.
    ///
    /// - Note: The order of the object versions the same as in the original composite (if derived),
    ///   followed by the order of creation of new objects. Mutated versions stay at the same
    ///   position.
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
    
    // - MARK: - Initialisation
    /// Create a new composite draft bound to a transaction.
    ///
    /// - Parameters:
    ///     - transaction: Transaction that owns the draft.
    ///     - compositeID: ID of the composite the draft belongs to.
    ///     - versionID: ID of the composite version being drafted.
    ///     - objects: List of object versions that are included in the draft.
    ///
    /// - Precondition: Object versions must have structural integrity and IDs must be unique.
    ///
    public init(transaction: Transaction,
                compositeID: CompositeID,
                versionID: CompositeVersionID,
                objects: [ObjectVersion] = []) {
        // TODO: We need to validate whether the design contains objects listed here
        // TODO: Consider renaming `objects:` to `unsafeObjects:`
        self.transaction = transaction
        self.original = nil

        self.compositeID = compositeID
        self.id = versionID
        self._objects = RCTable()
        self._versionIDs = Set()
        
        for object in objects {
            let box = _ObjectDraftBox.version(object)
            _objects.insert(box)
            _versionIDs.insert(object.versionID)
        }
    }
   
    /// Create a new composite draft bound to a transaction, deriving from another composite
    /// version.
    ///
    /// - Parameters:
    ///     - transaction: Transaction that owns the draft.
    ///     - original: Composite version from which new one will be derived by referencing all
    ///       original's object versions.
    ///     - versionID: ID of the composite version being drafted.
    ///
    /// - Precondition: Object versions must have structural integrity and IDs must be unique.
    ///
    public init(transaction: Transaction,
                deriving original: CompositeVersion,
                versionID: CompositeVersionID)
    {
        self.transaction = transaction
        self.original = original

        self.compositeID = original.compositeID
        self.id = versionID
        self._objects = RCTable()
        self._versionIDs = Set()
        
        for object in original.objects {
            let box = _ObjectDraftBox.version(object)
            _objects.insert(box)
            _versionIDs.insert(object.versionID)
        }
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
    /// - SeeAlso: ``CompositeDraft/insert(_:)``
    ///
    /// - Precondition: If `objectID` or `versionID` is provided, it must not exist
    ///   in the draft.
    ///
    @discardableResult
    public func create(_ type: ObjectType,
                       objectID: ObjectID? = nil,
                       versionID: ObjectVersionID? = nil,
                       topology: Topology? = nil,
                       attributes: [String:Variant]=[:]) -> ObjectDraft {
        // IMPORTANT: Sync the logic (especially preconditions) as in RawDesignLoader.create(...)
       
        if let versionID {
            let success = transaction.reserve(versionID, kind: .objectVersion)
            precondition(success, "Duplicate snapshot ID: \(versionID)")
        }
        if let objectID {
            let success = transaction.reserveIfNeeded(objectID, kind: .object)
            precondition(success, "Entity type mismatch for ID \(objectID)")
            precondition(!self.contains(objectID), "Duplicate ID \(objectID)")
        }

        // Phase 2: generate what was not requested.
        let actualVersionID = versionID ?? transaction.reserveNew(kind: .objectVersion)
        let actualID = objectID ?? transaction.reserveNew(kind: .object)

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
        let box = _ObjectDraftBox.draft(draft)
        _objects.insert(box)
        _versionIDs.insert(draft.versionID)
        
        return draft
    }
    
    /// Insert an object version into a draft while maintaining referential
    /// integrity.
    ///
    /// - Parameters:
    ///     - version: Object version to be inserted.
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
    /// batch is loaded. A draft with broken referential integrity cannot
    /// be committed to the design (``Design/commit(_:appendHistory:)``).
    ///
    /// It is rather rare to use this method. Typically one would
    /// use the ``insert(_:)`` method.
    ///
    /// - Parameters:
    ///     - version: Object version to be inserted.
    ///
    /// - Precondition: The transaction must be open. The draft must not contain an object
    ///   version with the same ID or with the same version ID.
    ///
    /// - SeeAlso: ``CompositeDraft/insert(_:)``
    ///
    internal func unsafeInsert(_ version: ObjectVersion) {
        precondition(!_objects.contains(version.objectID),
                     "Inserting duplicate object ID \(version.objectID) to composite draft \(id)")
        precondition(!_versionIDs.contains(version.versionID),
                     "Inserting duplicate object version ID \(version.versionID) to composite draft \(id)")
        precondition(_objects.allSatisfy { $0.versionID != version.versionID },
                     "Inserting duplicate object version ID \(version.objectID) to composite draft \(id)")
        
        let box = _ObjectDraftBox.version(version)
        _objects.insert(box)
        _versionIDs.insert(version.versionID)
    }
    
    /// Insert object versions into the composite draft together with reservations.
    ///
    /// This method is used by the loader. It consumes the reservations from the loader and takes
    /// responsibility for using them or releasing them.
    ///
    internal func unsafeInsert(_ versions: [ObjectVersion], reservations: some Collection<PersistentID>) {
        for object in versions {
            unsafeInsert(object)
        }
        transaction.unsafeInsertReservations(reservations)
    }
    
    /// Remove an object from the draft and all its dependants.
    ///
    /// The method removes the object with given object ID. Then traverses
    /// and removes all the objects that depend on the removed object.
    ///
    /// - Returns: Returns all objects removed from the draft, including the requested object.
    ///   Returns an empty set if the object is not present in the draft.
    /// - Complexity: Worst case O(n^2), typically O(n).
    ///
    @discardableResult
    public func removeCascading(_ objectID: ObjectID) -> Set<ObjectID> {
        guard contains(objectID) else { return Set() }
        
        var removed: Set<ObjectID> = Set()
        var scheduled: Set<ObjectID> = [objectID]
        
        while !scheduled.isEmpty {
            let garbageID = scheduled.removeFirst()
            let garbage = _objects[garbageID]!

            _objects.remove(garbage.objectID)
            _versionIDs.remove(garbage.versionID)
            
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
    /// - Precondition: The transaction must be open.
    ///
    public func mutate(_ id: ObjectID) -> ObjectDraft {
        guard let current = _objects[id] else {
            preconditionFailure("No object with ID \(id) in composite draft \(self.id)")
        }
        switch current {
        case .draft(let draft):
            return draft
        case .version(let original):
            let derivedVersionID: ObjectVersionID = transaction.reserveNew(kind: .objectVersion)
            let derived = ObjectDraft(original: original, versionID: derivedVersionID)
            let box = _ObjectDraftBox.draft(derived)
            _objects.replace(box)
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
            preconditionFailure("Draft \(self.id) has no object \(id)")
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
