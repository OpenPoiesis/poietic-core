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

    public func contains(version versionID: ObjectVersionID, in compositeID: CompositeID) -> Bool {
        _compositeVersions.contains { $0.id == versionID && $0.compositeID == compositeID }
    }
    public func contains(objectVersion id: ObjectVersionID) -> Bool {
        return _objectVersions.contains(id)
    }
    public func contains(composite id: CompositeID) -> Bool {
        return _composites.contains(id)
    }
    /// Test whether the design contains a composite version with given ID.
    ///
    public func contains(compositeVersion id: CompositeVersionID) -> Bool {
        return _compositeVersions.contains(id)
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
    public func versions(of id: CompositeID) -> [CompositeVersion] {
        // TODO: Move to Composite.versions
        return versions.filter { $0.compositeID == id }
    }

    /// Test whether the design contains a composite version with given ID.
    ///
    @available(*, deprecated, renamed: "contains(compositeVersion:)", message: "Spell full parameter name compositeVersion")
    public func contains(version id: CompositeVersionID) -> Bool {
        return _compositeVersions.contains(id)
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
