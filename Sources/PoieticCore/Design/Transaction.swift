//
//  Transaction.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 11/12/2026.
//

public final class Transaction {
    /// State of the transaction.
    ///
    public enum State {
        /// The transaction is open and can be modified
        case open
        /// The transaction was accepted and can not be modified any more.
        case accepted
        /// The transaction was discarded and can not be modified any more.
        case discarded
    }

    /// Design which this transaction is associated with.
    ///
    /// Used for identity reservation.
    public unowned let design: Design
    
    public internal(set) var state: State
    
    var _drafts: [CompositeVersionID: CompositeDraft]
    var _reservations: Set<PersistentID>
    var composites: [CompositeID] { _drafts.values.map {$0.compositeID} }
    var drafts: [CompositeDraft] { Array(_drafts.values) }
    public internal(set) var base: HistoryPoint?
    var historyState: HistoryPoint.State

    internal init(design: Design, base: HistoryPoint? = nil) {
        self.design = design
        self._drafts = [:]
        self._reservations = Set()
        self.state = .open
        self.base = base
        if let base {
            self.historyState = base.state
        }
        else {
            self.historyState = [:]
        }
    }
    
    func accept() {
        precondition(state == .open)
        self.state = .accepted
    }
    
    func discard() {
        precondition(state == .open)
        self.state = .discarded
    }
    
    public func draft(_ id: CompositeVersionID) -> CompositeDraft {
        guard let draft = _drafts[id] else {
            preconditionFailure("Unknown draft '\(id)'")
        }
        return draft
    }

    // MARK: - Reservation
    
    public func reserve(_ id: PersistentID, kind: IdentityKind) -> Bool {
        precondition(state == .open)

        if design.identityManager.reserve(id, type: kind) {
            self._reservations.insert(id)
            return true
        }
        else {
            return false
        }
    }
    public func reserveNew(kind: IdentityKind) -> PersistentID {
        precondition(state == .open)

        let id = design.identityManager.reserveNew(type: kind)
        self._reservations.insert(id)
        return id
    }
    public func reserveIfNeeded(_ id: PersistentID, kind: IdentityKind) -> Bool {
        precondition(state == .open)

        if design.identityManager.reserveIfNeeded(id, type: kind) {
            self._reservations.insert(id)
            return true
        }
        else {
            return false
        }
    }
    
    private func reserveIfRequiredOrCreate(_ requiredID: PersistentID?, kind: IdentityKind) -> PersistentID {
        let resultID: PersistentID
        if let requiredID {
            let success = reserve(requiredID, kind: kind)
            precondition(success, "ID already used (\(requiredID)")
            resultID = requiredID
        }
        else {
            resultID = reserveNew(kind: kind)
        }
        return resultID
    }
    
    public func unsafeInsertReservations(_ reservations: some Collection<PersistentID>) {
        precondition(state == .open)
        _reservations.formUnion(reservations)
    }
    
    // MARK: - Composites
    
    @discardableResult
    public func createComposite(requiredCompositeID compositeID: CompositeID? = nil,
                                requiredVersionID versionID: CompositeVersionID? = nil)
    -> CompositeDraft
    {
        precondition(state == .open)

        if let versionID {
            let success = self.reserve(versionID, kind: .compositeVersion)
            precondition(success, "Duplicate version ID: \(versionID)")
        }
        if let compositeID {
            let success = self.reserve(compositeID, kind: .composite)
            precondition(success, "Duplicate composite ID \(compositeID)")
        }

        // Create new identities, if not requested explicitly.
        let actualVersionID = versionID ?? self.reserveNew(kind: .compositeVersion)
        let actualID = compositeID ?? self.reserveNew(kind: .composite)

        let draft = CompositeDraft(transaction: self,
                                   compositeID: actualID,
                                   versionID: actualVersionID)
        _drafts[actualVersionID] = draft
        historyState[actualID] = actualVersionID
        return draft
    }
    
    /// Create a new composite version draft.
    ///
    /// - Parameters:
    ///     - compositeID: ID of a composite to create version of. New composite
    ///     - requiredID: Required version ID of the new composite version.
    ///       Must be unique and must not already exist in the design.
    ///       If not provided, a new unique ID is generated.
    ///
    /// - Precondition: The design must not contain a composite version with `requiredID`.
    ///
    /// - SeeAlso: ``Design/commit(_:appendHistory:)``, ``Design/abortTransaction(_:)``
    ///
    @discardableResult
    public func create(versionOf compositeID: CompositeID, requiredID: CompositeVersionID? = nil) -> CompositeDraft
    {
        precondition(state == .open)

        let versionID: CompositeID = reserveIfRequiredOrCreate(requiredID, kind: .compositeVersion)

        let draft = CompositeDraft(transaction: self,
                                   compositeID: compositeID,
                                   versionID: versionID)
        _drafts[versionID] = draft
        historyState[compositeID] = versionID
        return draft
    }
    
    /// Derive a new composite version draft from another composite version.
    ///
    /// The new composite draft will contain all the objects from the original.
    ///
    /// - Parameters:
    ///     - originalID: ID of existing composite version to be derived from.
    ///     - requiredID: Required version ID of the new composite version.
    ///       Must be unique and must not already exist in the design.
    ///       If not provided, a new unique ID is generated.
    ///
    /// - Precondition: The design must not contain a composite version with `requiredID`.
    ///
    /// - SeeAlso: ``Design/commit(_:appendHistory:)``, ``Design/abortTransaction(_:)``
    ///
    @discardableResult
    public func create(deriving originalID: CompositeVersionID,
                       requiredID: CompositeVersionID? = nil) -> CompositeDraft
    {
        precondition(state == .open)
        
        guard let original = design.compositeVersion(originalID) else {
            preconditionFailure("Unknown composite version ID \(originalID) to derive from")
        }

        
        let versionID: CompositeID = reserveIfRequiredOrCreate(requiredID, kind: .compositeVersion)
        
        let draft = CompositeDraft(transaction: self,
                                   compositeID: original.compositeID,
                                   versionID: versionID,
                                   objects: original.objects)

        _drafts[versionID] = draft
        historyState[original.compositeID] = versionID
        return draft
    }
    
    public func deriveMainVersion(requiredID: CompositeVersionID? = nil) -> CompositeDraft {
        guard let mainID = design.mainCompositeID,
              let current = design.currentCompositeVersion(of: mainID)
        else {
            preconditionFailure("Design has no current main composite version")
        }

        return create(deriving: current.id, requiredID: requiredID)
    }
}
