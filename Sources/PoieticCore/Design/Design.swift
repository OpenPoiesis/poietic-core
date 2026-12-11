//
//  Design.swift
//
//
//  Created by Stefan Urbanek on 02/06/2023.
//

//  DEVELOPMENT NOTE:
//
//  If adding functionality to Design, make sure that the functionality is
//  implementable, and preferably implemented in the poietic-design command-line
//  tool. We want to maintain parity between what programmers can do and what
//  (expert) users can do without access to the development environment.
//

/// Design is a container representing a model, idea or a document with their
/// history of changes.
///
/// Design is a representation of an idea from a problem domain described by a ``Metamodel``.
/// Design comprises of objects with attributes and with a topology – references between objects.
/// The _Metamodel_ defines types of objects, constraints and other properties
/// of the design, which are used to validate design's integrity.
///
/// Different versions of design objects are organised in _composite versions_. Each composite version
/// represents a change, which can be thought as a change in time or as an alternative version.
///
/// Each design object, as a logical entity, has a unique identity within the whole design:
/// ``ObjectProtocol/objectID``. The _objectID_ refers to an object including
/// all its versions – object versions. Within the design, the object ID is unique.
///
/// The design distinguishes between two states of a composite version:
/// ``CompositeVersion`` – immutable version of a composite, that is guaranteed
/// to be valid and follow all required constraints. The ``TransientPlane``
/// represents a transaction. The integrity is enforced once the
/// version is accepted using ``Design/accept(_:appendHistory:)``.
///
/// Composite versions are immutable and persisted. They are guaranteed to follow requirements
/// of the metamodel.
///
/// ``TransientPlane``s can be changed, they do not have to follow requirements
/// of the metamodel. They are _not_ persisted.
///
/// The concept of composites and versions allows us to have functionality like undo/redo,
/// version branching, different timelines, sub-system specific annotations
/// without disturbing the original versions, etc.
///
///
/// ## Editing (Mutating)
///
/// Objects of the design are always changed in a relationship with all
/// other objects within the same composite version. When a single change requires mutating
/// multiple objects, all the object changes are grouped into a single change
/// that results in a new composite version.
///
/// To make a change and produce a new version:
///
/// 1. Derive a new version from an existing one or create a new version using
///   ``createVersion(deriving:id:)``.
/// 2. Add objects to the derived version using ``TransientPlane/create(_:objectID:versionID:topology:attributes:)``
///    or ``TransientPlane/insert(_:)``.
/// 3. To mutate existing objects in the version, first derive a new draft
///    of the object using ``TransientPlane/mutate(_:)`` and
///    make changes using the returned new draft.
/// 4. Conclude all the changes by accepting the version ``accept(_:appendHistory:)``.
///
/// Version can be accepted only if the constraints are satisfied. When the version
/// violates any of the constraints the `accept()` method throws a
/// ``ConstraintViolation`` with more details about which objects violated
/// which constraints.
///
/// If a transient version for some reason is not going to be used further, for
/// example if it contains domain errors, it can be discarded using
/// ``discard(_:)``. Discarded version and its derived objects will be removed from
/// the design.
///
/// ## Named Composites
///
/// Named composites are used to store design-wide, non-versioned content. For example, application
/// state such as current view position. Named composites can not be included in the undo/redo history.
///
///
/// ## Garbage Collection
///
/// The design keeps only those object versions which are contained in composite versions or
/// transient planes. If a composite version is removed, all objects that are referred to only by
/// that version and no other are removed from the design as well.
///
public class Design {
    /// Meta-model that the design conforms to.
    ///
    /// The metamodel is used for validation of the model contained within the
    /// design and for creation of objects.
    ///
    public let metamodel: Metamodel
    
    /// Manager of entity identities that generates and reserves IDs.
    ///
    /// - Important: This is to be used by low-level functionality, such as loading. Typically
    ///   there is no need to directly use the identity manager.
    ///
    public let identityManager: IdentityManager
    
    var _objects: RCTable<LogicalObject>
    var _objectVersions: RCTable<ObjectVersion>

    /// Versions that have been accepted and are in fact validated with the metamodel.
    // FIXME: [COMPOSITES] Empty for now, placeholder
    var _composites: RCTable<Composite>
    var _compositeVersions: RCTable<CompositeVersion>

    var _namedComposites: [String: CompositeVersion]

    /// ID of the main composite – a composite that contains the main model.
    public var mainCompositeID: CompositeID?

    public var namedComposites: [String: CompositeVersion] { _namedComposites }
    
