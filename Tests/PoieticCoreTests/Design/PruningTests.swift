//
//  PruningTests.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 18/12/2026.
//

import Testing
@testable import PoieticCore


@Suite struct PruningTests {
    
    let design: Design
    
    init() throws {
        self.design = Design(metamodel: TestDomain.TestMetamodel)
    }
    // MARK: - Utility
    @discardableResult
    func createAndCommitEmpty() throws -> CompositeVersion {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        try design.commit(transaction)
        return try #require(design.compositeVersion(draft.id))
    }

    @discardableResult
    func createAndCommitMain() throws -> CompositeVersion {
        let transaction = design.beginTransaction()
        let draft = transaction.deriveMainVersion()
        try design.commit(transaction)
        return try #require(design.compositeVersion(draft.id))
    }

    @discardableResult
    func makeMainHistory(_ count: Int) throws -> [CompositeVersion] {
        precondition(count > 0)
        let first = try createAndCommitEmpty()
        design.setMain(composite: first.compositeID)
        
        var versions = [first]
        for _ in 1..<count {
            versions.append(try createAndCommitMain())
        }
        return versions
    }

    // MARK: - Tests

    @Test func pruneRemovesOnlySelectedVersions() throws {
        let versions = try makeMainHistory(3)
        let mainID = try #require(design.mainCompositeID)
        let pruned = versions[1]

        design.prune(mainID, versions: [pruned.id])

        #expect(!design.contains(compositeVersion: pruned.id))
        #expect(design.contains(compositeVersion: versions[0].id))
        #expect(design.contains(compositeVersion: versions[2].id))
        #expect(design.contains(composite: mainID))
        #expect(design.mainCompositeID == mainID)
        #expect(design.roots["main"]?.compositeID == mainID)
        #expect(design.currentVersionID == versions[2].id)
        #expect(design._history.points.allSatisfy {
            $0.state[mainID] != pruned.id
        })
    }

    @Test func pruneCurrentVersionRewritesHeadSelection() throws {
        let versions = try makeMainHistory(3)
        let mainID = try #require(design.mainCompositeID)

        design.prune(mainID, versions: [versions[2].id])

        #expect(design.contains(composite: mainID))
        #expect(design.currentVersionID == versions[1].id)
        #expect(design._history.head?.state[mainID] == versions[1].id)
        #expect(design._history.points.allSatisfy {
            $0.state[mainID] != versions[2].id
        })
    }

    @Test func pruneAllVersionsRemovesCompositeAndRoot() throws {
        let versions = try makeMainHistory(2)
        let mainID = try #require(design.mainCompositeID)

        design.prune(mainID, versions: versions.map(\.id))

        #expect(!design.contains(composite: mainID))
        #expect(design.compositeVersions(of: mainID).isEmpty)
        #expect(design.mainCompositeID == nil)
        #expect(design.roots.isEmpty)
        #expect(design.currentVersionID == nil)
        #expect(design._history.points.count == 1)
        #expect(design._history.head?.state.isEmpty == true)
    }

    @Test func pruneKeepingRemovesOtherVersionsAndReportsThem() throws {
        let versions = try makeMainHistory(3)
        let mainID = try #require(design.mainCompositeID)

        let removed = design.prune(mainID, keeping: versions[2].id)

        #expect(Set(removed) == Set([versions[0].id, versions[1].id]))
        
        #expect(design.contains(compositeVersion: versions[2].id))
        #expect(!design.contains(compositeVersion: versions[0].id))
        #expect(!design.contains(compositeVersion: versions[1].id))
        
        #expect(design.compositeVersions(of: mainID).map(\.id) == [versions[2].id])
        #expect(design.currentVersionID == versions[2].id)
        #expect(design.roots["main"]?.compositeID == mainID)
    }

    @Test func pruneKeepingOldVersionMakesItCurrent() throws {
        let versions = try makeMainHistory(3)
        let mainID = try #require(design.mainCompositeID)

        let removed = design.prune(mainID, keeping: versions[0].id)

        #expect(Set(removed) == Set([versions[1].id, versions[2].id]))
        #expect(design.currentVersionID == versions[0].id)
        #expect(design.compositeVersions(of: mainID).map(\.id) == [versions[0].id])
    }

    @Test func pruneContentOnlyVersionLeavesHistoryUnchanged() throws {
        let first = try self.createAndCommitEmpty()
        let headID = design._history.headID
        let historyStates = design._history.points.map(\.state)

        let transaction = design.beginTransaction()
        let draft = transaction.create(deriving: first.id)
        try design.commit(transaction, appendHistory: false)
        let unselected = try #require(design.compositeVersion(draft.id))

        #expect(design._history.headID == headID)
        #expect(design._history.points.map(\.state) == historyStates)

        design.prune(first.compositeID, versions: [unselected.id])

        #expect(!design.contains(compositeVersion: unselected.id))
        #expect(design.contains(compositeVersion: first.id))
        #expect(design._history.headID == headID)
        #expect(design._history.points.map(\.state) == historyStates)
    }

    @Test func pruneAffectsOnlySelectedComposite() throws {
        let first = try self.createAndCommitEmpty()

        let otherID = CompositeID(500)
        let otherVersionID = CompositeVersionID(600)

        let transaction = design.beginTransaction()
        let draft = transaction.createComposite(requiredCompositeID: otherID,
                                                requiredVersionID: otherVersionID)
        try design.commit(transaction)
        let other = try #require(design.compositeVersion(draft.id))

        let second = try createAndCommitEmpty()

        design.prune(first.compositeID, versions: [first.id])

        #expect(!design.contains(compositeVersion: first.id))
        #expect(design.contains(compositeVersion: second.id))
        #expect(design.contains(compositeVersion: other.id))
        #expect(design.contains(composite: otherID))
        #expect(design._history.head?.state[otherID] == other.id)
        #expect(design._history.points.allSatisfy {
            $0.state[first.compositeID] != first.id
        })
    }

    @Test func removeCompositeRemovesVersionsHistoryAndRoot() throws {
        try makeMainHistory(2)
        let mainID = try #require(design.mainCompositeID)

        design.removeComposite(mainID)

        #expect(!design.contains(composite: mainID))
        #expect(design.compositeVersions(of: mainID).isEmpty)
        #expect(design.mainCompositeID == nil)
        #expect(design.roots.isEmpty)
        #expect(design.currentVersionID == nil)
        #expect(design._history.points.allSatisfy {
            $0.state[mainID] == nil
        })
    }

    @Test func pruneWithEmptyVersionListIsNoOp() throws {
        let versions = try makeMainHistory(2)
        let mainID = try #require(design.mainCompositeID)
        let headID = design._history.headID

        design.prune(mainID, versions: [])

        #expect(design.compositeVersions(of: mainID).count == 2)
        #expect(design.currentVersionID == versions[1].id)
        #expect(design._history.headID == headID)
        #expect(design.mainCompositeID == mainID)
    }
}
