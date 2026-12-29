//
//  DesignLoader+objects.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 18/10/2025.
//

extension DesignLoader { // Object snapshots
    internal func resolveObjectVersions(
        rawDesign: RawDesign,
        identities: IdentityResolution
    ) throws (DesignLoaderError) -> ObjectResolution
    {
        // Sanity check
        assert(identities.objectIdentities.count == rawDesign.objects.count)
        
        var snapshots: [ResolvedObjectVersion] = []
        
        var index: Int = 0
        for (identity, rawSnapshot) in zip(identities.objectIdentities, rawDesign.objects) {
            let snapshot: ResolvedObjectVersion
            do {
                snapshot = try resolveObjectVersion(
                    versionID: identity.versionID,
                    objectID: identity.objectID,
                    rawObject: rawSnapshot,
                    identities: identities)
            }
            catch {
                throw .item(.objects, index, error)
            }
            snapshots.append(snapshot)
            index += 1
        }

        return ObjectResolution(objects: snapshots, identities: identities)
    }

    internal func resolveObjectVersion(
        versionID: ObjectVersionID,
        objectID: ObjectID,
        rawObject: RawObject,
        identities: IdentityResolution)
    throws (DesignLoaderError.ItemError) -> ResolvedObjectVersion
    {
        var refs: [ObjectID] = []
        
        for foreignRef in rawObject.topology.references {
            guard let id: ObjectID = identities[foreignRef] else {
                throw .unknownID(foreignRef)
            }
            refs.append(id)
        }

        guard let typeName = rawObject.typeName else {
            throw .missingObjectType
        }
        
        let topologyType: TopologyType?
        switch rawObject.topology.type {
        case .none: topologyType = nil
        case "unstructured": topologyType = .unstructured
        case "node": topologyType = .node
        case "edge": topologyType = .edge
        default:
            throw .unknownTopologyType(rawObject.topology.type ?? "(none)")
        }
        
        var attributes: [String:Variant] = rawObject.attributes

        // Version 0.0.1
        // TODO: Move this somewhere earlier, maybe even to reader. This is here only historically.
        if compatibilityVersion == SemanticVersion(0, 0, 1)
                || (options.contains(.useIDAsNameAttribute))
        {
            if let id = rawObject.objectID,
               case let .string(name) = id,
               attributes["name"] == nil
            {
                attributes["name"] = Variant(name)
            }
        }

        let snapshot = ResolvedObjectVersion(
            snapshotID: versionID,
            objectID: objectID,
            typeName: typeName,
            topologyType: topologyType,
            topologyReferences: refs,
            attributes: attributes
        )
        return snapshot
    }

    /// Create snapshots from raw snapshots.
    ///
    /// Reservation is created using ``reserveIdentities(snapshots:with:)``.
    ///
    internal func createObjects(resolution: ObjectResolution)
    throws (DesignLoaderError) -> [ObjectVersion]
    {
        var result: [ObjectVersion] = []
        
        for (i, resolvedObject) in resolution.objects.enumerated() {
            do {
                let version = try createObject(resolvedObject)
                result.append(version)
            }
            catch {
                throw .item(.objects, i, error)
            }
        }
        return result
    }

    /// Create a snapshot from its raw representation.
    ///
    /// Requirements:
    /// - Snapshot object type must exist in the metamodel.
    /// - Snapshot structural type must be valid and must match the object type.
    /// - All references must exist within the reservations.
    ///
    /// Reservation is created using ``reserveIdentities(snapshots:with:)``.
    ///
    internal func createObject(_ resolvedObject: ResolvedObjectVersion)
    throws (DesignLoaderError.ItemError) -> ObjectVersion
    {
        // IMPORTANT: Sync the logic (especially preconditions) as in CompositeDraft.create(...)
        // TODO: Consider moving this to Design (as well as its CompositeDraft counterpart)
        guard let type = metamodel.objectType(name: resolvedObject.typeName) else {
            throw .unknownObjectType(resolvedObject.typeName)
        }
        
        let topology: Topology
        let references = resolvedObject.topologyReferences
        switch resolvedObject.topologyType {
        case .none:
            switch type.topologyType {
            case .unstructured: topology = .unstructured
            case .node: topology = .node
            default: throw .topologyTypeMismatch(type.topologyType)
            }
        case .unstructured:
            guard type.topologyType == .unstructured else {
                throw .topologyTypeMismatch(type.topologyType)
            }
            topology = .unstructured
        case .node:
            guard type.topologyType == .node else {
                throw .topologyTypeMismatch(type.topologyType)
            }
            topology = .node
        case .edge:
            guard type.topologyType == .edge else {
                throw .topologyTypeMismatch(type.topologyType)
            }
            guard references.count == 2 else {
                throw .invalidTopologyType
            }
            topology = .edge(references[0], references[1])
        }
        

        var attributes: [String:Variant] = resolvedObject.attributes ?? [:]
        
        // Set default attributes according to the type
        // TODO: Should this be here?
        for attribute in type.attributes {
            guard attributes[attribute.name] == nil else { continue }
            attributes[attribute.name] = attribute.defaultValue
        }
        
        let snapshot = ObjectVersion(type: type,
                                      versionID: resolvedObject.versionID,
                                      objectID: resolvedObject.objectID,
                                      topology: topology,
                                      attributes: attributes)
        return snapshot
    }

} // extension Object snapshots
