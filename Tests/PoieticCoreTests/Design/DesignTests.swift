//
//  DesignTests.swift
//  
//
//  Created by Stefan Urbanek on 06/06/2023.
//

import Testing
@testable import PoieticCore

@Suite struct DesignTests {
    let metamodel: Metamodel
    let design: Design

    init() throws {
        self.metamodel = TestDomain.TestMetamodel
        self.design = Design(metamodel: self.metamodel)
    }

    @discardableResult
    func createEmptyComposite() throws -> CompositeVersion {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        try design.commit(transaction)
        return try #require(design.compositeVersion(draft.id))
    }

    // MARK: - Design lifecycle

    @Test func emptyDesign() throws {
        #expect(design.isEmpty)
        #expect(design.composites.isEmpty)
        #expect(design.compositeVersions.isEmpty)
        #expect(design.objectVersions.isEmpty)
        #expect(design.roots.isEmpty)
        #expect(design.mainCompositeID == nil)
        #expect(design.currentVersionID == nil)
        #expect(design.currentVersion == nil)
        #expect(!design.canUndo)
        #expect(!design.canRedo)
        #expect(!design.transactionPending)
        #expect(design._history.headID == nil)
        #expect(design._history.points.isEmpty)
    }

    @Test func createVersionOfExistingComposite() throws {
        let first = try self.createEmptyComposite()

        let transaction = design.beginTransaction()
        let draft = transaction.create(versionOf: first.compositeID)
        try design.commit(transaction)
        let second = try #require(design.compositeVersion(draft.id))

        #expect(second.compositeID == first.compositeID)
        #expect(design.composites.count == 1)
        let versions = design.compositeVersions(of: first.compositeID).map(\.id)
        #expect(versions == [first.id, second.id])
    }

    // MARK: - Transactions and commit

