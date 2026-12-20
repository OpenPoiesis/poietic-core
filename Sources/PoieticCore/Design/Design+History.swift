//
//  Design+History.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 19/12/2026.
//

// TODO: Consider moving this to Design+Pruning.swift and renaming the file to Design+Editing or something similar

extension Design {
    /// Appends a new history point to the history with given state.
    ///
    /// - Returns: Created history point which base is previous history head or `nil` if there
    ///   was no previous history.
    /// - Precondition: Composite versions in the provided `state` must exist in the design
    ///   and the composite must contain the provided version.
    ///
    /// - Note: Use this function cautiously, it is intended for manual history repairs.
    ///
    /// - SeeAlso: ``commit(_:appendHistory:)-31u32``
    ///
    @discardableResult
    public func appendHistory(state: HistoryPoint.State) -> HistoryPoint {
        for (compositeID, versionID) in state {
            precondition(contains(compositeVersion: versionID, inComposite: compositeID))
        }
        
        let pointID = identityManager.reserveNew(type: .historyPoint)

        let baseID: HistoryPointID? = _history.head?.id
        
        let point = _history.record(id: pointID, base: baseID, state: state)
        identityManager.use(reserved: pointID)
        return point
    }
}
