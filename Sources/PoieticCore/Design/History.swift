//
//  History.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 15/12/2026.
//

public class HistoryPoint {
    // TODO: Consider just a list of [CompositeVersionID]
    public typealias State = [CompositeID : CompositeVersionID]

    public let id: HistoryPointID
    public let sequence: Int
    public let base: HistoryPointID?
    public let state: State
    // TODO: Add (not now): let note: String? = nil

    public init(id: HistoryPointID,
                sequence: Int,
                base: HistoryPointID? = nil,
                state: State)
    {
        self.id = id
        self.sequence = sequence
        self.base = base
        self.state = state
    }

    public func contains(version versionID: CompositeVersionID) -> Bool {
        return state.values.contains(versionID)
    }
    public func contains(composite compositeID: CompositeID) -> Bool {
        return state[compositeID] != nil
    }

}

public struct HistoryView {
    private let history: History
    let design: Design
    
    internal init(history: History, in design: Design) {
        self.history = history
        self.design = design
    }
    
    public var headID: HistoryPointID? { history.headID }
    public var head: HistoryPoint? { history.head }
    public var points: [HistoryPoint] { history.points }
    public var redoPoints: [HistoryPointID] { history.redoPoints }
    public var undoPoints: [HistoryPointID] { history.undoPoints }
    public func firstUndoPoint(withVersion versionID: CompositeVersionID) -> HistoryPoint? {
        history.firstUndoPoint(withVersion: versionID)
    }
    public func firstRedoPoint(withVersion versionID: CompositeVersionID) -> HistoryPoint? {
        history.firstRedoPoint(withVersion: versionID)
    }
    
    /// - Returns: Finds a point by given ID or head if set.
    /// - Precondition: If the point ID is provided, the point must exist.
    func point(at pointID: HistoryPointID? = nil) -> HistoryPoint? {
        if let pointID {
            guard let existing = self.history._points[pointID] else {
                preconditionFailure("No history point \(pointID)")
            }
            return existing
        }
        else if let head = history.head {
            return head
        }
        else {
            return nil
        }
    }
    
    public func state(at pointID: HistoryPointID? = nil) -> [CompositeID:CompositeVersion] {
        guard let point = point(at: pointID) else { return [:] }

        var result: [CompositeID:CompositeVersion] = [:]

        for (compositeID, versionID) in point.state {
            guard let version = design.compositeVersion(versionID) else {
                preconditionFailure("No composite version \(versionID)")
            }
            result[compositeID] = version
        }
        return result
    }

    public func compositeSelection(at pointID: HistoryPointID? = nil) -> [Composite] {
        guard let point = point(at: pointID) else { return [] }

        var result: [Composite] = []

        for (compositeID) in point.state.keys {
            guard let composite = design.composite(compositeID) else {
                preconditionFailure("No composite version \(compositeID)")
            }
            result.append(composite)
        }
        return result
    }

}

public class History {
    var _sequence: Int = 1
    public private(set) var headID: HistoryPointID?
    public var head: HistoryPoint? {
        if let headID { return _points[headID] }
        else { return nil }
    }
    var _points: [HistoryPointID:HistoryPoint]
    var points: [HistoryPoint] { _points.values.sorted { (lhs, rhs) in lhs.sequence < rhs.sequence } }

    /// List of redo-able time points.
    ///
    /// - SeeAlso: ``undoPoints``, ``undo(to:)``, ``redo(to:)``
    ///
    public private(set) var redoPoints: [HistoryPointID]

    /// List of undo-able time points.
    ///
    /// - SeeAlso: ``redoPoints``, ``undo(to:)``, ``redo(to:)``
    ///
    public var undoPoints: [HistoryPointID] {
        guard let headID = self.headID else { return [] }
        return self.ancestorIDs(from: headID)
    }

    public init(points: [HistoryPoint] = [], redo: [HistoryPointID] = [], head: HistoryPointID? = nil) {
        var maxSequence = 0
        
        var _points: [HistoryPointID:HistoryPoint] = [:]
        for point in points {
            precondition(_points[point.id] == nil, "Duplicate history point ID \(point.id)")
            _points[point.id] = point
            maxSequence = max(maxSequence, point.sequence)
        }
        for point in points {
            guard let baseID = point.base else { continue }
            precondition(_points[baseID] != nil, "Missing history point ID \(point.id)")
        }
        for redoPointID in redo {
            precondition(_points[redoPointID] != nil)
        }

        if let head {
            guard let point = _points[head] else {
                preconditionFailure("No head history point \(head)")
            }
            self.headID = point.id
        }
        else {
            self.headID = nil
        }

        self._sequence = maxSequence + 1
        self._points = _points
        self.redoPoints = redo

        // Validate that the base relation is acyclic.
        _ = self.sortedByBase()
    }
    
    func ancestorIDs(from baseID: HistoryPointID) -> [HistoryPointID] {
        guard var current = _points[baseID] else {
            preconditionFailure("No history point \(baseID)")
        }
        var list: [HistoryPointID] = []
        while let id = current.base {
            guard let point = _points[id] else { fatalError("Invalid history point chain") }
            current = point
            list.append(id)
        }
        return list
    }
    func ancestors(from baseID: HistoryPointID) -> [HistoryPoint] {
        guard var current = _points[baseID] else {
            preconditionFailure("No history point \(baseID)")
        }
        var list: [HistoryPoint] = []
        while let id = current.base {
            guard let point = _points[id] else { fatalError("Invalid history point chain") }
            current = point
            list.append(point)
        }
        return list
    }