    /// Pending transaction.
    ///
    /// Design can have only one pending transaction at a time.
    ///
    var _transaction: Transaction? = nil
    
    /// Chronological list of design versions.
    ///
    /// - SeeAlso: ``accept(_:appendHistory:)``,``redoList``, ``undo(to:)``, ``redo(to:)``
    ///
    public var versionHistory: [CompositeVersionID] {
        guard let currentVersionID else {
            return []
        }
        return undoList + [currentVersionID] + redoList
    }
    
    /// ID of the current version from the history perspective.
    ///
    /// - Note: `currentVersionID` is guaranteed not to be `nil` when there is
    ///   a history.
    ///
    public internal(set) var currentVersionID: CompositeVersionID?

    /// Get the current version of design composite.
    ///
    /// - Note: It is a programming error to get current version when there is no
    ///         history.
    ///
    public var currentVersion: CompositeVersion? {
        guard let currentVersionID,
              let composite = _compositeVersions[currentVersionID] else { return nil }
        return composite
    }

    /// List of IDs of versions in chronological order of acceptance, that can be removed from
    /// history.
    ///
    /// - SeeAlso: ``redoList``, ``undo(to:)``, ``redo(to:)``
    ///
    public internal(set) var undoList: [CompositeVersionID] = []

    /// List of IDs of undone versions can be re-done.
    ///
    /// When a new version is appended to the version history, the list
    /// of re-doable versions is emptied.
    ///
    /// - SeeAlso: ``undoList``, ``undo(to:)``, ``redo(to:)``
    ///
    public internal(set) var redoList: [CompositeVersionID] = []

    // MARK: - Creation
    /// Create a new design that conforms to the given metamodel.
    ///
    /// The new design will be empty, it will not have any design versions. Typical next step is to
    /// create and populated first version:
    ///
    /// ```swift
    /// let design = Design(metamodel: Metamodel.Basic)
    /// let trans = design.createVersion()
    /// let object = trans.create(ObjectType.DesignInfo)
    /// object["title"] = "My Design"
    ///
    /// try design.accept(trans)
    /// ```
    /// - SeeAlso: ``createVersion(deriving:id:)``
    ///
    public init(metamodel: Metamodel = Metamodel()) {
        self._objects = RCTable()
        self._objectVersions = RCTable()
        self._composites = RCTable()
        self._compositeVersions = RCTable()
        
        self._namedComposites = [:]
        self.undoList = []
        self.redoList = []
        self.metamodel = metamodel
        self.identityManager = IdentityManager()
    }
    
    // FIXME: Remove this function when multi-composite design is implemented.
    /// A workaround function to allocate main composite ID before we get
    /// multi-composite Designs.
    ///
    /// Should be called on first attempt to create composite version, regardless of success.
    ///
    /// - Important: Main composite must not be allocated at Design.init()
    ///
    func _initialiseMainComposite() -> CompositeID {
        precondition(mainCompositeID == nil)
        let id = identityManager.reserveNew(type: .composite)
        identityManager.use(reserved: id)
        self.mainCompositeID = id
        return id
    }
    
    // MARK: - Object Versions
    /// True if the design does not contain any composite versions nor object versions.
    ///
    /// - Note: Design might contain orphaned object versions but no composite versions. Despite such design is
    ///         unusual, it is not considered empty, as the object versions are still persisted.
    /// - Note: Composite drafts are not counted as they are not persisted.
    ///
    public var isEmpty: Bool {
        return _objectVersions.isEmpty && _compositeVersions.isEmpty
    }
   
    /// Get a collection of all object versions in all composite versions.
    ///
    public var objectVersions: some Collection<ObjectVersion> {
        return _objectVersions
    }

    /// Get an object version by version ID.
    ///
    func objectVersion(_ id: ObjectVersionID) -> ObjectVersion? {
        return _objectVersions[id]
    }

    public func contains(objectVersion id: ObjectVersionID) -> Bool {
        return _objectVersions.contains(id)
    }
    
    func referenceCount(_ objectVersionID: ObjectVersionID) -> Int? {
        return _objectVersions.referenceCount(objectVersionID)
    }
    
    // MARK: - Composite Versions
    
    // FIXME: [COMPOSITES] Return only main composite versions or rename to allCompositeVersions
    /// List of all composite versions in the design.
    ///
    public var versions: some Collection<CompositeVersion> {
        return _compositeVersions.items
    }
    
