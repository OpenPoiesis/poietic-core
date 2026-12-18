//
//  HistoryTests.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 18/12/2026.
//
//  Plain History/HistoryPoint tests. History rewriting tests belong in their
//  own suite.
//

import Testing
@testable import PoieticCore

private let compositeA = CompositeID(1)
private let compositeB = CompositeID(2)
private let versionA1 = CompositeVersionID(101)
private let versionA2 = CompositeVersionID(102)
private let versionA3 = CompositeVersionID(103)
private let versionA4 = CompositeVersionID(104)
private let versionB1 = CompositeVersionID(201)

/// Build a linear base chain by recording successive points.
private func makeChain(_ states: [HistoryPoint.State]) -> (History, [HistoryPoint]) {
    let history = History()
    var points: [HistoryPoint] = []
    var baseID: HistoryPointID? = nil

    for (index, state) in states.enumerated() {
        let point = history.record(
            id: HistoryPointID(intValue: UInt64(1000 + index)),
            base: baseID,
            state: state
        )
        points.append(point)
        baseID = point.id
    }

    return (history, points)
}

@Suite struct HistoryPointTests {
    @Test func initialization() {
        let point = HistoryPoint(
            id: HistoryPointID(20),
            sequence: 3,
            base: HistoryPointID(10),
            state: [compositeA: versionA1]
        )

        #expect(point.base == 10)
        #expect(point.id == 20)
        #expect(point.sequence == 3)
        #expect(point.state == [compositeA: versionA1])
    }

    @Test func editedPreservesMetadata() {
        let original = HistoryPoint(
            id: HistoryPointID(20),
            sequence: 3,
            base: HistoryPointID(10),
            state: [compositeA: versionA1]
        )

        let edited = original.edited(replacing: [:], removing: [])

        #expect(edited.id == original.id)
        #expect(edited.base == original.base)
        #expect(edited.sequence == original.sequence)
        #expect(edited.state == original.state)
    }

    @Test func editedReplacingKeepsOtherEntries() {
        let original = HistoryPoint(
            id: HistoryPointID(20),
            sequence: 3,
            state: [compositeA: versionA1, compositeB: versionB1]
        )

        let edited = original.edited(
            replacing: [compositeA: versionA2],
            removing: []
        )

        #expect(edited.state == [compositeA: versionA2, compositeB: versionB1])
        #expect(edited.id == original.id)
        #expect(edited.sequence == original.sequence)
    }

    @Test func editedRemovingDropsEntry() {
        let original = HistoryPoint(
            id: HistoryPointID(20),
            sequence: 3,
            state: [compositeA: versionA1, compositeB: versionB1]
        )

        let edited = original.edited(
            replacing: [:],
            removing: [compositeB]
        )

        #expect(edited.state == [compositeA: versionA1])
        #expect(original.state == [compositeA: versionA1, compositeB: versionB1])
    }

    @Test func editedCanEmptyState() {
        let original = HistoryPoint(
            id: HistoryPointID(20),
            sequence: 3,
            base: HistoryPointID(10),
            state: [compositeA: versionA1]
        )

        let edited = original.edited(
            replacing: [:],
            removing: [compositeA]
        )

        #expect(edited.state.isEmpty)
    }
}

@Suite struct HistoryTests {
    @Test func empty() {
        let history = History()

        #expect(history.headID == nil)
        #expect(history.head == nil)
        #expect(history.points.isEmpty)
        #expect(history.undoPoints.isEmpty)
        #expect(history.redoPoints.isEmpty)
        #expect(!history.canUndo)
        #expect(!history.canRedo)
        #expect(!history.undo())
        #expect(!history.redo())
    }

    @Test func initializeWithPoints() {
        let first = HistoryPoint(id: HistoryPointID(1), sequence: 1, state: [compositeA: versionA1])
        let second = HistoryPoint(id: HistoryPointID(2), sequence: 2, base: first.id, state: [compositeA: versionA2])

        let history = History(points: [second, first], head: second.id)

        #expect(history.points.map(\.id) == [first.id, second.id])
        #expect(history.headID == second.id)
        #expect(history.head?.id == second.id)
        #expect(history.head?.state == [compositeA: versionA2])
        #expect(history.undoPoints == [first.id])
        #expect(history.canUndo)
        #expect(!history.canRedo)
        #expect(history.redoPoints.isEmpty)
    }

