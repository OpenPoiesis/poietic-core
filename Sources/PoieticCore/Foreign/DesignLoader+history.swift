//
//  DesignLoader+history.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 16/12/2026.
//

extension DesignLoader {
    struct ResolvedHistoryPoint {
        let raw: RawHistoryPoint
        let index: Int
        let id: HistoryPointID
        let sequence: Int
        
    }
    internal func resolveHistory(rawDesign: RawDesign,
                                 identities: IdentityResolution)
    throws (DesignLoaderError) -> History
    {
        guard let raw = rawDesign.history else { return History() }
        
        let rawPoints = raw.points
        precondition(rawPoints.count == identities.historyPointIDs.count)

        // 1. Resolve point IDs and sequences, then order by sequence.
        var resolved: [ResolvedHistoryPoint] = []
        var usedSequences: Set<Int> = []
        
        let maxSequence = rawPoints.compactMap(\.sequence).max() ?? 0
        var nextSequence = maxSequence + 1

        for (index, rawPoint) in rawPoints.enumerated() {
            let id: HistoryPointID = identities.historyPointIDs[index]
            
            let sequence: Int
            if let given = rawPoint.sequence {
                guard usedSequences.insert(given).inserted else {
                    throw .item(.history, index, .duplicateSequence(given))
                }
                sequence = given
            }
            else {
                while usedSequences.contains(nextSequence) { nextSequence += 1 }
                sequence = nextSequence
                usedSequences.insert(sequence)
                nextSequence += 1
            }
            let resolvedPoint = ResolvedHistoryPoint(
                raw: rawPoint,
                index: index,
                id: id,
                sequence: sequence)
            resolved.append(resolvedPoint)
        }
        resolved.sort { $0.sequence < $1.sequence }

        // 2. Build points in sequence order, so a base is already constructed.
        var points: [HistoryPoint] = []
        var pointByID: [HistoryPointID: HistoryPoint] = [:]

        for seed in resolved {
            var state: HistoryPoint.State = [:]
            for rawVersionID in seed.raw.state {
                guard let versionID: CompositeVersionID = identities[rawVersionID],
                      let compositeID = identities.versionToCompositeMap[versionID]
                else {
                    throw .item(.history, seed.index, .unknownID(rawVersionID))
                }
                guard state[compositeID] == nil else {
                    throw .item(.history, seed.index, .duplicateCompositeSelection(rawVersionID))
                }
                state[compositeID] = versionID
            }

            let baseID: HistoryPointID?
            if let rawBaseID = seed.raw.base {
                guard let id = identities[rawBaseID],
                      identities.historyPointIDs.contains(id)
                else {
                    throw .item(.history, seed.index, .unknownBaseHistoryPoint(rawBaseID))
                }
                guard pointByID[id] != nil else {
                    throw .item(.history, seed.index, .baseHistoryPointNotEarlier(rawBaseID))
                }
                baseID = id
            }
            else {
                baseID = nil
            }

            let point = HistoryPoint(id: seed.id,
                                     sequence: seed.sequence,
                                     base: baseID,
                                     state: state)
            pointByID[seed.id] = point
            points.append(point)
        }

        // 3. Head and redo, resolved through the same identity map.
        let headID: HistoryPointID?
        if let rawHeadID = raw.head {
            guard let id = identities[rawHeadID],
                  pointByID[id] != nil
            else {
                throw .design(.unknownHistoryHead(rawHeadID))
            }
            headID = id
        }
        else {
            headID = nil
        }
        
        if !points.isEmpty && headID == nil {
            throw .design(.missingHistoryHead)
        }

        var redoIDs: [HistoryPointID] = []
        for rawID in raw.redo {
            guard let id = identities[rawID],
                  pointByID[id] != nil
            else {
                throw .design(.unknownRedoPoint(rawID))
            }
            redoIDs.append(id)
        }

        return History(points: points, redo: redoIDs, head: headID)
    }
}
