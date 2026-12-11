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
    
    var _drafts: [CompositeVersionID: TransientPlane]
    var _reservations: Set<PersistentID>

    public init(design: Design) {
        self.design = design
        self._drafts = [:]
        self._reservations = Set()
        self.state = .open
    }
    
    func accept() {
        precondition(state == .open)
        self.state = .accepted
    }
    
    func discard() {
        precondition(state == .open)
        self.state = .discarded
        for draft in _drafts.values {
            draft.discard()
        }
    }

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
        _reservations.formUnion(reservations)
    }

    /// Create a new composite version or derive a version from an existing composite.
    ///
    /// - Parameters:
    ///     - original: A composite version to derive new version. If not provided,
    ///       a new version will be created.
    ///     - requiredID: Required version ID of the new composite version.
    ///       Must be unique and must not already exist in the design.
    ///       If not provided, a new unique ID is generated.
    ///
    /// The newly derived version will not own any of the objects from the
    /// original version.
    /// See ``TransientPlane/init(design:id:objects:)`` for more information
    /// about how the objects from the original version are going to be treated.
    ///
    /// - Precondition: The `originalID` version must exist in the design.
    /// - Precondition: The design must not contain a version with `requiredID`.
    ///
    /// - SeeAlso: ``accept(_:appendHistory:)``, ``discard(_:)``
    ///
    @discardableResult
    public func create(deriving originalID: CompositeVersionID? = nil,
                       requiredID: CompositeVersionID? = nil) -> TransientPlane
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
        
        let derived: TransientPlane
        if let originalID {
            guard let original = design.version(originalID) else {
                preconditionFailure("Unknown composite version ID \(originalID) to derive from")
            }

            derived = TransientPlane(transaction: self,
                                     compositeID: original.compositeID,
                                     versionID: newVersionID,
                                     objects: original.objects)
        }
        else {
            // FIXME: Remove main composite reference once we moved fully to composites
            
            let compositeID: CompositeID
            if let id = design.mainCompositeID {
                compositeID = id
            }
            else {
                compositeID = design._initialiseMainComposite()
            }

            derived = TransientPlane(transaction: self,
                                     compositeID: compositeID,
                                     versionID: newVersionID)
        }

        _drafts[newVersionID] = derived
        return derived
    }
    
}