    /// Get a composite version with given ID.
    ///
    /// - Returns: A composite version, if it is contained in the design, otherwise `nil`.
    ///
    public func version(_ id: CompositeVersionID) -> CompositeVersion? {
        guard let composite = _compositeVersions[id] else { return nil }
        return composite
    }

    /// Test whether the design contains a composite version with given ID.
    ///
    public func contains(version id: CompositeVersionID) -> Bool {
        return _compositeVersions[id] != nil
    }
    
    /// Get a composite version from the list of named composites.
    ///
    /// See the discussion in the ``Design`` about named composites.
    ///
    /// - SeeAlso: ``accept(_:replacingName:)``
    ///
    public func namedCompositeVersion(name: String) -> CompositeVersion? {
        guard let composite = _namedComposites[name] else { return nil }
        return composite
    }

    /// Create a new composite version or derive a version from an existing composite.
    ///
    /// - Parameters:
    ///     - original: A composite version to derive new version. If not provided,
    ///       a new version will be created.
    ///     - id: Proposed ID of the new version. Must be unique and must not
    ///       already exist in the design. If not provided, a new unique ID
    ///       is generated.
    ///
    /// The newly derived version will not own any of the objects from the
    /// original version.
    /// See ``TransientPlane/init(design:id:objects:)`` for more information
    /// about how the objects from the original version are going to be treated.
    ///
    /// - Precondition: The `original` version must exist in the design.
    /// - Precondition: The design must not contain a version with `id`.
    ///
    /// - SeeAlso: ``accept(_:appendHistory:)``, ``discard(_:)``
    ///
    @available(*, deprecated, message: "Use createTransaction()")
    @discardableResult
    public func createVersion(deriving original: (any CompositeContent)? = nil,
                              id: CompositeVersionID? = nil) -> TransientPlane {
        
        precondition(_transaction == nil)
        let trans = createTransaction()
        let derived = trans.create(deriving: original?.id, requiredID: id)
        return derived
    }

    public func createTransaction() -> Transaction {
        precondition(_transaction == nil)
        let trans = Transaction(design: self)
        self._transaction = trans
        return trans
    }
    
    /// Discards the transient plane that is associated with the design.
    ///
    @available(*, deprecated, message: "Use discardTransaction()")
    public func discard(_ draft: TransientPlane) {
        precondition(_transaction === draft.transaction)
        discardTransaction()
    }
    
    public func discardTransaction() {
        guard let trans = _transaction else {
            preconditionFailure("No transaction to discard")
        }
        identityManager.freeReservations(Array(trans._reservations))
        trans.discard()
        self._transaction = nil
    }
    
    /// Return `true` if the transient plane is owned by the design and is in transient state.
    /// 
    @available(*, deprecated, message: "Use transactionPending")
    public func isPending(_ draft: TransientPlane) -> Bool {
        return transactionPending
    }
    public var transactionPending: Bool { self._transaction != nil }
    
    /// Remove a composite version from the design.
    ///
    /// The version will also be removed from named versions, undoable version list and redo-able
    /// version list. If the version was the current version, then the current version will be the
    /// last in the undo list, if the list is not empty. Otherwise, the current version will be nil.
    ///
    /// - Parameters:
    ///     - id: ID of a composite version owned by the design.
    ///
    /// - Precondition: The version with given ID must exist in the design.
    ///
    public func removeCompositeVersion(_ id: CompositeVersionID) {
        guard let composite = _compositeVersions[id] else {
            preconditionFailure("Unknown composite version ID \(id)")
        }
        // Currently no one can retain a version.
        assert(_compositeVersions.referenceCount(id) == 1)

        undoList.removeAll { $0 == id }
        redoList.removeAll { $0 == id }

        if currentVersionID == id {
            if undoList.isEmpty {
                currentVersionID = nil
            }
            else {
                currentVersionID = undoList.removeLast()
            }
        }

        let removeKeys = _namedComposites.compactMap {
            if $0.value.id == id { $0.key }
            else { nil }
        }
        for key in removeKeys {
            _namedComposites[key] = nil
        }

        for object in composite.objects {
            _release(objectVersion: object.versionID)
        }

        _compositeVersions.remove(id)
        identityManager.free(id)
    }
    
    /// Release an object version.
    ///
    /// This method is called when a composite version containing an object version is removed from the design. If
    /// there are no composite versions referring to an object version, then the object version is removed from the design.
    ///
    /// - SeeAlso: ``removeCompositeVersion(_:)``
    ///
    internal func _release(objectVersion id: ObjectVersionID) {
        guard let object = _objectVersions[id] else {
            preconditionFailure("Unknown snapshot ID \(id)")
        }
        if _objectVersions.release(id) {
            identityManager.free(id)
            if _objects.release(object.objectID) {
                identityManager.free(object.objectID)
            }
        }
    }
    
