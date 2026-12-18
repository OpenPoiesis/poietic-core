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
        return HistoryPoint(id: id, sequence: sequence, base: base, state: newState)
    }
}

extension History {
    /// Rewrite history after the given versions of a composite are pruned.
    ///
    /// - Returns: History points removed by the rewrite, in sequence order.
    ///   Points whose state was rewritten but that survived are not included.
    @discardableResult
    public func rewrite(pruning compositeID: CompositeID,
                        versions pruneIDs: [CompositeVersionID]) -> [HistoryPointID]
    {
        guard !pruneIDs.isEmpty else { return [] }

        let pruneSet = Set(pruneIDs)

        // 1. Rewrite states, and remember which points became empty because of
        //    this prune.
        var rewritten: [HistoryPointID: HistoryPoint] = [:]
        var emptied: Set<HistoryPointID> = []

        for point in self.points {
            guard let selected = point.state[compositeID],
                  pruneSet.contains(selected)
            else {
                rewritten[point.id] = point
                continue
            }

            let ancestor = nearestAncestor(from: point.id,
                                           with: compositeID,
                                           notIn: pruneIDs)

            let edited: HistoryPoint
            if let fallback = ancestor?.state[compositeID] {
                edited = point.edited(replacing: [compositeID: fallback], removing: [])
            }
            else {
                edited = point.edited(replacing: [:], removing: [compositeID])
            }

            rewritten[point.id] = edited

            if !point.state.isEmpty && edited.state.isEmpty {
                emptied.insert(point.id)
            }
        }

        // 2. The head is a cursor.
        // An empty head means "no current state" and is kept.
        // Other points emptied by this operation are removed.
        var survivors: Set<HistoryPointID> = Set(rewritten.keys)
        survivors.subtract(emptied)
        if let headID {
            survivors.insert(headID)
        }

        let removedPointIDs = self.points.filter {
            !survivors.contains($0.id)
        }.map(\.id)

        // 3. Repairing base references of surviving points.
        var newPoints: [HistoryPointID: HistoryPoint] = [:]
        for (pointID, point) in rewritten {
            guard survivors.contains(pointID) else { continue }

            let baseID = nearestBase(of: pointID, among: survivors)
            newPoints[pointID] = HistoryPoint(id: point.id,
                                              sequence: point.sequence,
                                              base: baseID,
                                              state: point.state)
        }

        self._points = newPoints
        self.removeRedoPoints(notIn: survivors)

        return removedPointIDs
    }

    /// Nearest point in the old base chain that is in `survivors`.
    private func nearestBase(of pointID: HistoryPointID,
                             among survivors: Set<HistoryPointID>) -> HistoryPointID?
    {
        guard let point = _points[pointID] else {
            preconditionFailure("Missing history point \(pointID)")
        }

        var baseID = point.base
        while let id = baseID {
            if survivors.contains(id) {
                return id
            }
            guard let base = _points[id] else {
                preconditionFailure("Missing base history point \(id)")
            }
            baseID = base.base
        }
        return nil
    }

}