    @Test func commitContent() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let a = draft.create(TestDomain.Types.TestUnstructured)
        let b = draft.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction)

        let version = try #require(design.compositeVersion(draft.id))
        #expect(version.id == draft.id)
        #expect(version.compositeID == draft.compositeID)
        #expect(version.contains(a.objectID))
        #expect(version.contains(b.objectID))
        #expect(design.objectVersion(a.versionID) != nil)
        #expect(design.objectVersion(b.versionID) != nil)
    }

    @Test func commitContentOnly() throws {
        let first = try self.createEmptyComposite()
        let headID = design._history.headID

        let transaction = design.beginTransaction()
        let draft = transaction.create(versionOf: first.compositeID)
        let object = draft.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction, appendHistory: false)
        let second = try #require(design.compositeVersion(draft.id))

        #expect(design.contains(compositeVersion: second.id))
        #expect(design.objectVersion(object.versionID) != nil)
        #expect(design._history.headID == headID)
        #expect(design._history.points.count == 1)
        #expect(design.compositeVersions(of: first.compositeID).map(\.id) == [first.id, second.id])
    }

    @Test func commitRecordsHistoryPoint() throws {
        let first = try self.createEmptyComposite()
        let oldHeadID = design._history.headID

        let transaction = design.beginTransaction()
        let draft = transaction.create(versionOf: first.compositeID)
        try design.commit(transaction)

        let newHead = try #require(design._history.head)
        #expect(newHead.id != oldHeadID)
        #expect(newHead.base == oldHeadID)
        #expect(newHead.state[draft.compositeID] == draft.id)
        #expect(design._history.points.count == 2)
    }

    @Test func transactionStateLifecycle() throws {
        #expect(!design.transactionPending)

        let transaction = design.beginTransaction()
        #expect(design.transactionPending)
        #expect(transaction.state == .open)
        _ = transaction.createComposite()
        try design.commit(transaction)
        #expect(transaction.state == .accepted)
        #expect(!design.transactionPending)

        let aborted = design.beginTransaction()
        #expect(design.transactionPending)
        design.abortTransaction(aborted)
        #expect(aborted.state == .discarded)
        #expect(!design.transactionPending)
    }

    @Test func abortTransaction() throws {
        let first = try self.createEmptyComposite()
        design.setMain(composite: first.compositeID)
        let headID = design._history.headID

        let transaction = design.beginTransaction()
        let draft = transaction.createComposite(requiredCompositeID: CompositeID(500),
                                               requiredVersionID: CompositeVersionID(501))
        _ = draft.create(TestDomain.Types.TestUnstructured)
        design.abortTransaction(transaction)

        #expect(transaction.state == .discarded)
        #expect(!design.transactionPending)
        #expect(!design.contains(composite: CompositeID(500)))
        #expect(!design.contains(compositeVersion: CompositeVersionID(501)))
        #expect(design.composites.count == 1)
        #expect(design.compositeVersions.count == 1)
        #expect(design.objectVersions.isEmpty)
        #expect(design._history.headID == headID)
        #expect(design.objectVersions.isEmpty)
        #expect(design.mainCompositeID == first.compositeID)
        #expect(design.currentVersionID == first.id)
    }

    @Test func commitUseReservations() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite(requiredVersionID: CompositeVersionID(1000))
        draft.create(TestDomain.Types.TestUnstructured, objectID: ObjectID(10), versionID: ObjectVersionID(20))
        try design.commit(transaction)
        #expect(design.identityManager.isUsed(ObjectID(10)))
        #expect(design.identityManager.isUsed(ObjectVersionID(20)))
        #expect(design.identityManager.isUsed(ObjectID(1000)))
        #expect(design.identityManager.reserved.count == 0)
    }

    @Test func constraintViolationCommit() throws {
        let constraint = Constraint(name: "test",
                                    match: .any,
                                    requirement: RejectAll())
        let metamodel = Metamodel(merging: TestDomain.NameTestMetamodel, Metamodel(constraints: [constraint]))
        let design = Design(metamodel: metamodel)
        
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let a = draft.createNode(TestDomain.Types.TestNode)
        let b = draft.createNode(TestDomain.Types.TestNode)
        
        #expect {
            try design.commit(transaction)
        } throws: {
            let error = try #require($0 as? CommitError)
            let validation = try #require(error.validation[draft.id])
            guard case .constraintViolation(let violation) = validation else {
                return false
            }
            return violation.objects.count == 2
            && violation.objects.contains(a.objectID)
            && violation.objects.contains(b.objectID)
        }
    }

    // MARK: - Main (Root)
    @Test func noImplicitMainAssignment() throws {
        #expect(design.mainCompositeID == nil)
        #expect(design.roots["main"] == nil)

        let transaction = design.beginTransaction()
        let _ = transaction.createComposite()
        try design.commit(transaction)

        #expect(design.mainCompositeID == nil)
        #expect(design.roots["main"] == nil)
        #expect(design.currentVersion == nil)
        #expect(design.currentVersionID == nil)
    }
    
    @Test func setMain() throws {
        let main = try self.createEmptyComposite()
        design.setMain(composite: main.compositeID)
        
        #expect(design.mainCompositeID == main.compositeID)
        #expect(design.roots["main"]?.compositeID == main.compositeID)
        #expect(design.currentVersion?.id == main.id)
        #expect(design.currentVersionID == main.id)
    }

    @Test func deriveMain() throws {
        let main = try self.createEmptyComposite()
        design.setMain(composite: main.compositeID)
        
        let transaction = design.beginTransaction()
        let version = transaction.deriveMainVersion()
        #expect(version.compositeID == main.compositeID)
        #expect(version.id != main.id)
        try design.commit(transaction)

        #expect(design.mainCompositeID == main.compositeID)
        #expect(design.currentVersionID == version.id)
    }

    @Test func additionalCompositeDoesNotReplaceMain() throws {
        let main = try self.createEmptyComposite()
        design.setMain(composite: main.compositeID)
        
        // This is a regression test
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        try design.commit(transaction)
        #expect(draft.compositeID != main.compositeID)
        #expect(draft.id != main.id)

        #expect(design.mainCompositeID == main.compositeID)
        #expect(design.roots["main"]?.compositeID == main.compositeID)
    }
    
    @Test func removeMainComposite() throws {
        // NOTE: Change this test to removeRoot once we have roots
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        try design.commit(transaction)
        design.setMain(composite: draft.compositeID)

        #expect(design.mainCompositeID == draft.compositeID)
        design.removeComposite(draft.compositeID)
        #expect(design.mainCompositeID == nil)
        #expect(design.currentVersion == nil)
        #expect(design.currentVersionID == nil)
    }

    // MARK: - Content and object lifecycle

    @Test func removeObject() throws {
        let transaction = design.beginTransaction()
        let originalDraft = transaction.createComposite()
        
        let a = originalDraft.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction)
                
        let transaction2 = design.beginTransaction()
        let removalDraft = transaction2.create(deriving: originalDraft.id)

        #expect(removalDraft.contains(a.objectID))
        
        removalDraft.removeCascading(a.objectID)
        #expect(removalDraft.hasChanges)
        #expect(!removalDraft.contains(a.objectID))
        
        try design.commit(transaction2)

        let removalVersion = try #require(design.compositeVersion(removalDraft.id))
        #expect(removalVersion.id == removalDraft.id)
        #expect(!removalVersion.contains(a.objectID))
        #expect(design.objectVersion(a.versionID) != nil)
        
        let originalVersion = try #require(design.compositeVersion(originalDraft.id))
        #expect(originalVersion.contains(a.objectID))
    }

    @Test func iterateAllDesignSnapshots() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let a = draft.create(TestDomain.Types.TestUnstructured)
        let b = draft.create(TestDomain.Types.TestUnstructured)

        try design.commit(transaction)
        #expect(design.contains(objectVersion: a.versionID))
        #expect(design.contains(objectVersion: b.versionID))
        
        let snapshots: [ObjectVersion] = Array(design.objectVersions)
        #expect(snapshots.count == 2)
    }

    // MARK: - Object name queries

    @Test func namedExactBeforeNormalized() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        draft.create(TestDomain.Types.NamedNode, objectID: ObjectID(10), topology: .node, attributes: ["name": "long_name"])
        draft.create(TestDomain.Types.NamedNode, objectID: ObjectID(20), topology: .node, attributes: ["name": "Long Name"])

        try design.commit(transaction)
        let composite = try #require(design.compositeVersion(draft.id))

        let exact = try #require(composite.object(named: "Long Name"))
        #expect(exact.objectID == 20)

        let exact2 = try #require(composite.object(stringReference: "Long Name"))
        #expect(exact2.objectID == 20)
    }

    @Test func normalizedNameQuery() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        draft.create(TestDomain.Types.NamedNode, objectID: ObjectID(20), topology: .node, attributes: ["name": "Long Name"])

        try design.commit(transaction)
        let composite = try #require(design.compositeVersion(draft.id))

        #expect(composite.object(named: "Long Name")?.objectID == 20)
        #expect(composite.object(named: "long_name")?.objectID == 20)
        #expect(composite.object(named: "long name")?.objectID == 20)
        #expect(composite.object(named: "20") == nil)
    }

    @Test func namedReferenceQuery() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        draft.create(TestDomain.Types.NamedNode, objectID: ObjectID(20), topology: .node, attributes: ["name": "Long Name"])

        try design.commit(transaction)
        let composite = try #require(design.compositeVersion(draft.id))

        #expect(composite.object(stringReference: "Long Name")?.objectID == 20)
        #expect(composite.object(stringReference: "long_name")?.objectID == 20)
        #expect(composite.object(stringReference: "long name")?.objectID == 20)
        #expect(composite.object(stringReference: "20")?.objectID == 20)

        #expect(composite.object(stringReference: "30") == nil)
        #expect(composite.object(stringReference: "unknown") == nil)
    }

    // MARK: - Low-level content surgery (pending GC decision)

    @Test func removeVersion() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let a = draft.create(TestDomain.Types.TestUnstructured)
        
        try design.commit(transaction)
        
        #expect(design.objectVersion(a.versionID) != nil)
        
        design.removeCompositeVersion(draft.id)
        #expect(!design.contains(compositeVersion: draft.id))
        #expect(design.objectVersion(a.versionID) == nil)
    }

    @Test func removeVersionReleaseID() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite(requiredVersionID: CompositeVersionID(1000))
        draft.create(TestDomain.Types.TestUnstructured, objectID: ObjectID(10), versionID: ObjectVersionID(20))
        try design.commit(transaction)
        
        #expect(design.identityManager.isUsed(ObjectID(1000)))
        
        design.removeCompositeVersion(CompositeVersionID(1000))

        #expect(!design.identityManager.isUsed(ObjectID(10)))
        #expect(!design.identityManager.isUsed(ObjectID(20)))
        #expect(!design.identityManager.isUsed(ObjectID(1000)))
    }

    @Test func removeVersionRetainNeededIDs() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite(requiredVersionID: CompositeVersionID(1000))
        draft.create(TestDomain.Types.TestUnstructured, objectID: ObjectID(10), versionID: ObjectVersionID(20))
        try design.commit(transaction)
        
        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: draft.id, requiredID: CompositeVersionID(2000))
        let mut = draft2.mutate(ObjectID(10))
        mut["text"] = "text"
        try design.commit(transaction2)

        design.removeCompositeVersion(CompositeVersionID(1000))

        #expect(!design.identityManager.isUsed(ObjectID(20)))
        #expect(!design.identityManager.isUsed(ObjectID(1000)))
        
        #expect(design.identityManager.isUsed(ObjectID(10)))
        #expect(design.identityManager.isUsed(mut.versionID))
        #expect(design.identityManager.isUsed(ObjectID(2000)))

        design.removeCompositeVersion(CompositeVersionID(2000))
        
        #expect(!design.identityManager.isUsed(ObjectID(10)))
        #expect(!design.identityManager.isUsed(mut.versionID))
        #expect(!design.identityManager.isUsed(ObjectID(2000)))
    }

    @Test func refCountAndGarbageCollect() throws {
        let transaction = design.beginTransaction()
        let draft1 = transaction.createComposite()
        let a = draft1.create(TestDomain.Types.TestUnstructured)
        
        try design.commit(transaction)
        #expect(design.contains(objectVersion: a.versionID))
        #expect(design.referenceCount(a.versionID) == 1)
        
        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: draft1.id)
        try design.commit(transaction2)
        
        #expect(design.contains(objectVersion: a.versionID))
        #expect(design.referenceCount(a.versionID) == 2)

        design.removeCompositeVersion(draft1.id)
        design.removeCompositeVersion(draft2.id)

        #expect(!design.contains(objectVersion: a.versionID))
    }

    // MARK: - History integration

    @Test func undoRedoNoArgument() throws {
        #expect(!design.canUndo)
        #expect(!design.canRedo)
        #expect(!design.undo())
        #expect(!design.redo())
        let version = try self.createEmptyComposite()
        design.setMain(composite: version.compositeID)
        
        // Still can not undo, we have only one composite.
        #expect(!design.canUndo)
        #expect(!design.canRedo)
        #expect(!design.undo())
        #expect(!design.redo())
        
        try #require(design.currentVersionID != nil)
        
        let originalID = design.currentVersionID!
        let transaction = design.beginTransaction()
        let currentVersion = try #require(design.currentVersion)
        _ = transaction.create(deriving: currentVersion.id)
        try design.commit(transaction)
        
        #expect(design.canUndo)
        #expect(!design.canRedo)
        
        #expect(design.undo())
        #expect(!design.undo())
        
        #expect(design.currentVersionID == originalID)
        
        #expect(!design.canUndo)
        #expect(design.canRedo)
        
        #expect(design.redo())
        #expect(!design.redo())
        
        #expect(design.canUndo)
        #expect(!design.canRedo)
    }
}