    /// Accepts a transient plane if valid, making it a composite version.
    ///
    /// Accepting a transient plane is analogous to a transaction commit in a database.
    ///
    /// Before the version is accepted it is validated using
    /// ``ConstraintChecker/validate(_:)``.
    /// If the version does not violate any constraints and has referential
    /// integrity, then it is frozen: all owned objects in the version are
    /// frozen.
    ///
    /// A new ``CompositeVersion`` is created with all objects from the transient
    /// plane. The new composite version is added to the list of versions.
    ///
    /// If `appendHistory` is `true` then the version is also added at the end
    /// of the undo list. If there are any redo-able versions, they are all
    /// removed.
    ///
    /// - Returns: The newly created composite version.
    /// - Throws: `CompositeValidationError` when the version contents violate
    ///   constraints of the design.
    ///
    /// - SeeAlso: ``ConstraintChecker/validate(_:)``,
    ///     ``StructuralValidator/validate(_:in:)``
    ///
    /// - Precondition: The draft must belong to the design.
    /// - Precondition: The draft must be in transient state.
    /// - Precondition: The version with given ID must not be already accepted and must
    ///   exist as a transient plane in the design.
    ///
    @discardableResult
    public func accept(_ draft: TransientPlane, appendHistory: Bool = true)
    throws (CompositeValidationError) -> CompositeVersion {
        precondition(_transaction === draft.transaction)
        
        let validated = try validateAndInsert(draft)

        if appendHistory {
            if let currentVersionID {
                undoList.append(currentVersionID)
            }
            for id in redoList {
                removeCompositeVersion(id)
            }
            redoList.removeAll()
        }
        currentVersionID = validated.id
        
        identityManager.use(reserved: Array(draft.transaction._reservations))
        draft.transaction.accept()
        self._transaction = nil

        return validated
    }

    /// Accept a transient plane as a named composite, replacing the previous named composite with the same name.
    ///
    /// Example:
    ///
    /// ```swift
    /// let original = design.namedCompositeVersion(name: "settings")
    /// let trans = design.createVersion(deriving: original)
    /// let settings: ObjectDraft
    ///
    /// if let obj = trans.first(type: .DiagramSettings) {
    ///    settings = trans.mutate(obj.id)
    /// }
    /// else {
    ///    settings = trans.create(.DiagramSettings)
    /// }
    ///
    /// settings["view_position"] = Variant(Point(100, 100))
    /// settings["view_zoom"] = Variant(2.0)
    ///
    /// try design.accept(trans, replacingName: "settings")
    /// ```
    ///
    /// - SeeAlso: ``namedCompositeVersion(name:)``
    ///
    @discardableResult
    public func accept(_ draft: TransientPlane, replacingName name: String)
    throws (CompositeValidationError) -> CompositeVersion {
        precondition(_transaction === draft.transaction)

        let old = _namedComposites[name]
        let stable = try validateAndInsert(draft)

        if let old {
            removeCompositeVersion(old.id)
        }
        _namedComposites[name] = stable

        identityManager.use(reserved: Array(draft.transaction._reservations))
        draft.transaction.accept()
        self._transaction = nil

        return stable
    }
    
    /// Unsafely create a named composite.
    ///
    /// Used by the design loader when finalising loading.
    ///
    internal func unsafeAssignName(name: String, versionID: CompositeVersionID) {
        _namedComposites[name] = version(versionID)
    }

    internal func validateAndInsert(_ composite: TransientPlane) throws (CompositeValidationError) -> CompositeVersion {
        precondition(composite.transaction.design === self)
        precondition(composite.state == .open)
        precondition(!_compositeVersions.contains(composite.id), "Duplicate plane ID \(composite.id)")
        
        let objects: [ObjectVersion] = composite.objects
        do {
            try StructuralValidator.validate(objects: objects, in: composite)
        }
        catch {
            throw .brokenStructuralIntegrity(error)
        }
        
        let stableVersion = CompositeVersion(compositeID: composite.compositeID,
                                             versionID: composite.id,
                                             objects: objects)

        let checker = ConstraintChecker(metamodel)
        try checker.validate(stableVersion)

        unsafeInsert(stableVersion)
        composite.accept()
        return stableVersion
    }

