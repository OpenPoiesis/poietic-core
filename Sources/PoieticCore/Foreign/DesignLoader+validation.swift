//
//  DesignLoader+validation.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 14/10/2025.
//

extension DesignLoader {
    /// Initial validation of the raw design.
    ///
    /// The method validates:
    ///
    /// - Whether the object snapshot IDs and plane IDs, if provided, are unique
    ///
    /// - Returns: Validated context that is meant to be used as an input for identity resolution.
    /// - Note: This is just preliminary validation required for identity resolution, it does not
    ///         validate structural integrity. It is not possible to validate structural integrity
    ///         at this stage, because we do not have all necessary information about object
    ///         references.
    ///
    internal func validate(rawDesign: RawDesign, identityManager: IdentityManager)
        throws (DesignLoaderError) -> ValidationResolution
    {
        // 1. Validate duplicate IDs.
        var seen: Set<RawEntityID> = Set()
        
        for (index, object) in rawDesign.objects.enumerated() {
            guard let id = object.versionID else { continue }
            if seen.contains(id) {
                throw .item(.objects, index, .duplicateForeignID(id))
            }
            seen.insert(id)
        }

        for (index, composite) in rawDesign.composites.enumerated() {
            guard let id = composite.versionID else { continue }
            if seen.contains(id) {
                throw .item(.composites, index, .duplicateForeignID(id))
            }
            seen.insert(id)
        }

        if let history = rawDesign.history {
            for (index, point) in history.points.enumerated() {
                guard let id = point.id else { continue }
                if seen.contains(id) {
                    throw .item(.history, index, .duplicateForeignID(id))
                }
                seen.insert(id)
            }
        }
        
        return ValidationResolution(identityManager: identityManager,
                                    objects: rawDesign.objects,
                                    composites: rawDesign.composites,
                                    historyPoints: rawDesign.history?.points ?? [])
        
    }

}
