//
//  DesignLoader+composites.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 16/12/2026.
//

extension DesignLoader {
    internal func resolveComposites(rawDesign: RawDesign,
                                    identities: IdentityResolution)
    throws (DesignLoaderError) -> CompositeResolution
    {
        assert(rawDesign.composites.count == identities.compositeIdentities.count)
        
        var resolvedComposites: [ResolvedComposite] = []
        
        var index = 0
        for (identity, rawComposite) in zip(identities.compositeIdentities, rawDesign.composites) {
            let ids: [ObjectVersionID]
            
            do {
                ids = try resolveComposite(rawComposite, identities: identities)
            }
            catch {
                throw .item(.composites, index, error)
            }
            let resolved = ResolvedComposite(compositeID: identity.compositeID,
                                             versionID: identity.versionID,
                                             members: ids)
            resolvedComposites.append(resolved)
            index += 1
        }
        
        return CompositeResolution(composites: resolvedComposites)
    }

    /// - Returns: List of indices of object versions in the list of all object versions.
    ///
    internal func resolveComposite(_ raw: RawComposite, identities: IdentityResolution)
    throws (DesignLoaderError.ItemError) -> [ObjectVersionID]
    {
        var ids: [ObjectVersionID] = []
        var seenObjects: Set<ObjectID> = []

        for (objectIndex, rawObjectVersionID) in raw.members.enumerated() {
            guard let objectVersionID: ObjectVersionID = identities[rawObjectVersionID] else {
                throw .unknownObjectVersionID(rawObjectVersionID)
            }

            // Check for duplicate objects (same object with different object versions in one composite)
            // Get objectID using the object version index
            guard let objectID = identities.versionToObjectMap[objectVersionID] else {
                fatalError("Identity resolution failed")
            }

            if seenObjects.contains(objectID) {
                throw .duplicateObject(objectID, index: objectIndex)
            }
            seenObjects.insert(objectID)

            ids.append(objectVersionID)
        }
        return ids
    }
    
    internal func insertComposites(_ resolvedComposites: [ResolvedComposite],
                                   objectVersionMap: [ObjectVersionID:ObjectVersion],
                                   into design: Design)
    throws (DesignLoaderError)
    {
        var versions: [CompositeVersion] = []
        
        for (i, resolved) in resolvedComposites.enumerated() {
            precondition(!design.contains(compositeVersion: resolved.versionID))
            let objects = resolved.members.compactMap { objectVersionMap[$0] }
            
            let version = CompositeVersion(compositeID: resolved.compositeID,
                                           versionID: resolved.versionID,
                                           objects: objects)
            
            do {
                try StructuralValidator.validate(objects: objects, in: version)
            }
            catch {
                throw .item(.composites, i, .brokenStructuralIntegrity(error))
            }
            versions.append(version)
        }
        for version in versions {
            design.unsafeInsert(version)
        }
    }
    

}