    func firstUndoPoint(withVersion versionID: CompositeVersionID) -> HistoryPoint? {
        guard let head else { return nil }
        
        let ancestors = self.ancestors(from: head.id)
        let first = ancestors.first { $0.contains(version: versionID) }
        return first
    }

    func firstRedoPoint(withVersion versionID: CompositeVersionID) -> HistoryPoint? {
        for id in self.redoPoints {
            guard let point = self._points[id] else {
                preconditionFailure("No history point \(id)")
            }
            if point.contains(version: versionID) {
                return point
            }
        }
        return nil
    }

    func record(id pointID: HistoryPointID, base baseID: HistoryPointID?, state: HistoryPoint.State) -> HistoryPoint {
        precondition(_points[pointID] == nil)

        if let baseID {
            precondition(_points[baseID] != nil)
            // Check for cycle
            precondition(!self.ancestorIDs(from: baseID).contains(pointID))
        }

        let point = HistoryPoint(
                id: pointID,
                sequence: nextSequence(),
                base: baseID,
                state: state)

        _points[point.id] = point
        headID = point.id
        redoPoints.removeAll()

        return point
    }
    
    func nextSequence() -> Int {
        let seq = _sequence
        _sequence += 1
        return seq
    }
    
    public var canUndo: Bool {
        if let head {
            return head.base != nil
        }
        else {
            return false
        }
    }
    public var canRedo: Bool {
        return !redoPoints.isEmpty
    }

    /// Remove redo entries that are not in the given set of surviving points.
    func removeRedoPoints(notIn survivors: Set<HistoryPointID>) {
        redoPoints.removeAll { !survivors.contains($0) }
    }

    /// Change the current version to `versionID` which is one of the previous
    /// versions in the undo history.
    ///
    /// It is up to the caller to verify whether the provided version ID is part
    /// of undoable history.
    ///
    /// - Returns: `true` if there was anything to undo, `false` if there was nothing to undo.
    /// - Precondition: `versionID` must exist in the undo history.
    /// - SeeAlso: ``redo(to:)``, ``canUndo``, ``canRedo``
    ///
    @discardableResult
    public func undo(to newHeadID: HistoryPointID? = nil) -> Bool {
        if let newHeadID {
            var redoList: [HistoryPointID] = []
            var newHead: HistoryPoint? = nil
            for pointID in undoPoints {
                if pointID == newHeadID {
                    newHead = _points[pointID]
                    break
                }
                redoList.append(pointID)
            }
            
            guard let newHead else {
                preconditionFailure("Trying to undo to point \(newHeadID) not in undoable history")
            }
            redoList.reverse()
            if let oldHeadID = self.headID {
                redoList.append(oldHeadID)
            }
            self.headID = newHead.id
            self.redoPoints = redoList + self.redoPoints
            return true
        }
        else if let head = self.head, let previous = head.base {
            self.headID = previous
            self.redoPoints.insert(head.id, at: 0)
            return true
        }
        else {
            return false
        }
    }
    
    /// Change the current version to `versionID` which is one of the previously
    /// undone versions.
    ///
    /// The redo history is emptied when a new version is derived from the current
    /// version.
    ///
    /// It is up to the caller to verify whether the provided version ID is part
    /// of redoable history, otherwise it is a programming error.
    ///
    /// - Returns: `true` if there was anything to redo, `false` if there was nothing to redo.
    /// - Precondition: `versionID` must exist in the redo history.
    /// - SeeAlso: ``undo(to:)``, ``canUndo``, ``canRedo``
    ///
    @discardableResult
    public func redo(to newHeadID: HistoryPointID? = nil) -> Bool {
        guard !self.redoPoints.isEmpty else { return false }
        
        if let newHeadID {
            precondition(_points[newHeadID] != nil, "Unknown history point ID \(newHeadID)")
            guard let index = redoPoints.firstIndex(of: newHeadID) else {
                preconditionFailure("Trying to redo to point ID \(newHeadID) not in redoable history")
            }
            
            self.redoPoints.removeSubrange(0...index)
            
            self.headID = newHeadID
            return true
        }
        else if !self.redoPoints.isEmpty {
            self.headID = self.redoPoints.removeFirst()
            return true
        }
        else {
            return false
        }
    }
    
    public func nearestAncestor(
        from pointID: HistoryPointID,
        with compositeID: CompositeID,
        notIn excludedVersions: [CompositeVersionID])
    -> HistoryPoint?
    {
        for point in self.ancestors(from: pointID) {
            guard let version = point.state[compositeID] else { continue }
            if !excludedVersions.contains(version) {
                return point
            }
        }
        
        return nil
    }
    
    /// History points ordered so that every point comes after its base.
    ///
    /// The returned order is a topological order of the base relation.
    ///
    /// - Precondition: every base refers to a point in this history and the base
    ///   relation is acyclic.
    ///
    func sortedByBase() -> [HistoryPoint] {
        let allPoints = points

        var derived: [HistoryPointID: [HistoryPoint]] = [:]
        for point in allPoints {
            guard let baseID = point.base else { continue }
            guard _points[baseID] != nil else {
                preconditionFailure(
                    "History point \(point.id) has a missing base \(baseID)")
            }
            derived[baseID, default: []].append(point)
        }

        var result: [HistoryPoint] = allPoints.filter { $0.base == nil }
        var index = 0

        while index < result.count {
            let point = result[index]
            index += 1
            result.append(contentsOf: derived[point.id, default: []])
        }

        if result.count != allPoints.count {
            let placed = Set(result.map(\.id))
            let stray = _points.keys.filter { !placed.contains($0) }
            preconditionFailure("Cycle in history. Stray points: \(stray)")
        }

        return result
    }
}

