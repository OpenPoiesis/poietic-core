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
/// A ``CompositeVersion`` is an immutable version of a composite that is guaranteed
/// to be valid and to follow all required constraints. Changes are prepared in a
/// ``CompositeDraft`` owned by a ``Transaction``. Structural integrity is enforced when the
/// transaction is committed with ``Design/commit(_:appendHistory:)``.
///
/// Composite versions are immutable and persisted. They are guaranteed to follow requirements
/// of the metamodel.
///
/// Composite drafts can be changed. They do not have to follow requirements of the metamodel and
/// they are _not_ persisted on their own.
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
/// 1. Begin a transaction with ``Design/beginTransaction()``.
/// 2. Derive a composite version from an existing one with
///    ``Transaction/create(deriving:requiredID:)``, create a new version of an existing
///    composite with ``Transaction/create(versionOf:requiredID:)``, or create a new
///    composite version with ``Transaction/createComposite(requiredCompositeID:requiredVersionID:)``.
/// 3. Add objects to the composite draft using
///    ``CompositeDraft/create(_:objectID:versionID:topology:attributes:)`` or
///    ``CompositeDraft/insert(_:)``.
/// 4. To mutate existing objects in the version, derive a new draft of the object using
///    ``CompositeDraft/mutate(_:)`` and make changes using the returned new draft.
/// 5. Conclude all the changes with ``Design/commit(_:appendHistory:)``.
///
/// A transaction can be committed only if the constraints are satisfied. When the version
/// violates any constraints, the commit throws ``CommitError`` with details about which
/// objects violated which constraints.
///
/// If a transaction is not going to be used further, for example if it contains domain errors,
/// abort it using ``Design/abortTransaction(_:)``. The composite draft and its derived objects
/// will be removed from the design.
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
/// pending composite drafts. If a composite version is removed, all objects that are referred to only by
/// that version and no other are removed from the design as well.
///
public class Design {
    public static let MainCompositeName = "main"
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

    /// Composite versions that have been committed and validated with the metamodel.
    var _composites: RCTable<Composite>
    var _compositeVersions: RCTable<CompositeVersion>

    var _roots: [String: CompositeID]
    public var roots: [String: Composite] {
        var result: [String: Composite] = [:]
        for (name, id) in _roots {
            guard let composite = _composites[id] else { continue }
            result[name] = composite
        }
        return result
    }

    /// ID of the main composite – a composite that contains the main model.
    // TODO: Make this top-level, not a roots entry
    public var mainCompositeID: CompositeID? { _roots[Self.MainCompositeName] }

    /// Pending transaction.
    ///
    /// Design can have only one pending transaction at a time.
    ///
    var _transaction: Transaction? = nil
    
    var _history: History
    public var history: HistoryView { HistoryView(_history) }
        
    /// ID of the current version from the history perspective.
    ///
    public var currentVersionID: CompositeVersionID? {
        guard let head = _history.head,
              let main = mainCompositeID
        else { return nil }
        
        return head.state[main]
    }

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

    // MARK: - Creation
    /// Create a new design that conforms to the given metamodel.
    ///
    /// The new design will be empty, it will not have any design versions. Typical next step is to
    /// create and populated first version:
    ///
    /// ```swift
    /// let design = Design(metamodel: BasicDomain.BasicMetamodel)
    /// let transaction = design.beginTransaction()
    /// let draft = transaction.createComposite()
    /// let object = draft.create(BasicDomain.Types.DesignInfo)
    /// object["title"] = "My Design"
    ///
    /// try design.commit(transaction)
    /// ```
    /// - SeeAlso: ``Design/beginTransaction()``,
    ///   ``Transaction/createComposite(requiredCompositeID:requiredVersionID:)``
    ///
    public init(metamodel: Metamodel = Metamodel()) {
        self._objects = RCTable()
        self._objectVersions = RCTable()
        self._composites = RCTable()
        self._compositeVersions = RCTable()
        
        self._roots = [:]
        self._history = History()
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
        self._roots[Self.MainCompositeName] = id
        return id
    }
    
    // MARK: - Query: Objects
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
    public func objectVersion(_ id: ObjectVersionID) -> ObjectVersion? {
        return _objectVersions[id]
    }
    
    public func contains(objectVersion id: ObjectVersionID) -> Bool {
        return _objectVersions.contains(id)
    }

    func referenceCount(_ objectVersionID: ObjectVersionID) -> Int? {
        return _objectVersions.referenceCount(objectVersionID)
    }

    // MARK: - Query: Composites
    
    public var composites: some Collection<Composite>  { self._composites }
    public func composite(_ id: CompositeVersionID) -> Composite? {
        guard let composite = _composites[id] else { return nil }
        return composite
    }

    public func contains(composite id: CompositeID) -> Bool {
        return _composites.contains(id)
    }
    // MARK: - Query: Composite Versions

    /// List of all composite versions in the design.
    ///
    public var compositeVersions: some Collection<CompositeVersion> {
        return _compositeVersions.items
    }

    /// Test whether the design contains a composite version with given ID.
    ///
    public func contains(compositeVersion id: CompositeVersionID) -> Bool {
        return _compositeVersions.contains(id)
    }
    public func contains(compositeVersion versionID: CompositeVersionID, inComposite compositeID: CompositeID) -> Bool {
        let versions = self.compositeVersions(of: compositeID)
        return versions.contains { $0.id == versionID }
    }

    /// Get a composite version with given ID.
    ///
    /// - Returns: A composite version, if it is contained in the design, otherwise `nil`.
    ///
    public func compositeVersion(_ id: CompositeVersionID) -> CompositeVersion? {
        return _compositeVersions[id]
    }
    
    public func currentCompositeVersion(of compositeID: CompositeID) -> CompositeVersion? {
        guard let head = _history.head,
              let versionID = head.state[compositeID]
        else { return nil }
        return _compositeVersions[versionID]
    }
    
    public func compositeVersions(of compositeID: CompositeID) -> [CompositeVersion] {
        // TODO: Move to Composite.versions
        return compositeVersions.filter { $0.compositeID == compositeID }
    }

    /// Flag whether the design has any un-doable versions.
    ///
    /// - SeeAlso: ``undo(to:)``, ``redo(to:)``, ``canRedo``
    ///
    public var canUndo: Bool {
        return _history.canUndo
    }

    /// Flag whether the design has any re-doable versions.
    ///
    /// - SeeAlso: ``undo(to:)``, ``redo(to:)``, ``canUndo``
    ///
    public var canRedo: Bool {
        return _history.canRedo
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
    public func undo(to newHeadID: HistoryPointID? = nil) -> Bool {
        precondition(_transaction == nil)
        return _history.undo(to: newHeadID)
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
    public func redo(to newHeadID: HistoryPointID? = nil) -> Bool {
        precondition(_transaction == nil)
        return _history.redo(to: newHeadID)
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
