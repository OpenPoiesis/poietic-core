//
//  History.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 15/12/2026.
//

public class HistoryPoint {
    // TODO: Consider renaming, not to conflict with top-level type Selection
    public typealias State = [CompositeID : CompositeVersionID]

    public let base: HistoryPoint?
    public let id: HistoryPointID
    public let sequence: Int
    public let state: State
    // TODO: Add (not now): let note: String? = nil

    public init(base: HistoryPoint? = nil,
                id: HistoryPointID,
                sequence: Int,
                state: State)
    {
        self.base = base
        self.id = id
        self.sequence = sequence
        self.state = state
    }
}

class History {
    // TODO: Alternative names: cursor, position
    var _sequence: Int = 1
    var head: HistoryPoint?
    var _points: [HistoryPointID:HistoryPoint]
    var points: [HistoryPoint] { _points.values.sorted { (lhs, rhs) in lhs.sequence < rhs.sequence } }
    var redoPoints: [HistoryPoint]
    
    public init(points: [HistoryPoint] = [], redo: [HistoryPointID] = [], head: HistoryPointID? = nil) {
        var maxSequence = 0
        
        // TODO: Check for cycles and duplicities in the chain
        var _points: [HistoryPointID:HistoryPoint] = [:]
        for point in points {
            precondition(_points[point.id] == nil, "Duplicate history point ID \(point.id)")
            _points[point.id] = point
            maxSequence = max(maxSequence, point.sequence)
        }
        for point in points {
            guard let base = point.base else { continue }
            precondition(_points[base.id] != nil, "Missing history point ID \(point.id)")
        }

        if let head {
            guard let point = _points[head] else {
                preconditionFailure("No head history point \(head)")
            }
            self.head = point
        }
        else {
            self.head = nil
        }

        var redoPoints: [HistoryPoint] = []
        for id in redo {
            guard let point = _points[id] else {
                preconditionFailure("No history point \(id)")
            }
            redoPoints.append(point)
        }

        self._sequence = maxSequence + 1
        self._points = _points
        self.redoPoints = redoPoints
    }
    func record(id pointID: HistoryPointID, base: HistoryPoint?, state: HistoryPoint.State) -> HistoryPoint {
        precondition(_points[pointID] == nil)
        if let base {
            precondition(_points[base.id] != nil)
        }

        let point = HistoryPoint(
                base: base,
                id: pointID,
                sequence: nextSequence(),
                state: state)

        _points[point.id] = point
        head = point
        redoPoints.removeAll()

        return point
    }
    
    func nextSequence() -> Int {
        let seq = _sequence
        _sequence += 1
        return seq
    }
    
    /// List of undo-able time points.
    ///
    /// - SeeAlso: ``redoList``, ``undo(to:)``, ``redo(to:)``
    ///
    public var undoPoints: [HistoryPoint] {
        guard var head else { return [] }
        var list: [HistoryPoint] = []
        while let point = head.base {
            list.append(point)
            head = point
        }
        return list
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
            var redoList: [HistoryPoint] = []
            var newHead: HistoryPoint? = nil
            for point in undoPoints {
                if point.id == newHeadID {
                    newHead = point
                    break
                }
                redoList.append(point)
            }
            
            guard let newHead else {
                preconditionFailure("Trying to undo to point \(newHeadID) not in undoable history")
            }
            self.head = newHead
            self.redoPoints = redoList + self.redoPoints
            return true
        }
        else if let head = self.head, let previous = head.base {
            self.head = previous
            self.redoPoints.insert(previous, at: 0)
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
            guard let newHead = self._points[newHeadID] else {
                preconditionFailure("Unknown history point ID \(newHeadID)")
            }
            guard let index = redoPoints.firstIndex(where: {$0.id == newHeadID}) else {
                preconditionFailure("Trying to redo to point ID \(newHeadID) not in redoable history")
            }
            
            self.redoPoints.removeSubrange(0...index)
            
            self.head = newHead
            return true
        }
        else if !self.redoPoints.isEmpty {
            self.head = self.redoPoints.removeFirst()
            return true
        }
        else {
            return false
        }
    }

}
