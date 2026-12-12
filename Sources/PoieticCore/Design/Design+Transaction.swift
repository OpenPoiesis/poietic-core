//
//  Design+Transaction.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 12/12/2026.
//

extension Design {
    /// `true` if the design has a pending transaction.
    ///
    public var transactionPending: Bool { self._transaction != nil }
    
    // TODO: Alternative names: begin(), beginTransaction()
    public func beginTransaction() -> Transaction {
        precondition(_transaction == nil)
        let trans = Transaction(design: self)
        self._transaction = trans
        return trans
    }
    
    // TODO: Alternative names: abort(...), abortTransaction(...)
    public func abortTransaction(_ transaction: Transaction) {
        // We keep the parameter for the discipline and for the future,
        // despite having just one transaction at the moment.
        guard let current = _transaction else {
            preconditionFailure("No transaction to abort")
        }
        precondition(current === transaction)
        identityManager.freeReservations(Array(current._reservations))
        current.discard()
        self._transaction = nil
    }
    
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
        _removeCompositeVersion(id)
    }

    private func _removeCompositeVersion(_ id: CompositeVersionID) {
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
    
    /// Commits a transaction if valid, making its draft a composite version.
    ///
    /// Committing a transaction is analogous to a transaction commit in a database.
    ///
    /// Before the version is committed it is validated using
    /// ``ConstraintChecker/validate(_:)``.
    /// If the version does not violate any constraints and has referential
    /// integrity, then it is frozen: all owned objects in the version are
    /// frozen.
    ///
    /// A new ``CompositeVersion`` is created with all objects from the draft.
    /// The new composite version is added to the list of versions.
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
    /// - Precondition: The transaction must be open.
    /// - Precondition: The transaction must be the pending transaction of the design.
    ///
    @discardableResult
    public func commit(_ transaction: Transaction, appendHistory: Bool = true)
    throws (CompositeValidationError) -> CompositeVersion
    {
        precondition(_transaction === transaction)
        precondition(transaction.state == .open)
        
        let drafts = transaction.drafts
        // FIXME: Remove this precondition once we support multi-composite transactions
        precondition(drafts.count == 1)
        let draft = drafts[0]
        
        let validated = try validateAndInsert(draft)

        if appendHistory {
            if let currentVersionID {
                undoList.append(currentVersionID)
            }
            for id in redoList {
                _removeCompositeVersion(id)
            }
            redoList.removeAll()
        }
        currentVersionID = validated.id
        
        identityManager.use(reserved: Array(transaction._reservations))
        transaction.accept()
        self._transaction = nil

        return validated
    }

    /// Commit a transaction as a named composite, replacing the previous named composite with the same name.
    ///
    /// Example:
    ///
    /// ```swift
    /// let original = design.namedCompositeVersion(name: "settings")
    /// let transaction = design.beginTransaction()
    /// let draft = if let original {
    ///     transaction.create(deriving: original.id)
    /// } else {
    ///     transaction.create()
    /// }
    /// let settings: ObjectDraft
    ///
    /// if let obj = draft.first(type: .DiagramSettings) {
    ///    settings = draft.mutate(obj.id)
    /// }
    /// else {
    ///    settings = draft.create(.DiagramSettings)
    /// }
    ///
    /// settings["view_position"] = Variant(Point(100, 100))
    /// settings["view_zoom"] = Variant(2.0)
    ///
    /// try design.commit(transaction, replacingName: "settings")
    /// ```
    ///
    /// - SeeAlso: ``namedCompositeVersion(name:)``
    ///
    @discardableResult
    public func commit(_ transaction: Transaction, replacingName name: String)
    throws (CompositeValidationError) -> CompositeVersion {
        precondition(_transaction === transaction)
        precondition(transaction.state == .open)

        let drafts = transaction.drafts
        // FIXME: Remove this precondition once we support multi-composite transactions
        precondition(drafts.count == 1)
        let draft = drafts[0]

        let old = _namedComposites[name]
        let stable = try validateAndInsert(draft)

        if let old {
            _removeCompositeVersion(old.id)
        }
        _namedComposites[name] = stable

        identityManager.use(reserved: Array(transaction._reservations))

        transaction.accept()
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

    internal func validateAndInsert(_ draft: CompositeDraft) throws (CompositeValidationError) -> CompositeVersion {
        precondition(!_compositeVersions.contains(draft.id), "Duplicate composite version ID \(draft.id)")
        
        let objects: [ObjectVersion] = draft.objects
        do {
            try StructuralValidator.validate(objects: objects, in: draft)
        }
        catch {
            throw .brokenStructuralIntegrity(error)
        }
        
        let result = CompositeVersion(compositeID: draft.compositeID,
                                      versionID: draft.id,
                                      objects: objects)

        let checker = ConstraintChecker(metamodel)
        try checker.validate(result)

        unsafeInsert(result)
        return result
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

}
