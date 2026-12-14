//
//  DesignTests.swift
//  
//
//  Created by Stefan Urbanek on 06/06/2023.
//

import Testing
@testable import PoieticCore

// TODO: Test remove composite removed from undo/redo list

@Suite struct DesignTests {
    let metamodel: Metamodel
    let design: Design
    
    init() throws {
        self.metamodel = TestDomain.TestMetamodel
        self.design = Design(metamodel: self.metamodel)
    }
    
    @Test func empty() throws {
        #expect(design.isEmpty)
        #expect(design.currentVersionID == nil)
        #expect(!design.canUndo)
        #expect(!design.canRedo)
        #expect(design.undoList.isEmpty)
        #expect(design.redoList.isEmpty)
    }
    
    @Test func firstAndOnlyVersionNoHistory() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        
        try design.commit(transaction)
        
        #expect(transaction.state == .accepted)
        #expect(design.contains(compositeVersion: draft.id))
        #expect(design.currentVersionID == draft.id)
        #expect(!design.canUndo)
        #expect(!design.isEmpty)
        #expect(design.undoList.isEmpty)
        #expect(design.redoList.isEmpty)
    }
    
    @Test func simpleCommit() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let a = draft.create(TestDomain.Types.TestUnstructured)
        let b = draft.create(TestDomain.Types.TestUnstructured)
        
        #expect(design.versionHistory.count == 0)
        
        try design.commit(transaction)
        
        #expect(design.versionHistory == [draft.id])
        #expect(design.currentVersion?.id == draft.id)
        let currentVersion = try #require(design.currentVersion)
        #expect(currentVersion.contains(a.objectID))
        #expect(currentVersion.contains(b.objectID))
        
        #expect(design.objectVersion(a.versionID) != nil)
        #expect(design.objectVersion(b.versionID) != nil)
    }
    @Test func commitUseReservations() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite(requiredVersionID: CompositeVersionID(1000))
        draft.create(TestDomain.Types.TestUnstructured, objectID: ObjectID(10), versionID: ObjectVersionID(20))
        try design.commit(transaction)
        #expect(design.identityManager.isUsed(ObjectID(10)))
        #expect(design.identityManager.isUsed(ObjectVersionID(20)))
        #expect(design.identityManager.isUsed(ObjectID(1000)))
        #expect(design.identityManager.isUsed(design.mainCompositeID!))
        #expect(design.identityManager.reserved.count == 0)
    }
    @Test func abortTransaction() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let _ = draft.create(TestDomain.Types.TestUnstructured)
        
        design.abortTransaction(transaction)
        
        #expect(design.versionHistory.isEmpty)
        #expect(transaction.state == .discarded)
    }
    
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

    @Test func removeCurrentVersion() throws {
        let version1 = try design.commitEmptyVersion()
        let version2 = try design.commitEmptyVersion()

        #expect(design.currentVersionID == version2.id)
        #expect(design.undoList == [version1.id])

        design.removeCompositeVersion(version2.id)

        #expect(design.currentVersionID == version1.id)
        #expect(design.undoList == [])

        design.removeCompositeVersion(version1.id)

        #expect(design.currentVersionID == nil)
    }
    
    @Test func removeMainComposite() throws {
        // NOTE: Change this test to removeRoot once we have roots
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        try design.commit(transaction)

        #expect(design.mainCompositeID == draft.compositeID)
        design.removeComposite(draft.compositeID)
        #expect(design.mainCompositeID == nil)
    }

    @Test func removeObject() throws {
        let transaction = design.beginTransaction()
        let originalDraft = transaction.createComposite()
        
        let a = originalDraft.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction)
        
        let originalVersion = design.currentVersionID
        
        let transaction2 = design.beginTransaction()
        let removalDraft = transaction2.create(deriving: originalDraft.id)
        #expect(design.currentVersion!.contains(a.objectID))
        
        removalDraft.removeCascading(a.objectID)
        #expect(removalDraft.hasChanges)
        #expect(!removalDraft.contains(a.objectID))
        
        try design.commit(transaction2)
        #expect(design.currentVersion!.id == removalDraft.id)
        #expect(!design.currentVersion!.contains(a.objectID))
        
        #expect(design.objectVersion(a.versionID) != nil)
        
        let original2 = design.version(originalVersion!)!
        #expect(original2.contains(a.objectID))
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

    @Test func undo() throws {
        try design.commitEmptyVersion()
        let v0 = design.currentVersionID!
        
        let transaction = design.beginTransaction()
        let draft1 = transaction.create(deriving: design.currentVersion!.id)
        let a = draft1.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction)
        
        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: design.currentVersion!.id)
        let b = draft2.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction2)
        
        #expect(design.currentVersion!.contains(a.objectID))
        #expect(design.currentVersion!.contains(b.objectID))
        #expect(design.versionHistory == [v0, draft1.id, draft2.id])
        
        design.undo(to: draft1.id)
        
        #expect(design.currentVersionID == draft1.id)
        #expect(design.undoList == [v0])
        #expect(design.redoList == [draft2.id])
        
        design.undo(to: v0)
        
        #expect(design.currentVersionID == v0)
        #expect(design.undoList == [])
        #expect(design.redoList == [draft1.id, draft2.id])
        
        #expect(!design.currentVersion!.contains(a.objectID))
        #expect(!design.currentVersion!.contains(b.objectID))
    }
    
    @Test func redo() throws {
        try design.commitEmptyVersion()
        let v0 = design.currentVersionID!
        
        let transaction = design.beginTransaction()
        let draft1 = transaction.create(deriving: design.currentVersion!.id)
        let a = draft1.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction)
        
        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: design.currentVersion!.id)
        let b = draft2.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction2)
        
        design.undo(to: draft1.id)
        design.redo(to: draft2.id)
        
        #expect(design.currentVersion!.contains(a.objectID))
        #expect(design.currentVersion!.contains(b.objectID))
        
        #expect(design.currentVersionID == draft2.id)
        #expect(design.undoList == [v0, draft1.id])
        #expect(design.redoList == [])
        #expect(!design.canRedo)
        
        design.undo(to: v0)
        design.redo(to: draft2.id)
        
        #expect(design.currentVersionID == draft2.id)
        #expect(design.undoList == [v0, draft1.id])
        #expect(design.redoList == [])
        #expect(!design.canRedo)
        
        design.undo(to: v0)
        design.redo(to: draft1.id)
        
        #expect(design.currentVersionID == draft1.id)
        #expect(design.undoList == [v0])
        #expect(design.redoList == [draft2.id])
        #expect(design.canRedo)
        
        #expect(design.currentVersion!.contains(a.objectID))
        #expect(!design.currentVersion!.contains(b.objectID))
    }
    
    @Test func undoRedoNoArgument() throws {
        #expect(!design.canUndo)
        #expect(!design.canRedo)
        #expect(!design.undo())
        #expect(!design.redo())
        try design.commitEmptyVersion()
        
        // Still can not undo, we have only one composite.
        #expect(!design.canUndo)
        #expect(!design.canRedo)
        #expect(!design.undo())
        #expect(!design.redo())
        
        try #require(design.currentVersionID != nil)
        
        let originalID = design.currentVersionID!
        let transaction = design.beginTransaction()
        _ = transaction.create(deriving: design.currentVersion!.id)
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
    
    @Test func redoReset() throws {
        try design.commitEmptyVersion()
        let v0 = design.currentVersionID!
        
        let transaction = design.beginTransaction()
        let discardedDraft = transaction.create(deriving: design.currentVersion!.id)
        let discardedObject = discardedDraft.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction)
        
        design.undo(to: v0)
        
        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: design.currentVersion!.id)
        let b = draft2.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction2)
        
        #expect(!design.currentVersion!.contains(discardedObject.objectID))
        #expect(design.currentVersion!.contains(b.objectID))
        
        #expect(design.currentVersionID == draft2.id)
        #expect(design.versionHistory == [v0, draft2.id])
        #expect(design.undoList == [v0])
        #expect(design.redoList == [])
        #expect(!design.contains(compositeVersion: discardedDraft.id))
        #expect(design.objectVersion(discardedObject.versionID) == nil)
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
            let error = try #require($0 as? CompositeValidationError,
                                     "Error is not a CompositeValidationError")
            guard case .constraintViolation(let violation) = error else {
                return false
            }
            return violation.objects.count == 2
            && violation.objects.contains(a.objectID)
            && violation.objects.contains(b.objectID)
        }
    }
    
    @Test func removeVersionRemovesFromHistory() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        try design.commit(transaction)
        try design.commitEmptyVersion()
        try design.commitEmptyVersion()
        
        // Sanity first
        #expect(design.undoList.count == 2)
        #expect(design.undoList.contains(draft.id))
        
        design.removeCompositeVersion(draft.id)
        
        #expect(design.undoList.count == 1)
        #expect(!design.undoList.contains(draft.id))
    }
    
    // MARK: - Named Composite Versions
    
    @Test func commitNamedVersion() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        try design.commit(transaction, appendHistory: false)
        design.setName("app", for: draft.id)

        #expect(design.contains(compositeVersion: draft.id))
        #expect(!design.redoList.contains(draft.id))
        #expect(!design.undoList.contains(draft.id))
        #expect(design.namedCompositeVersion(name: "app")?.id == draft.id)
    }
    @Test func commitAndReplaceNamedVersion() throws {
        let transaction = design.beginTransaction()
        let oldDraft = transaction.createComposite()
        try design.commit(transaction, appendHistory: false)
        design.setName("app", for: oldDraft.id)

        let transaction2 = design.beginTransaction()
        let draft = transaction2.create(deriving: oldDraft.id)
        try design.commit(transaction2)
        design.prune(draft.compositeID, keeping: draft.id)
        design.setName("app", for: draft.id)

        #expect(!design.contains(compositeVersion: oldDraft.id))
        #expect(design.contains(compositeVersion: draft.id))
        #expect(design.namedCompositeVersion(name: "app")?.id == draft.id)
    }
    
    @Test func removeNamedVersion() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        try design.commit(transaction, appendHistory: false)
        design.setName("app", for: draft.id)

        design.removeCompositeVersion(draft.id)
        
        #expect(design.namedCompositeVersion(name: "app")?.id == nil)
    }

    // MARK: Name Query
    @Test func namedExactBeforeNormalized() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        draft.create(TestDomain.Types.NamedNode, objectID: ObjectID(10), topology: .node, attributes: ["name": "long_name"])
        draft.create(TestDomain.Types.NamedNode, objectID: ObjectID(20), topology: .node, attributes: ["name": "Long Name"])

        try design.commit(transaction)
        let composite = try #require(design.version(draft.id))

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
        let composite = try #require(design.version(draft.id))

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
        let composite = try #require(design.version(draft.id))

        #expect(composite.object(stringReference: "Long Name")?.objectID == 20)
        #expect(composite.object(stringReference: "long_name")?.objectID == 20)
        #expect(composite.object(stringReference: "long name")?.objectID == 20)
        #expect(composite.object(stringReference: "20")?.objectID == 20)

        #expect(composite.object(stringReference: "30") == nil)
        #expect(composite.object(stringReference: "unknown") == nil)
    }

    
    
}
