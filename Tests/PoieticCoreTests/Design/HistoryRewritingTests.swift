//
//  HistoryRewritingTests.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 18/12/2026.
//
//  Tests for History.rewrite(pruning:versions:).
//

import Testing
@testable import PoieticCore

private let compositeA = CompositeID(1)
private let compositeB = CompositeID(2)
private let versionA1 = CompositeVersionID(101)
private let versionA2 = CompositeVersionID(102)
private let versionA3 = CompositeVersionID(103)
private let versionA4 = CompositeVersionID(104)
private let versionAOther = CompositeVersionID(199)
private let versionB1 = CompositeVersionID(201)
private let versionB2 = CompositeVersionID(202)
private let versionB3 = CompositeVersionID(203)

/// Build a linear base chain by recording successive points.
private func makeRewriteChain(_ states: [HistoryPoint.State]) -> (History, [HistoryPoint]) {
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

@Suite struct HistoryRewritingTests {
    @Test func emptyAndUnselectedPruneAreNoOp() {
        let (history, points) = makeRewriteChain([
            [compositeA: versionA1],
            [compositeA: versionA2],
        ])
        let originalIDs = history.points.map(\.id)
        let originalStates = history.points.map(\.state)
        let originalBases = history.points.map(\.base)

        let removedFromEmpty = history.rewrite(pruning: compositeA, versions: [])
        #expect(removedFromEmpty.isEmpty)

        #expect(history.points.map(\.id) == originalIDs)
        #expect(history.points.map(\.state) == originalStates)
        #expect(history.points.map(\.base) == originalBases)
        #expect(history.headID == points[1].id)

        let removedFromUnselected = history.rewrite(pruning: compositeA,
                                                    versions: [versionAOther])
        #expect(removedFromUnselected.isEmpty)

        #expect(history.points.map(\.id) == originalIDs)
        #expect(history.points.map(\.state) == originalStates)
        #expect(history.points.map(\.base) == originalBases)
        #expect(history.headID == points[1].id)
    }

    @Test func rewritesSelectionToNearestSurvivingAncestor() {
        let (history, points) = makeRewriteChain([
            [compositeA: versionA1],
            [compositeA: versionA2],
            [compositeA: versionA3],
            [compositeA: versionA4],
        ])

        let removed = history.rewrite(pruning: compositeA, versions: [versionA2, versionA3])
        #expect(removed.isEmpty)

        #expect(history.points.map(\.id) == points.map(\.id))
        #expect(history.points.map(\.sequence) == points.map(\.sequence))
        #expect(history.points.map(\.base) == points.map(\.base))
        #expect(history.points.map(\.state) == [
            [compositeA: versionA1],
            [compositeA: versionA1],
            [compositeA: versionA1],
            [compositeA: versionA4],
        ])
        #expect(history.headID == points[3].id)
    }

    @Test func fallbackSkipsPointsWithoutSelection() {
        let (history, points) = makeRewriteChain([
            [compositeA: versionA1],
            [compositeB: versionB1],
            [compositeA: versionA3],
        ])

        let removed = history.rewrite(pruning: compositeA, versions: [versionA3])
        #expect(removed.isEmpty)

        #expect(history.points.map(\.id) == points.map(\.id))
        #expect(history.points.map(\.state) == [
            [compositeA: versionA1],
            [compositeB: versionB1],
            [compositeA: versionA1],
        ])
    }

    @Test func noFallbackRemovesEmptyPointsAndRepairsBases() {
        let (history, points) = makeRewriteChain([
            [compositeB: versionB1],
            [compositeA: versionA2],
            [compositeA: versionA3],
            [compositeB: versionB2],
        ])

        let removed = history.rewrite(pruning: compositeA, versions: [versionA2, versionA3])
        #expect(removed == [points[1].id, points[2].id])

        #expect(history.points.map(\.id) == [points[0].id, points[3].id])
        #expect(history.points[1].base == points[0].id)
        #expect(history.points[1].state == [compositeB: versionB2])
        #expect(history.headID == points[3].id)
    }

    @Test func emptiedHeadIsRetained() {
        let (history, points) = makeRewriteChain([
            [compositeB: versionB1],
            [compositeA: versionA2],
        ])

        let removed = history.rewrite(pruning: compositeA, versions: [versionA2])
        #expect(removed.isEmpty)

        #expect(history.points.map(\.id) == [points[0].id, points[1].id])
        #expect(history.headID == points[1].id)
        #expect(history.head?.state.isEmpty == true)
        #expect(history.points[1].base == points[0].id)
    }

    @Test func headSelectionUsesAncestorFallback() {
        let (history, points) = makeRewriteChain([
            [compositeA: versionA1],
            [compositeA: versionA2],
        ])

        let removed = history.rewrite(pruning: compositeA, versions: [versionA2])
        #expect(removed.isEmpty)

        #expect(history.headID == points[1].id)
        #expect(history.head?.state == [compositeA: versionA1])
    }

    @Test func preexistingEmptyPointIsRetainedAndBaseRepaired() {
        let (history, points) = makeRewriteChain([
            [compositeA: versionA1],
            [:],
            [compositeB: versionB1],
        ])

        let removed = history.rewrite(pruning: compositeA, versions: [versionA1])
        #expect(removed == [points[0].id])

        #expect(history.points.map(\.id) == [points[1].id, points[2].id])
        #expect(history.points[0].state.isEmpty)
        #expect(history.points[0].base == nil)
        #expect(history.points[1].base == points[1].id)
        #expect(history.headID == points[2].id)
    }

    @Test func otherCompositeEntryKeepsPointAlive() {
        let (history, points) = makeRewriteChain([
            [compositeA: versionA1, compositeB: versionB1],
        ])

        let removed = history.rewrite(pruning: compositeA, versions: [versionA1])
        #expect(removed.isEmpty)

        #expect(history.points.count == 1)
        #expect(history.points[0].state == [compositeB: versionB1])
        #expect(history.headID == points[0].id)
    }

    @Test func redoPointStateIsRewritten() {
        let first = HistoryPoint(
            id: HistoryPointID(1),
            sequence: 1,
            state: [compositeA: versionA1]
        )
        let second = HistoryPoint(
            id: HistoryPointID(2),
            sequence: 2,
            base: first.id,
            state: [compositeA: versionA2]
        )
        let history = History(points: [first, second], redo: [second.id], head: first.id)

        let removed = history.rewrite(pruning: compositeA, versions: [versionA2])
        #expect(removed.isEmpty)

        #expect(history.headID == first.id)
        #expect(history.redoPoints == [second.id])
        #expect(history.points.map(\.id) == [first.id, second.id])
        #expect(history.points[1].state == [compositeA: versionA1])
    }

    @Test func redoEntriesForRemovedPointsAreFiltered() {
        let first = HistoryPoint(
            id: HistoryPointID(1),
            sequence: 1,
            state: [compositeB: versionB1]
        )
        let second = HistoryPoint(
            id: HistoryPointID(2),
            sequence: 2,
            base: first.id,
            state: [compositeA: versionA2]
        )
        let third = HistoryPoint(
            id: HistoryPointID(3),
            sequence: 3,
            base: second.id,
            state: [compositeB: versionB2]
        )
        let fourth = HistoryPoint(
            id: HistoryPointID(4),
            sequence: 4,
            base: third.id,
            state: [compositeB: versionB3]
        )
        let history = History(
            points: [first, second, third, fourth],
            redo: [second.id, third.id, fourth.id],
            head: first.id
        )

        let removed = history.rewrite(pruning: compositeA, versions: [versionA2])
        #expect(removed == [second.id])

        #expect(history.points.map(\.id) == [first.id, third.id, fourth.id])
        #expect(history.headID == first.id)
        #expect(history.redoPoints == [third.id, fourth.id])
        #expect(history.points[1].base == first.id)
        #expect(history.points[2].base == third.id)
    }
}
