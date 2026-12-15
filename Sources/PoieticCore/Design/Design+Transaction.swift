//
//  Design+Transaction.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 12/12/2026.
//


public enum CommitResult {
    case historyPoint(HistoryPoint)
    case contentOnly
    case noChanges
}

public struct CommitError: Error {
    public let validation: [CompositeVersionID:CompositeValidationError]
}


extension Design {
    /// `true` if the design has a pending transaction.
    ///
    public var transactionPending: Bool { self._transaction != nil }
    
    // TODO: Alternative names: begin(), beginTransaction()
    public func beginTransaction() -> Transaction {
        precondition(_transaction == nil)
        let trans = Transaction(design: self, base: _history.head)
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
    /// - Precondition: The transaction must contain at most one composite version.
    ///                 This requirement will be lifted once support for multiple composites
    ///                 is fully implemented.
    ///
    @discardableResult
    public func commit(_ transaction: Transaction, appendHistory: Bool = true)
    throws (CommitError) -> CommitResult
    {
        precondition(_transaction === transaction)
        precondition(transaction.state == .open)
        // FIXME: Remove this precondition once we support multi-composite transactions
        precondition(transaction.drafts.count <= 1)
        
        // 1. Validate
        // --------------------------------
        var errors: [CompositeVersionID:CompositeValidationError] = [:]
        for draft in transaction.drafts {
            do {
                try validate(draft)
            }
            catch {
                errors[draft.id] = error
            }
        }
        guard errors.isEmpty else {
            throw CommitError(validation: errors)
        }
        
        // 2. Insert new versions
        // --------------------------------

        for draft in transaction.drafts {
            let version = CompositeVersion(compositeID: draft.compositeID,
                                           versionID: draft.id,
                                           objects: draft.objects)
            unsafeInsert(version)
        }

        // 3. Append history
        // --------------------------------
        let point: HistoryPoint?
        if appendHistory {
            let pointID = identityManager.reserveNew(type: .historyPoint)

            point = _history.record(id: pointID,
                                    base: transaction.base,
                                    state: transaction.historyState)
            identityManager.use(reserved: pointID)
        }
        else {
            point = nil
        }
        
        // 6. Finalise
        // --------------------------------
        identityManager.use(reserved: Array(transaction._reservations))
        transaction.accept()
        self._transaction = nil

        if let point {
            return .historyPoint(point)
        }
        else {
            return .contentOnly
        }
        // TODO: return .noChanges when drafts is empty
    }

    /// Unsafely create a named composite.
    ///
    /// Used by the design loader when finalising loading.
    ///
    internal func unsafeAssignName(name: String, versionID: CompositeVersionID) {
        _namedComposites[name] = version(versionID)
    }
    
    public func setName(_ name: String, for versionID: CompositeVersionID) {
        guard let version = version(versionID) else {
            preconditionFailure("Unknown composite version \(versionID)")
        }
        _namedComposites[name] = version
    }

    internal func validate(_ draft: CompositeDraft) throws (CompositeValidationError) {
        precondition(!_compositeVersions.contains(draft.id), "Duplicate composite version ID \(draft.id)")
        
        let objects: [ObjectVersion] = draft.objects
        do {
            try StructuralValidator.validate(objects: objects, in: draft)
        }
        catch {
            throw .brokenStructuralIntegrity(error)
        }
        let checker = ConstraintChecker(metamodel)
        try checker.validate(draft)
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
    public func unsafeInsert(_ compositeVersion: CompositeVersion) {
        precondition(!_compositeVersions.contains(compositeVersion.id),
                     "Duplicate composite version ID \(compositeVersion.id)")

        for object in compositeVersion.objects {
            if _objects.contains(object.objectID) {
                _objects.retain(object.objectID)
            }
            else {
                _objects.insert(LogicalObject(id: object.objectID))
            }
            _objectVersions.insertOrRetain(object)
        }

        _compositeVersions.insert(compositeVersion)
        if _composites.contains(compositeVersion.compositeID) {
            _composites.retain(compositeVersion.compositeID)
        }
        else{
            let composite = Composite(id:compositeVersion.compositeID)
            _composites.insert(composite)
        }
    }

}
