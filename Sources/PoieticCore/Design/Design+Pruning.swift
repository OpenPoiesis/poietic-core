//
//  Design+Pruning.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 13/12/2026.
//

extension Design {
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
        guard let existingID = version(keepID)?.compositeID else {
            preconditionFailure("No composite \(compositeID)")
        }
        precondition(existingID == compositeID, "Composite and version mismatch for pruning")

        let replaceCurrent: Bool
        if let currentVersionID, contains(version: currentVersionID, in: compositeID) {
            replaceCurrent = true
        }
        else {
            replaceCurrent = false
        }
        
        var removed: [CompositeVersionID] = []
        for version in versions(of: compositeID) where version.id != keepID {
            removeCompositeVersion(version.id)
            removed.append(version.id)
        }
        
        undoList.removeAll { removed.contains($0) }
        redoList.removeAll { removed.contains($0) }

        if replaceCurrent {
            self.currentVersionID = keepID
        }
        return removed
    }

    public func removeComposite(_ id: CompositeID) {
        guard _composites.contains(id) else {
            preconditionFailure("Unknown composite ID \(id)")
        }

        let versions = self.versions(of: id)
        for version in versions {
            removeCompositeVersion(version.id)
        }
        if mainCompositeID == id {
            mainCompositeID = nil
        }
    }
    
    internal func removeCompositeVersion(_ id: CompositeVersionID) {
        guard let composite = _compositeVersions[id] else {
            preconditionFailure("Unknown composite version ID \(id)")
        }
        // Sanity assertion: Currently no one can retain a version.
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

        // Identity clean-up
        _compositeVersions.remove(id)
        identityManager.free(id)
        if _composites.release(composite.compositeID) {
            identityManager.free(composite.compositeID)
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