    /// Insert a composite version without topological or object version reference validation.
    ///
    /// This method is used internally by transactions and by the loader.
    ///
    /// The caller is responsible for:
    ///
    /// 1. Validating the version for structural integrity. See ``StructuralValidator/validate(_:in:)``.
    /// 2. Validating constraints with ``ConstraintChecker/validate(_:)``.
    /// 3. Making sure that the identities are properly marked as used with the
    ///    ``Design/identityManager``.
    ///
    /// - Parameters:
    ///   - composite: Composite version to be inserted.
    ///
    /// - Precondition: The version ID must be reserved.
    /// - Precondition: The design must not contain a version with given ID.
    ///
    public func unsafeInsert(_ composite: CompositeVersion) {
        precondition(!_compositeVersions.contains(composite.id), "Duplicate composite version ID \(composite.id)")

        for object in composite.objects {
            if _objects.contains(object.objectID) {
                _objects.retain(object.objectID)
            }
            else {
                _objects.insert(LogicalObject(id: object.objectID))
            }
            _objectVersions.insertOrRetain(object)
        }

        _compositeVersions.insert(composite)
    }
    
    /// Flag whether the design has any un-doable versions.
    ///
    /// - SeeAlso: ``undo(to:)``, ``redo(to:)``, ``canRedo``
    ///
    public var canUndo: Bool {
        return !undoList.isEmpty
    }

    /// Flag whether the design has any re-doable versions.
    ///
    /// - SeeAlso: ``undo(to:)``, ``redo(to:)``, ``canUndo``
    ///
    public var canRedo: Bool {
        return !redoList.isEmpty
    }

    /// Change the current version to `versionID` which is one of the previous
    /// versions in the undo history.
    ///
    /// It is up to the caller to verify whether the provided version ID is part
    /// of undoable history.
    ///
    /// - Returns: `true` if there was anything to undo, `false` if there was nothing to undo.
    /// - Precondition: `versionID` must exist in the undo history.
    /// - SeeAlso: ``redo(to:)``, ``canUndo``, ``canRedo``
    ///
    @discardableResult
    public func undo(to versionID: CompositeVersionID? = nil) -> Bool {
        guard !undoList.isEmpty else {
            return false
        }
        
        let actualVersionID = versionID ?? undoList.last!
        guard let index = undoList.firstIndex(of: actualVersionID) else {
            fatalError("Trying to undo to version \(actualVersionID), which does not exist in the history")
        }

        var suffix = undoList.suffix(from: index)

        let newCurrentVersionID = suffix.removeFirst()

        undoList = Array(undoList.prefix(upTo: index))
        redoList = suffix + [currentVersionID!] + redoList

        currentVersionID = newCurrentVersionID
        return true
    }
    
    /// Change the current version to `versionID` which is one of the previously
    /// undone versions.
    ///
    /// The redo history is emptied when a new version is derived from the current
    /// version.
    ///
    /// It is up to the caller to verify whether the provided version ID is part
    /// of redoable history, otherwise it is a programming error.
    ///
    /// - Returns: `true` if there was anything to redo, `false` if there was nothing to redo.
    /// - Precondition: `versionID` must exist in the redo history.
    /// - SeeAlso: ``undo(to:)``, ``canUndo``, ``canRedo``
    ///
    @discardableResult
    public func redo(to versionID: CompositeVersionID? = nil) -> Bool {
        guard !redoList.isEmpty else {
            return false
        }
        
        let actualVersionID = versionID ?? redoList.first!

        guard let index = redoList.firstIndex(of: actualVersionID) else {
            fatalError("Trying to redo to version \(actualVersionID), which does not exist in the history")
        }
        var prefix = redoList.prefix(through: index)

        let newCurrentVersionID = prefix.removeLast()
        undoList = undoList + [currentVersionID!] + prefix
        let after = redoList.index(after: index)
        redoList = Array(redoList.suffix(from: after))
        currentVersionID = newCurrentVersionID
        return true
    }
    
    /// Check constraints for the given version.
    ///
    /// - Returns: List of constraint violations.
    /// 
    public func checkConstraints(_ composite: some CompositeContent) -> [ConstraintViolation] {
        var violations: [ConstraintViolation] = []
        for constraint in metamodel.constraints {
            let violators = constraint.check(composite)
            if violators.isEmpty {
                continue
            }
            let violation = ConstraintViolation(constraint: constraint,
                                                objects:violators)
            violations.append(violation)
        }
        return violations
    }
}
