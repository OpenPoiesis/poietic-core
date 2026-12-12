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
    
    @Test func firstAndOnlyFrameNoHistory() throws {
        let trans = design.beginTransaction()
        let draft = trans.create()
        
        try design.commit(trans)
        
        #expect(trans.state == .accepted)
        #expect(design.contains(version: draft.id))
        #expect(design.currentVersionID == draft.id)
        #expect(!design.canUndo)
        #expect(!design.isEmpty)
        #expect(design.undoList.isEmpty)
        #expect(design.redoList.isEmpty)
    }
    
    @Test func simpleAccept() throws {
        let frame = design.createVersion()
        let a = frame.create(TestDomain.Types.TestUnstructured)
        let b = frame.create(TestDomain.Types.TestUnstructured)
        
        #expect(design.versionHistory.count == 0)
        
        try design.accept(frame)
        
        #expect(design.versionHistory == [frame.id])
        #expect(design.currentVersion?.id == frame.id)
        let currentFrame = try #require(design.currentVersion)
        #expect(currentFrame.contains(a.objectID))
        #expect(currentFrame.contains(b.objectID))
        
        #expect(design.objectVersion(a.versionID) != nil)
        #expect(design.objectVersion(b.versionID) != nil)
    }
    @Test func acceptUseReservations() throws {
        let trans = design.createVersion(id: CompositeVersionID(1000))
        trans.create(TestDomain.Types.TestUnstructured, objectID: ObjectID(10), versionID: ObjectVersionID(20))
        try design.accept(trans)
        #expect(design.identityManager.isUsed(ObjectID(10)))
        #expect(design.identityManager.isUsed(ObjectVersionID(20)))
        #expect(design.identityManager.isUsed(ObjectID(1000)))
        #expect(design.identityManager.isUsed(design.mainCompositeID!))
        #expect(design.identityManager.reserved.count == 0)
    }
    @Test func discard() throws {
        let frame = design.createVersion()
        let _ = frame.create(TestDomain.Types.TestUnstructured)
        
        design.discard(frame)
        
        #expect(design.versionHistory.isEmpty)
        #expect(frame.state == .discarded)
    }
    
    @Test func removeFrame() throws {
        let frame = design.createVersion()
        let a = frame.create(TestDomain.Types.TestUnstructured)
        
        try design.accept(frame)
        #expect(design.objectVersion(a.versionID) != nil)
        
        design.removeCompositeVersion(frame.id)
        #expect(!design.contains(version: frame.id))
        #expect(design.objectVersion(a.versionID) == nil)
    }
    @Test func removeFrameReleaseID() throws {
        let trans = design.createVersion(id: CompositeVersionID(1000))
        trans.create(TestDomain.Types.TestUnstructured, objectID: ObjectID(10), versionID: ObjectVersionID(20))
        try design.accept(trans)
        #expect(design.identityManager.isUsed(ObjectID(1000)))
        design.removeCompositeVersion(CompositeVersionID(1000))
        #expect(!design.identityManager.isUsed(ObjectID(10)))
        #expect(!design.identityManager.isUsed(ObjectID(20)))
        #expect(!design.identityManager.isUsed(ObjectID(1000)))
    }
    @Test func removeFrameRetainNeededIDs() throws {
        let trans = design.createVersion(id: CompositeVersionID(1000))
        trans.create(TestDomain.Types.TestUnstructured, objectID: ObjectID(10), versionID: ObjectVersionID(20))
        let original = try design.accept(trans)
        let trans2 = design.createVersion(deriving: original, id: CompositeVersionID(2000))
        let mut = trans2.mutate(ObjectID(10))
        mut["text"] = "text"
        try design.accept(trans2)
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

    @Test func removeCurrentFrame() throws {
        let f1 = try design.accept(design.createVersion())
        let f2 = try design.accept(design.createVersion())

        #expect(design.currentVersionID == f2.id)
        #expect(design.undoList == [f1.id])

        design.removeCompositeVersion(f2.id)
        #expect(design.currentVersionID == f1.id)
        #expect(design.undoList == [])

        design.removeCompositeVersion(f1.id)
        #expect(design.currentVersionID == nil)
    }

    @Test func removeObject() throws {
        let originalFrame = design.createVersion()
        
        let a = originalFrame.create(TestDomain.Types.TestUnstructured)
        try design.accept(originalFrame)
        
        let originalVersion = design.currentVersionID
        
        let removalFrame = design.createVersion(deriving: originalFrame)
        #expect(design.currentVersion!.contains(a.objectID))
        
        removalFrame.removeCascading(a.objectID)
        #expect(removalFrame.hasChanges)
        #expect(!removalFrame.contains(a.objectID))
        
        try design.accept(removalFrame)
        #expect(design.currentVersion!.id == removalFrame.id)
        #expect(!design.currentVersion!.contains(a.objectID))
        
        #expect(design.objectVersion(a.versionID) != nil)
        
        let original2 = design.version(originalVersion!)!
        #expect(original2.contains(a.objectID))
    }

    @Test func refCountAndGarbageCollect() throws {
        let trans1 = design.createVersion()
        let a = trans1.create(TestDomain.Types.TestUnstructured)
        
        let frame1 = try design.accept(trans1)
        #expect(design.contains(objectVersion: a.versionID))
        #expect(design.referenceCount(a.versionID) == 1)
        
        let trans2 = design.createVersion(deriving: frame1)
        let frame2 = try design.accept(trans2)
        #expect(design.contains(objectVersion: a.versionID))
        #expect(design.referenceCount(a.versionID) == 2)

        design.removeCompositeVersion(frame1.id)
        design.removeCompositeVersion(frame2.id)
        #expect(!design.contains(objectVersion: a.versionID))
    }

    @Test func iterateAllDesignSnapshots() throws {
        let trans = design.createVersion()
        let a = trans.create(TestDomain.Types.TestUnstructured)
        let b = trans.create(TestDomain.Types.TestUnstructured)

        try design.accept(trans)
        #expect(design.contains(objectVersion: a.versionID))
        #expect(design.contains(objectVersion: b.versionID))
        
        let snapshots: [ObjectVersion] = Array(design.objectVersions)
        #expect(snapshots.count == 2)
    }

    @Test func undo() throws {
        try design.accept(design.createVersion())
        let v0 = design.currentVersionID!
        
        let frame1 = design.createVersion(deriving: design.currentVersion!)
        let a = frame1.create(TestDomain.Types.TestUnstructured)
        try design.accept(frame1)
        
        let frame2 = design.createVersion(deriving: design.currentVersion!)
        let b = frame2.create(TestDomain.Types.TestUnstructured)
        try design.accept(frame2)
        
        #expect(design.currentVersion!.contains(a.objectID))
        #expect(design.currentVersion!.contains(b.objectID))
        #expect(design.versionHistory == [v0, frame1.id, frame2.id])
        
        design.undo(to: frame1.id)
        
        #expect(design.currentVersionID == frame1.id)
        #expect(design.undoList == [v0])
        #expect(design.redoList == [frame2.id])
        
        design.undo(to: v0)
        
        #expect(design.currentVersionID == v0)
        #expect(design.undoList == [])
        #expect(design.redoList == [frame1.id, frame2.id])
        
        #expect(!design.currentVersion!.contains(a.objectID))
        #expect(!design.currentVersion!.contains(b.objectID))
    }
    
    @Test func redo() throws {
        try design.accept(design.createVersion())
        let v0 = design.currentVersionID!
        
        let frame1 = design.createVersion(deriving: design.currentVersion!)
        let a = frame1.create(TestDomain.Types.TestUnstructured)
        try design.accept(frame1)
        
        let frame2 = design.createVersion(deriving: design.currentVersion!)
        let b = frame2.create(TestDomain.Types.TestUnstructured)
        try design.accept(frame2)
        
        design.undo(to: frame1.id)
        design.redo(to: frame2.id)
        
        #expect(design.currentVersion!.contains(a.objectID))
        #expect(design.currentVersion!.contains(b.objectID))
        
        #expect(design.currentVersionID == frame2.id)
        #expect(design.undoList == [v0, frame1.id])
        #expect(design.redoList == [])
        #expect(!design.canRedo)
        
        design.undo(to: v0)
        design.redo(to: frame2.id)
        
        #expect(design.currentVersionID == frame2.id)
        #expect(design.undoList == [v0, frame1.id])
        #expect(design.redoList == [])
        #expect(!design.canRedo)
        
        design.undo(to: v0)
        design.redo(to: frame1.id)
        
        #expect(design.currentVersionID == frame1.id)
        #expect(design.undoList == [v0])
        #expect(design.redoList == [frame2.id])
        #expect(design.canRedo)
        
        #expect(design.currentVersion!.contains(a.objectID))
        #expect(!design.currentVersion!.contains(b.objectID))
    }
    
    @Test func undoRedoNoArgument() throws {
        #expect(!design.canUndo)
        #expect(!design.canRedo)
        #expect(!design.undo())
        #expect(!design.redo())
        try design.accept(design.createVersion())
        
        // Still can not undo, we have only one composite.
        #expect(!design.canUndo)
        #expect(!design.canRedo)
        #expect(!design.undo())
        #expect(!design.redo())
        
        try #require(design.currentVersionID != nil)
        
        let originalID = design.currentVersionID!
        let f1 = design.createVersion(deriving: design.currentVersion!)
        try design.accept(f1)
        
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
        try design.accept(design.createVersion())
        let v0 = design.currentVersionID!
        
        let discardedFrame = design.createVersion(deriving: design.currentVersion!)
        let discardedObject = discardedFrame.create(TestDomain.Types.TestUnstructured)
        try design.accept(discardedFrame)
        
        design.undo(to: v0)
        
        let frame2 = design.createVersion(deriving: design.currentVersion!)
        let b = frame2.create(TestDomain.Types.TestUnstructured)
        try design.accept(frame2)
        
        #expect(!design.currentVersion!.contains(discardedObject.objectID))
        #expect(design.currentVersion!.contains(b.objectID))
        
        #expect(design.currentVersionID == frame2.id)
        #expect(design.versionHistory == [v0, frame2.id])
        #expect(design.undoList == [v0])
        #expect(design.redoList == [])
        #expect(!design.contains(version: discardedFrame.id))
        #expect(design.objectVersion(discardedObject.versionID) == nil)
    }
    
    @Test func constraintViolationAccept() throws {
        let constraint = Constraint(name: "test",
                                    match: .any,
                                    requirement: RejectAll())
        let metamodel = Metamodel(merging: TestDomain.NameTestMetamodel, Metamodel(constraints: [constraint]))
        let design = Design(metamodel: metamodel)
        
        let frame = design.createVersion()
        let a = frame.createNode(TestDomain.Types.TestNode)
        let b = frame.createNode(TestDomain.Types.TestNode)
        
        #expect {
            try design.accept(frame)
        } throws: {
            let error = try #require($0 as? CompositeValidationError,
                                     "Error is not a FrameValidationError")
            guard case .constraintViolation(let violation) = error else {
                return false
            }
            return violation.objects.count == 2
            && violation.objects.contains(a.objectID)
            && violation.objects.contains(b.objectID)
        }
    }
    
    @Test func removeFrameRemovesFromHistory() throws {
        let frame = design.createVersion()
        try design.accept(frame)
        try design.accept(design.createVersion())
        try design.accept(design.createVersion())
        
        // Sanity first
        #expect(design.undoList.count == 2)
        #expect(design.undoList.contains(frame.id))
        
        design.removeCompositeVersion(frame.id)
        #expect(design.undoList.count == 1)
        #expect(!design.undoList.contains(frame.id))
    }
    
    // MARK: - Named Planes
    
    @Test func acceptNamedFrame() throws {
        let frame = design.createVersion()
        try design.accept(frame, replacingName: "app")

        #expect(design.contains(version: frame.id))
        #expect(!design.redoList.contains(frame.id))
        #expect(!design.undoList.contains(frame.id))
        #expect(design.namedCompositeVersion(name: "app")?.id == frame.id)
    }
    @Test func acceptAndReplaceNamedFrame() throws {
        let frameOld = design.createVersion()
        try design.accept(frameOld, replacingName: "app")
        let frame = design.createVersion()
        try design.accept(frame, replacingName: "app")

        #expect(!design.contains(version: frameOld.id))
        #expect(design.contains(version: frame.id))
        #expect(design.namedCompositeVersion(name: "app")?.id == frame.id)
    }
    
    @Test func removeNamedFrame() throws {
        let frame = design.createVersion()
        try design.accept(frame, replacingName: "app")
        design.removeCompositeVersion(frame.id)
        
        #expect(design.namedCompositeVersion(name: "app")?.id == nil)
    }

    // MARK: Name Query
    @Test func namedExactBeforeNormalized() throws {
        let trans = design.createVersion()
        trans.create(TestDomain.Types.NamedNode, objectID: ObjectID(10), topology: .node, attributes: ["name": "long_name"])
        trans.create(TestDomain.Types.NamedNode, objectID: ObjectID(20), topology: .node, attributes: ["name": "Long Name"])

        let composite = try design.accept(trans)

        let exact = try #require(composite.object(named: "Long Name"))
        #expect(exact.objectID == 20)

        let exact2 = try #require(composite.object(stringReference: "Long Name"))
        #expect(exact2.objectID == 20)
    }
    @Test func normalizedNameQuery() throws {
        let trans = design.createVersion()
        trans.create(TestDomain.Types.NamedNode, objectID: ObjectID(20), topology: .node, attributes: ["name": "Long Name"])

        let composite = try design.accept(trans)

        #expect(composite.object(named: "Long Name")?.objectID == 20)
        #expect(composite.object(named: "long_name")?.objectID == 20)
        #expect(composite.object(named: "long name")?.objectID == 20)
        #expect(composite.object(named: "20") == nil)
    }
    
    @Test func namedReferenceQuery() throws {
        let trans = design.createVersion()
        trans.create(TestDomain.Types.NamedNode, objectID: ObjectID(20), topology: .node, attributes: ["name": "Long Name"])

        let composite = try design.accept(trans)

        #expect(composite.object(stringReference: "Long Name")?.objectID == 20)
        #expect(composite.object(stringReference: "long_name")?.objectID == 20)
        #expect(composite.object(stringReference: "long name")?.objectID == 20)
        #expect(composite.object(stringReference: "20")?.objectID == 20)

        #expect(composite.object(stringReference: "30") == nil)
        #expect(composite.object(stringReference: "unknown") == nil)
    }

    
    
}
