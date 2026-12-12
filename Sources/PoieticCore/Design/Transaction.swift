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
    var _removedComposites: Set<CompositeVersionID>
    var removedComposites: [CompositeVersionID] { Array(_removedComposites) }

    var drafts: [CompositeDraft] { Array(_drafts.values) }
    
    internal init(design: Design) {
        self.design = design
        self._drafts = [:]
        self._reservations = Set()
        self._removedComposites = Set()
        self.state = .open
    }
    
    func accept() {
        precondition(state == .open)
        self.state = .accepted
    }
    
    func discard() {
        precondition(state == .open)
        self.state = .discarded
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
    
    public func unsafeInsertReservations(_ reservations: some Collection<PersistentID>) {
        precondition(state == .open)
        _reservations.formUnion(reservations)
    }
    
    // MARK: - Composites
    
    /// Create a new composite version draft.
    ///
    /// - Parameters:
    ///     - requiredID: Required version ID of the new composite version.
    ///       Must be unique and must not already exist in the design.
    ///       If not provided, a new unique ID is generated.
    ///
    /// - Precondition: The design must not contain a composite version with `requiredID`.
    ///
    /// - SeeAlso: ``Design/commit(_:appendHistory:)``, ``Design/abortTransaction(_:)``
    ///
    @discardableResult
    public func create(requiredID: CompositeVersionID? = nil) -> CompositeDraft
    {
        precondition(state == .open)

        let newVersionID: CompositeVersionID
        
        if let requiredID {
            let success = reserve(requiredID, kind: .compositeVersion)
            precondition(success, "ID already used (\(requiredID)")
            newVersionID = requiredID
        }
        else {
            newVersionID = reserveNew(kind: .compositeVersion)
        }
        
        // FIXME: Remove main composite reference once we moved fully to composites
            
        let compositeID = design.mainCompositeID ?? design._initialiseMainComposite()

        let draft = CompositeDraft(transaction: self,
                                   compositeID: compositeID,
                                   versionID: newVersionID)

        _drafts[newVersionID] = draft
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
        
        guard let original = design.version(originalID) else {
            preconditionFailure("Unknown composite version ID \(originalID) to derive from")
        }

        
        let newVersionID: CompositeVersionID
        if let requiredID {
            let success = reserve(requiredID, kind: .compositeVersion)
            precondition(success, "ID already used (\(requiredID)")
            newVersionID = requiredID
        }
        else {
            newVersionID = reserveNew(kind: .compositeVersion)
        }
        
        let draft = CompositeDraft(transaction: self,
                                   compositeID: original.compositeID,
                                   versionID: newVersionID,
                                   objects: original.objects)

        _drafts[newVersionID] = draft
        return draft
    }
    
    public func remove(_ versionID: CompositeVersionID) {
        precondition(state == .open)
        
        guard _drafts[versionID] == nil else {
            _drafts[versionID] = nil
            return
        }
        precondition(design.contains(version: versionID), "Unknown composite version \(versionID)")
        
        _removedComposites.insert(versionID)
    }

}
