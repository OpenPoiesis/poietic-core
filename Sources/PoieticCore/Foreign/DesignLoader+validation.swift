//
//  DesignLoader+validation.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 14/10/2025.
//

extension DesignLoader {
    /// Validate that the raw design declares the loader's metamodel.
    ///
    /// A missing name or the special name `default` matches any metamodel.
    ///
    internal func validateMetamodel(rawDesign: RawDesign)
        throws (DesignLoaderError)
    {
        guard let expectedName = metamodel.name else { return }
        guard let name = rawDesign.metamodelName, name != "default" else { return }

        guard name == expectedName else {
            throw .design(.unknownMetamodel(name, expected: expectedName))
        }
    }

    /// Initial validation of the raw design.
    ///
    /// The method validates:
    ///
    /// - Whether the object version IDs are unique
    /// - Whether the composite version IDs are unique
    /// - Whether the history point IDs are unique
    ///
    /// - Throws: ``DesignLoaderError`` when validation fails.
    /// - Note: This is just preliminary validation required for identity resolution, it does not
    ///         validate structural integrity. It is not possible to validate structural integrity
    ///         at this stage, because we do not have all necessary information about object
    ///         references.
    ///
    internal func validate(rawDesign: RawDesign)
        throws (DesignLoaderError)
    {
        // TODO: Validation compares equal ID cases, should probably compare their strings.
        
        var seen: [RawEntityID:IdentityKind] = [:]
        
        for (index, object) in rawDesign.objects.enumerated() {
            if let versionID = object.versionID {
                if seen[versionID] != nil {
                    throw .item(.objects, index, .duplicateForeignID(versionID))
                }
                else {
                    seen[versionID] = .objectVersion
                }
            }

            if let id = object.objectID {
                if let existing = seen[id], existing != .object {
                    throw .item(.objects, index, .duplicateForeignID(id))
                }
                else {
                    seen[id] = .object
                }
            }
        }

        for (index, composite) in rawDesign.composites.enumerated() {
            if let versionID = composite.versionID {
                if seen[versionID] != nil {
                    throw .item(.composites, index, .duplicateForeignID(versionID))
                }
                else {
                    seen[versionID] = .compositeVersion
                }
            }

            if let id = composite.compositeID {
                if let existing = seen[id], existing != .composite {
                    throw .item(.composites, index, .duplicateForeignID(id))
                }
                else {
                    seen[id] = .composite
                }
            }
        }

        if let history = rawDesign.history {
            for (index, point) in history.points.enumerated() {
                guard let id = point.id else { continue }
                if seen[id] != nil {
                    throw .item(.history, index, .duplicateForeignID(id))
                }
                seen[id] = .historyPoint
            }
        }
    }

}
