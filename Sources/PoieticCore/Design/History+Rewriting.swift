//
//  History+Rewriting.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 18/12/2026.
//

extension HistoryPoint {
    public func edited(replacing: [CompositeID:CompositeVersionID],
                       removing: [CompositeID]) -> HistoryPoint
    {
        var newState: State = State()
        for (compositeID, originalID) in state {
            if let newID = replacing[compositeID] {
                newState[compositeID] = newID
            }
            else if !removing.contains(compositeID) {
                newState[compositeID] = originalID
            }
        }
        return HistoryPoint(base: base, id: id, sequence: sequence, state: newState)
    }
}

extension History {
    enum _PointChange {
        case replace(CompositeVersionID)
        case remove
        case none
    }

    public func rewrite(pruning compositeID: CompositeID, versions pruneIDs: [CompositeVersionID]) {
        var edits: [(HistoryPoint, _PointChange)] = []
        
        for point in self.points {
            guard let versionID = point.state[compositeID],
                  pruneIDs.contains(versionID)
            else {
                edits.append((point, .none))
                continue
            }
            let ancestor = nearestAncestor(from: point.id,
                                           with: compositeID,
                                           notIn: pruneIDs)
            let change: _PointChange
            if let replacementVersionID = ancestor?.state[compositeID] {
                change = .replace(replacementVersionID)
            }
            else {
                change = .remove
            }
            edits.append((point, change))
        }
        
        var newPoints: [HistoryPointID:HistoryPoint] = [:]
        for (point, change) in edits {
            switch change {
            case .none:
                newPoints[point.id] = point
            case .replace(let versionID): break
                let newPoint = point.edited(replacing: [compositeID:versionID], removing: [])
                newPoints[newPoint.id] = newPoint
            case .remove:
                let newPoint = point.edited(replacing: [:], removing: [compositeID])
                newPoints[newPoint.id] = newPoint
            }
        }
        self._points = newPoints
    }
}