    @Test func initializeWithRedo() {
        let first = HistoryPoint(id: HistoryPointID(1), sequence: 1, state: [compositeA: versionA1])
        let second = HistoryPoint(id: HistoryPointID(2), sequence: 2, base: first.id, state: [compositeA: versionA2])

        let history = History(points: [first, second], redo: [second.id], head: first.id)

        #expect(history.headID == first.id)
        #expect(history.redoPoints == [second.id])
        #expect(history.canRedo)
        #expect(!history.canUndo)
    }

    @Test func recordCreatesSequenceHeadAndBase() {
        let history = History()

        let first = history.record(
            id: HistoryPointID(100),
            base: nil,
            state: [compositeA: versionA1]
        )
        #expect(first.sequence == 1)
        #expect(first.base == nil)
        #expect(history.headID == first.id)
        #expect(history.points.map(\.id) == [first.id])

        let second = history.record(
            id: HistoryPointID(101),
            base: first.id,
            state: [compositeA: versionA2]
        )
        #expect(second.sequence == 2)
        #expect(second.base == first.id)
        #expect(history.headID == second.id)
        #expect(history.points.map(\.id) == [first.id, second.id])
    }

    @Test func recordClearsRedo() {
        let first = HistoryPoint(id: HistoryPointID(1), sequence: 1, state: [compositeA: versionA1])
        let second = HistoryPoint(id: HistoryPointID(2), sequence: 2, base: first.id, state: [compositeA: versionA2])
        let third = HistoryPoint(id: HistoryPointID(3), sequence: 3, base: second.id, state: [compositeA: versionA3])

        let history = History(points: [first, second, third], redo: [third.id], head: second.id)
        #expect(history.canRedo)

        let fourth = history.record(
            id: HistoryPointID(4),
            base: second.id,
            state: [compositeA: versionA4]
        )

        #expect(history.redoPoints.isEmpty)
        #expect(!history.canRedo)
        #expect(history.headID == fourth.id)
        #expect(history.points.count == 4)
    }

    @Test func recordContinuesSequenceAfterLoading() {
        let first = HistoryPoint(id: HistoryPointID(1), sequence: 5, state: [compositeA: versionA1])
        let history = History(points: [first], head: first.id)

        let second = history.record(
            id: HistoryPointID(2),
            base: first.id,
            state: [compositeA: versionA2]
        )

        #expect(second.sequence == 6)
    }

    @Test func pointsAreOrderedBySequence() {
        let first = HistoryPoint(id: HistoryPointID(1), sequence: 20, state: [compositeA: versionA1])
        let second = HistoryPoint(id: HistoryPointID(2), sequence: 10, state: [compositeA: versionA2])
        let third = HistoryPoint(id: HistoryPointID(3), sequence: 30, state: [compositeA: versionA3])

        let history = History(points: [first, second, third], head: first.id)

        #expect(history.points.map(\.id) == [second.id, first.id, third.id])
    }

    @Test func ancestorsAndUndoPoints() {
        let (history, points) = makeChain([
            [compositeA: versionA1],
            [compositeA: versionA2],
            [compositeA: versionA3],
        ])

        #expect(history.ancestors(from: points[2].id).map(\.id) == [points[1].id, points[0].id])
        #expect(history.undoPoints == [points[1].id, points[0].id])
        #expect(history.ancestors(from: points[0].id).isEmpty)
    }

    @Test func undoMovesHeadOneStep() {
        let (history, points) = makeChain([
            [compositeA: versionA1],
            [compositeA: versionA2],
            [compositeA: versionA3],
        ])

        #expect(history.undo())
        #expect(history.headID == points[1].id)
        #expect(history.redoPoints == [points[2].id])
        #expect(history.canUndo)
        #expect(history.canRedo)
    }

    @Test func undoToTargetBuildsRedoStack() {
        let (history, points) = makeChain([
            [compositeA: versionA1],
            [compositeA: versionA2],
            [compositeA: versionA3],
            [compositeA: versionA4],
        ])

        #expect(history.undo(to: points[1].id))
        #expect(history.headID == points[1].id)
        #expect(history.redoPoints == [points[2].id, points[3].id])

        #expect(history.undo(to: points[0].id))
        #expect(history.headID == points[0].id)
        #expect(history.redoPoints == [points[1].id, points[2].id, points[3].id])
    }

