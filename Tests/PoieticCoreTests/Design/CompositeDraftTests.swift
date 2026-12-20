//
//  CompositeDraftTests.swift
//  
//
//  Created by Stefan Urbanek on 04/09/2023.
//

import Testing
@testable import PoieticCore

// TODO: [IMPORTANT] Test reservation release on composite draft

@Suite struct CompositeDraftTest {
    let design: Design
    
    init() throws {
        design = Design(metamodel: TestDomain.TestMetamodel)
        let trans = design.beginTransaction()
        let draft = trans.createComposite()
        try design.commit(trans)
        design.setMain(composite: draft.compositeID)
    }
    
    @Test func create() throws {
        let draft = design.beginTransaction().deriveMainVersion()
        let a = draft.create(TestDomain.Types.TestUnstructured)
        let b = draft.create(TestDomain.Types.TestUnstructured)
        
        #expect(draft.contains(a.objectID))
        #expect(draft.contains(b.objectID))
        #expect(draft.hasChanges)
    }

    @Test func defaultValueTrait() {
        let draft = design.beginTransaction().deriveMainVersion()
        let a = draft.create(TestDomain.Types.NoDefaultText)
        #expect(a["text"] == nil)

        let b = draft.create(TestDomain.Types.DefaultText)
        #expect(b["text"] == "default")
    }
    
