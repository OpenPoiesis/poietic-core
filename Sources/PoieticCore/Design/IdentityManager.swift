//
//  IdentityManager.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 05/05/2025.
//

/// Thread-safe identity management.
///
/// All methods are atomic. Intended to be used within transaction boundaries. Transactions
/// are responsible for reservations, consuming used or releasing unused reservations.
///
public class IdentityManager {
    // IMPORTANT Development note: Keep this in sync with DesignEntityID
    
    @usableFromInline
    var sequence: UInt64 = 1
    @usableFromInline
    var used: [PersistentID:IdentityKind] = [:]
    @usableFromInline
    var reserved: [PersistentID:IdentityKind] = [:]
   
    /// Check whether the identity manager contains given ID regardless of its type.
    ///
    /// The identity manager contains the ID if it is either used or reserved.
    @inlinable
    func contains(_ id: PersistentID) -> Bool {
        used[id] != nil || reserved[id] != nil
    }

    @inlinable
    func type(_ id: PersistentID) -> IdentityKind? {
        used[id] ?? reserved[id]
    }

    @inlinable
    internal func next() -> PersistentID {
        var nextValue = sequence
        while contains(PersistentID(intValue: nextValue)) {
            nextValue += 1
        }
        sequence = nextValue + 1
        return PersistentID(intValue: nextValue)
    }
    
    /// Checks whether a given ID is reserved.
    ///
    /// - Returns: `true` when the ID is reserved, otherwise `false`. The method also returns `false`
    /// when the given ID is used, but not reserved.
    ///
    @inlinable
    public func isReserved(_ id: PersistentID, type: IdentityKind) -> Bool {
        reserved[id] == type
    }
    
    /// Checks whether a given ID is used.
    ///
    /// - Returns: `true` when the ID is used, otherwise `false`. The method also returns `false`
    /// when the given ID is reserved, but not used.
    ///
    @inlinable
    public func isUsed(_ id: PersistentID) -> Bool {
        used[id] != nil
    }
    
    @inlinable
    public func reserveNew(type: IdentityKind) -> PersistentID {
        let nextID = next()
        reserved[nextID] = type
        return nextID
    }

    @inlinable
    @discardableResult
    public func reserve(_ id: PersistentID, type: IdentityKind) -> Bool {
        if contains(id) {
            return false
        }
        else {
            reserved[id] = type
            return true
        }
    }
    
    /// - Returns: `true` when ID was successfully reserved or when ID already exists and is of the
    ///   requested type. If the ID exists and is of different type it returns `false`.
    @inlinable
    @discardableResult
    public func reserveIfNeeded(_ id: PersistentID, type: IdentityKind) -> Bool {
        if let existingType = self.type(id) {
            return existingType == type
        }
        else { // we do not have the ID
            reserved[id] = type
            return true
        }
    }
    
    /// Returns: `true` if there was a reservation for given ID and was released. Otherwise returns
    ///          `false`.
    @inlinable
    @discardableResult
    public func freeReservation(_ id: PersistentID) -> Bool {
        reserved.removeValue(forKey: id) != nil
    }
    
    /// Free reservations regardless of their entity type.
    @inlinable
    public func freeReservations(_ toFree: [PersistentID]) {
        for id in toFree {
            reserved.removeValue(forKey: id)
        }
    }
    
    /// Use reservations from the list.
    ///
    /// The IDs in the list will be marked as used, if they are reserved.
    /// Not reserved IDs will be ignored.
    ///
    @inlinable
    public func use(reserved values: some Collection<PersistentID>) {
        // To be able to fail on non-reserved IDs, the reserveIfNeeded would have to distinguish
        // between: new reservation, existing reservation, type mismatch.
        for value in values {
            guard let type = self.reserved.removeValue(forKey: value) else {
                continue
            }
            used[value] = type
        }
    }

    /// Use previously reserved ID.
    ///
    /// The ID will be marked as used.
    ///
    /// - Precondition: The ID must be reserved when calling this method.
    ///
    @inlinable
    public func use(reserved id: PersistentID) {
        guard let type = reserved[id] else {
            fatalError("Unknown ID reservation: \(id)")
        }
        reserved[id] = nil
        used[id] = type
    }
    
    @inlinable
    internal func use(new id: PersistentID, type: IdentityKind) {
        precondition(!contains(id))
        used[id] = type
    }

    @inlinable
    public func free(_ id: PersistentID) {
        precondition(used[id] != nil)
        used[id] = nil
    }
}