    @Test func undoToDistantTargetOrdersRedoStack() {
        let (history, points) = makeChain([
            [compositeA: versionA1],
            [compositeA: versionA2],
            [compositeA: versionA3],
            [compositeA: versionA4],
        ])

        #expect(history.undo(to: points[0].id))
        #expect(history.headID == points[0].id)
        #expect(history.redoPoints == [points[1].id, points[2].id, points[3].id])

        #expect(history.redo())
        #expect(history.headID == points[1].id)
        #expect(history.redoPoints == [points[2].id, points[3].id])

        #expect(history.redo(to: points[3].id))
        #expect(history.headID == points[3].id)
        #expect(history.redoPoints.isEmpty)
    }

    @Test func redoMovesHeadOneStep() {
        let first = HistoryPoint(id: HistoryPointID(1), sequence: 1, state: [compositeA: versionA1])
        let second = HistoryPoint(id: HistoryPointID(2), sequence: 2, base: first.id, state: [compositeA: versionA2])
        let third = HistoryPoint(id: HistoryPointID(3), sequence: 3, base: second.id, state: [compositeA: versionA3])

        let history = History(
            points: [first, second, third],
            redo: [second.id, third.id],
            head: first.id
        )

        #expect(history.redo())
        #expect(history.headID == second.id)
        #expect(history.redoPoints == [third.id])
        #expect(history.canRedo)

        #expect(history.redo())
        #expect(history.headID == third.id)
        #expect(history.redoPoints.isEmpty)
        #expect(!history.canRedo)
        #expect(!history.redo())
    }

    @Test func redoToTargetSkipsIntermediatePoints() {
        let first = HistoryPoint(id: HistoryPointID(1), sequence: 1, state: [compositeA: versionA1])
        let second = HistoryPoint(id: HistoryPointID(2), sequence: 2, base: first.id, state: [compositeA: versionA2])
        let third = HistoryPoint(id: HistoryPointID(3), sequence: 3, base: second.id, state: [compositeA: versionA3])
        let fourth = HistoryPoint(id: HistoryPointID(4), sequence: 4, base: third.id, state: [compositeA: versionA4])

        let history = History(
            points: [first, second, third, fourth],
            redo: [second.id, third.id, fourth.id],
            head: first.id
        )

        #expect(history.redo(to: third.id))
        #expect(history.headID == third.id)
        #expect(history.redoPoints == [fourth.id])

        #expect(history.redo(to: fourth.id))
        #expect(history.headID == fourth.id)
        #expect(history.redoPoints.isEmpty)
    }

    @Test func nearestAncestorSkipsMissingAndExcluded() {
        let (history, points) = makeChain([
            [compositeA: versionA1],
            [compositeB: versionB1],
            [compositeA: versionA3],
            [compositeA: versionA4],
        ])

        #expect(history.nearestAncestor(
            from: points[3].id,
            with: compositeA,
            notIn: []
        )?.id == points[2].id)

        #expect(history.nearestAncestor(
            from: points[3].id,
            with: compositeA,
            notIn: [versionA4]
        )?.id == points[2].id)

        #expect(history.nearestAncestor(
            from: points[3].id,
            with: compositeA,
            notIn: [versionA4, versionA3]
        )?.id == points[0].id)

        #expect(history.nearestAncestor(
            from: points[3].id,
            with: compositeA,
            notIn: [versionA4, versionA3, versionA1]
        ) == nil)

        #expect(history.nearestAncestor(
            from: points[0].id,
            with: compositeA,
            notIn: []
        ) == nil)
    }

    @Test func sortedByBaseIsTopological() throws {
        let first = HistoryPoint(id: HistoryPointID(1), sequence: 1, state: [compositeA: versionA1])
        let second = HistoryPoint(id: HistoryPointID(2), sequence: 2, base: first.id, state: [compositeA: versionA2])
        let third = HistoryPoint(id: HistoryPointID(3), sequence: 3, base: first.id, state: [compositeA: versionA3])
        let fourth = HistoryPoint(id: HistoryPointID(4), sequence: 4, base: second.id, state: [compositeA: versionA4])

        let history = History(points: [first, second, third, fourth], head: fourth.id)
        let ordered = history.sortedByBase()

        #expect(Set(ordered.map(\.id)) == Set([first.id, second.id, third.id, fourth.id]))

        let firstIndex = try #require(ordered.firstIndex { $0.id == first.id })
        let secondIndex = try #require(ordered.firstIndex { $0.id == second.id })
        let thirdIndex = try #require(ordered.firstIndex { $0.id == third.id })
        let fourthIndex = try #require(ordered.firstIndex { $0.id == fourth.id })

        #expect(firstIndex < secondIndex)
        #expect(firstIndex < thirdIndex)
        #expect(secondIndex < fourthIndex)
    }
}
