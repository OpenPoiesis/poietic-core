//
//  Design+Pruning.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 13/12/2026.
//

extension Design {
    public func prune(_ compositeID: CompositeID, versions pruneIDs: [CompositeVersionID]) {
        precondition(self._transaction == nil, "No transaction must be open when pruning")
        precondition(contains(composite: compositeID))
        precondition(pruneIDs.allSatisfy({contains(compositeVersion: $0, inComposite: compositeID)}))
       
        _history.rewrite(pruning: compositeID, versions: pruneIDs)

        for versionID in Set(pruneIDs) {
            removeCompositeVersion(versionID)
        }
        if self.compositeVersions(of: compositeID).isEmpty {
            self.finalizeComposite(compositeID)
        }
    }

    /// Remove versions of a composite, keeping just one.
    ///
    /// - Parameters:
    ///     - compositeID: ID of a composite to be pruned.
    ///     - keepID: ID of a composite version to keep, the others will be removed.
    ///
    /// - Precondition: `compositeID` and `keepID` must exist in the design.
    /// 
    @discardableResult
    public func prune(_ compositeID: CompositeID, keeping keepID: CompositeVersionID) -> [CompositeVersionID] {
        guard let existingID = compositeVersion(keepID)?.compositeID else {
            preconditionFailure("No composite \(compositeID)")
        }
        precondition(existingID == compositeID, "Composite and version mismatch for pruning")

        let toRemove = compositeVersions(of: compositeID).compactMap {
            if $0.id != keepID { $0.id }
            else { nil }
        }

        prune(compositeID, versions: toRemove)

        return toRemove
    }

    public func removeComposite(_ compositeID: CompositeID) {
        guard _composites.contains(compositeID) else {
            preconditionFailure("Unknown composite ID \(compositeID)")
        }

        let versions = self.compositeVersions(of: compositeID)
        for version in versions {
            removeCompositeVersion(version.id)
        }
        let versionIDs = versions.map { $0.id }
        _history.rewrite(pruning: compositeID, versions: versionIDs)
        finalizeComposite(compositeID)
    }
    
    /// Remove composite version from the design – a surgery operation.
    ///
    /// - Important: Caller is responsible making sure the composite version is not referenced
    ///   from other places, such as history.
    ///
    internal func removeCompositeVersion(_ id: CompositeVersionID) {
        precondition(self._transaction == nil, "No transaction for surgery")

        guard let composite = _compositeVersions[id] else {
            preconditionFailure("Unknown composite version ID \(id)")
        }
        // Sanity assertion: Currently no one can retain a version.
        assert(_compositeVersions.referenceCount(id) == 1)

        for object in composite.objects {
            _release(objectVersion: object.versionID)
        }

        // Identity clean-up
        _compositeVersions.remove(id)
        identityManager.free(id)
        if _composites.release(composite.compositeID) {
            identityManager.free(composite.compositeID)
        }
    }
    
    internal func finalizeComposite(_ compositeID: CompositeID) {
        let removeKeys = _roots.compactMap {
            if $0.value == compositeID { $0.key }
            else { nil }
        }
        
        for key in removeKeys {
            _roots[key] = nil
        }

    }
    
    /// Release an object version.
    ///
    /// This method is called when a composite version containing an object version is removed from the design. If
    /// there are no composite versions referring to an object version, then the object version is removed from the design.
    ///
    internal func _release(objectVersion id: ObjectVersionID) {
        guard let object = _objectVersions[id] else {
            preconditionFailure("Unknown object version ID \(id)")
        }
        if _objectVersions.release(id) {
            identityManager.free(id)
            if _objects.release(object.objectID) {
                identityManager.free(object.objectID)
            }
        }
    }
}
