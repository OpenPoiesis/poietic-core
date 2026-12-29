//
//  DesignLoader+content.swift
//  poietic-core
//

extension DesignLoader {
    /// Load a content-only raw design as an implicit main composite.
    ///
    /// The raw design is expected to have objects, no composite versions, no
    /// roots and no history. The implicit main composite contains all object
    /// versions. An initial history point selecting the implicit composite
    /// version is synthesised unless
    /// ``DesignLoader/Options/noImplicitMainHistory`` is set.
    ///
    internal func loadContentOnly(_ rawDesign: RawDesign,
                                  into design: Design)
    throws (DesignLoaderError) -> Design
    {
        let identities = try resolveIdentities(
            rawDesign: rawDesign,
            identityStrategy: .requireProvided,
            identityManager: design.identityManager
        )
        let resolvedObjects = try resolveObjectVersions(
            rawDesign: rawDesign,
            identities: identities
        )

        // An implicit composite cannot contain two versions of one object.
        var seenObjects: Set<ObjectID> = []
        for (index, identity) in identities.objectIdentities.enumerated() {
            guard seenObjects.insert(identity.objectID).inserted else {
                throw .item(.composites, 0, .duplicateObject(identity.objectID, index: index))
            }
        }

        // These identities have no raw counterparts.
        let compositeID: CompositeID = design.identityManager.reserveNew(type: .composite)
        let versionID: CompositeVersionID = design.identityManager.reserveNew(type: .compositeVersion)

        var historyPointID: HistoryPointID? = nil
        if !options.contains(.noImplicitMainHistory) {
            historyPointID = design.identityManager.reserveNew(type: .historyPoint)
        }

        var reserved = identities.reserved
        reserved.append(compositeID)
        reserved.append(versionID)
        if let historyPointID {
            reserved.append(historyPointID)
        }

        let objects = try createObjects(resolution: resolvedObjects)

        var objectVersionMap: [ObjectVersionID: ObjectVersion] = [:]
        for object in objects {
            objectVersionMap[object.versionID] = object
        }

        let implicitComposite = ResolvedComposite(
            compositeID: compositeID,
            versionID: versionID,
            members: objects.map(\.versionID)
        )
        try insertComposites(
            [implicitComposite],
            objectVersionMap: objectVersionMap,
            into: design
        )

        if let historyPointID {
            let historyPoint = HistoryPoint(
                id: historyPointID,
                sequence: 1,
                state: [compositeID: versionID]
            )
            design._history = History(
                points: [historyPoint],
                redo: [],
                head: historyPointID
            )
        }
        else {
            design._history = History()
        }

        try finaliseDesign(
            design: design,
            roots: [Design.MainCompositeName: compositeID]
        )

        design.identityManager.use(reserved: reserved)
        return design
    }
}