    @Test func defaultValueTraitError() throws {
        // FIXME: Move to constraint checker tests
        let draft = design.beginTransaction().deriveMainVersion()
        let a = draft.create(TestDomain.Types.NoDefaultText)
        let b = draft.create(TestDomain.Types.DefaultText)

        let checker = ConstraintChecker(design.metamodel)
        let result = checker.diagnose(draft)
        let objErrors = try #require(result.objectErrors[a.objectID])
        #expect(result.violations.count == 0)
        #expect(result.objectErrors.count == 1)
        #expect(objErrors.first == ObjectTypeError.missingTraitAttribute(
            TestDomain.Traits.NoDefaultText.attributes[0], "NoDefaultText")
        )
        #expect(result.objectErrors[b.objectID] == nil)
    }

    @Test func derivedStructureIsPreserved() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.deriveMainVersion()
        let original = draft.create(TestDomain.Types.TestNode, topology: .node)
        try design.commit(transaction)
        
        let derivedDraft = design.beginTransaction().create(deriving: draft.id)
        let derived = derivedDraft.mutate(original.objectID)

        #expect(original.topology == derived.topology)
    }

    // MARK: Basics
    
    @Test func setAttribute() throws {
        let draft = design.beginTransaction().deriveMainVersion()
        let obj = draft.create(TestDomain.Types.TestUnstructured, attributes: ["text": Variant("before")])
        
        obj.setAttribute(value: Variant("after"), forKey: "text")
        
        let value = obj["text"]
        #expect(try value?.stringValue() == "after")
        #expect(obj["text"] == "after")
    }
    
    // Mutate
    
    @Test func mutateBasicBehavior() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.deriveMainVersion()
        let obj = draft.create(TestDomain.Types.TestUnstructured)
        let originalSnap = try #require(draft[obj.objectID])
        try design.commit(transaction)
        
        let derived = design.beginTransaction().create(deriving: design.currentVersion!.id)
        let derivedSnap = derived.mutate(obj.objectID)
        
        #expect(derivedSnap.objectID == originalSnap.objectID)
        #expect(derivedSnap.versionID != originalSnap.versionID)
        
        let derivedSnap2 = derived.mutate(obj.objectID)
        #expect(derivedSnap === derivedSnap2)
    }

    @Test func mutatePreservesAttributes() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.deriveMainVersion()
        let obj = draft.create(TestDomain.Types.TestUnstructured, attributes: ["text": "hello"])
        try design.commit(transaction)
        
        let derived = design.beginTransaction().create(deriving: design.currentVersion!.id)
        let derivedSnap = derived.mutate(obj.objectID)
        
        #expect(derivedSnap["text"] == "hello")
    }
    

    @Test func originalValuePreservedOnMutate() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.deriveMainVersion()
        let object = draft.create(TestDomain.Types.TestUnstructured, attributes: ["text": Variant("before")])
        try design.commit(transaction)
        
        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: draft.id)
        let changedObject = draft2.mutate(object.objectID)
        changedObject["text"] = "after"
        
        #expect(draft2.hasChanges)

        try design.commit(transaction2)
        let changedComposite = try #require(design.compositeVersion(draft2.id))
        let changedObject2 = try #require(changedComposite[object.objectID])
        
        #expect(changedObject2["text"] == "after")
        
        let originalObject = try #require(design.compositeVersion(draft.id)![object.objectID])
        #expect(originalObject["text"] == "before")
    }
    

    @Test func removeObjectCascading() throws {
        let draft = design.beginTransaction().deriveMainVersion()
        let node1 = draft.create(TestDomain.Types.TestNode)
        let node2 = draft.create(TestDomain.Types.TestNode)
        let edge = draft.create(TestDomain.Types.TestEdge, topology: .edge(node1.objectID, node2.objectID))
        
        let removed = draft.removeCascading(node1.objectID)
        #expect(removed.count == 2)
        #expect(removed.contains(edge.objectID))
        #expect(removed.contains(node1.objectID))

        #expect(!draft.contains(node1.objectID))
        #expect(!draft.contains(edge.objectID))
        #expect(draft.contains(node2.objectID))
    }

    @Test func onlyOriginalsRemoved() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.deriveMainVersion()
        let originalNode = draft.create(TestDomain.Types.TestNode, topology: .node)
        try design.commit(transaction)
        
        let draft2 = design.beginTransaction().create(deriving: draft.id)
        #expect(draft2.contains(versionID: originalNode.versionID))
        draft2.removeCascading(originalNode.objectID)
        #expect(draft2.objects.isEmpty)
        #expect(!draft2.contains(versionID: originalNode.versionID))

        let newNode = draft2.create(TestDomain.Types.TestNode)

        #expect(draft2.removedObjects.count == 1)
        #expect(!draft2.removedObjects.contains(newNode.objectID))
        #expect(draft2.removedObjects.contains(originalNode.objectID))

        #expect(!draft2.contains(originalNode.objectID))
        #expect(draft2.contains(newNode.objectID))
    }

    @Test func replaceObject() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.deriveMainVersion()
        let originalNode = draft.create(TestDomain.Types.TestNode, topology: .node)
        let _ = try design.commit(transaction)

        let draft2 = design.beginTransaction().create(deriving: draft.id)

        draft2.removeCascading(originalNode.objectID)
        #expect(draft2.removedObjects.count == 1)
        #expect(draft2.removedObjects.contains(originalNode.objectID))

        let newNode = draft2.create(TestDomain.Types.TestNode, objectID: originalNode.objectID)

        #expect(draft2.contains(versionID: newNode.versionID))
        #expect(draft2.removedObjects.count == 0)
        #expect(draft2.contains(newNode.objectID))
    }

    @Test func mutableObjectRemovesPreviousSnapshot() throws {
        let transaction = design.beginTransaction()
        let original = transaction.deriveMainVersion()
        let originalSnap = original.create(TestDomain.Types.TestUnstructured)
        try design.commit(transaction)
        
        let derived = design.beginTransaction().create(deriving: design.currentVersion!.id)

        #expect(derived.contains(versionID: originalSnap.versionID))

        let derivedSnap = derived.mutate(originalSnap.objectID)
        #expect(derived.objects.count == 1)

        #expect(!derived.objects.contains(where: { $0.versionID == originalSnap.versionID }))
        #expect(derived.objects.contains(where: { $0.versionID == derivedSnap.versionID }))
        #expect(!derived.contains(versionID: originalSnap.versionID))
        #expect(derived.contains(versionID: derivedSnap.versionID))
    }

    // MARK: References and Referential Integrity
    
    @Test func brokenReferences() throws {
        let draft = design.beginTransaction().deriveMainVersion()
        let object = draft.create(TestDomain.Types.TestEdge,
                                  objectID: 5,
                                  topology: .edge(30, 40))

        let refs = StructuralValidator.brokenReferences(object,in: draft)
        
        #expect(refs.count == 2)
        #expect(refs.contains(30))
        #expect(refs.contains(40))
    }
    
    @Test func rejectBrokenEdgeEndpoint() throws {
        let draft = design.beginTransaction().deriveMainVersion()
        let object = draft.create(TestDomain.Types.TestEdge, objectID: 10, topology: .edge(900, 901))
        let refs = StructuralValidator.brokenReferences(object, in: draft)
        #expect(refs.count == 2)
        #expect(refs.contains(ObjectID(900)))
        #expect(refs.contains(ObjectID(901)))
        #expect(throws: StructuralIntegrityError.brokenStructureReference) {
            try StructuralValidator.validate(objects: draft.objects, in: draft)
        }

    }

    @Test func rejectEdgeEndpointNotANode() throws {
        let draft = design.beginTransaction().deriveMainVersion()
        draft.create(TestDomain.Types.TestEdge, objectID: 10, topology: .edge(20, 20))
        draft.create(TestDomain.Types.TestUnstructured, objectID: 20)

        #expect {
            try StructuralValidator.validate(objects: draft.objects, in: draft)
        } throws: {
            guard let error = $0 as? StructuralIntegrityError else {
                return false
            }
            return error == .edgeEndpointNotANode
        }
    }
    
    @Test func reserveIdentities() throws {
        let draft = design.beginTransaction().deriveMainVersion()

        #expect(!design.identityManager.isReserved(ObjectID(10), type: .object))
        #expect(!design.identityManager.isReserved(ObjectID(20), type: .object))
        #expect(!design.identityManager.isUsed(ObjectID(10)))
        #expect(!design.identityManager.isUsed(ObjectID(20)))
        draft.create(TestDomain.Types.TestUnstructured, objectID: ObjectID(20), versionID: ObjectVersionID(10))
        #expect(design.identityManager.isReserved(ObjectVersionID(10), type: .objectVersion))
        #expect(design.identityManager.isReserved(ObjectID(20), type: .object))
        #expect(!design.identityManager.isUsed(ObjectID(10)))
        #expect(!design.identityManager.isUsed(ObjectID(20)))
    }

    @Test func reserveAndCommit() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.deriveMainVersion()
        draft.create(TestDomain.Types.TestUnstructured, objectID: ObjectID(20), versionID: ObjectVersionID(10))
        try design.commit(transaction)
        #expect(!design.identityManager.isReserved(ObjectID(10), type: .object))
        #expect(!design.identityManager.isReserved(ObjectID(20), type: .object))
        #expect(design.identityManager.isUsed(ObjectID(10)))
        #expect(design.identityManager.isUsed(ObjectID(20)))
    }

    @Test func reserveAndAbort() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.deriveMainVersion()
        draft.create(TestDomain.Types.TestUnstructured, objectID: ObjectID(20), versionID: ObjectVersionID(10))
        design.abortTransaction(transaction)
        #expect(!design.identityManager.isReserved(ObjectID(10), type: .object))
        #expect(!design.identityManager.isReserved(ObjectID(20), type: .object))
        #expect(!design.identityManager.isUsed(ObjectID(10)))
        #expect(!design.identityManager.isUsed(ObjectID(20)))
    }
}
