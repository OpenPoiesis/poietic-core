//
//  WorldTests.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 30/10/2024.
//

import Testing
@testable import PoieticCore

struct TestSingletonComponent: Component, Equatable {
    var orderedIDs: [ObjectID]

    init(orderedIDs: [ObjectID] = []) {
        self.orderedIDs = orderedIDs
    }
}

struct WeakRelationship: Relationship, Sendable {
    static let targetRemovalPolicy: RelationshipRemovalPolicy = .remove
}

struct ManyRelationship: Relationship, Sendable {
    static let targetRemovalPolicy: RelationshipRemovalPolicy = .remove
    static let outgoingCardinality: Cardinality = .many
}

@Suite struct WorldTests {
    let design: Design
    let emptyVersion: CompositeVersion
    let testVersion: CompositeVersion
    let objectIDs: [ObjectID]  // IDs of created objects for easy reference
    
    init() throws {
        // Create a test design with a few objects
        self.design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction1 = design.beginTransaction()
        let draft1 = transaction1.createComposite()
        
        try design.commit(transaction1)
        self.emptyVersion = try #require(design.compositeVersion(draft1.id))
        
        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.createComposite()
        
        // Create some test objects with proper topology
        let obj1 = draft2.create(TestDomain.Types.Stock, topology: .node)
        let obj2 = draft2.create(TestDomain.Types.FlowRate, topology: .node)
        let obj3 = draft2.create(TestDomain.Types.Stock, topology: .node)
        self.objectIDs = [obj1.objectID, obj2.objectID, obj3.objectID]
        try design.commit(transaction2)
        self.testVersion = try #require(design.compositeVersion(draft2.id))
    }
    
    // MARK: - Basics
    
    @Test func createWorld() throws {
        let world = World(design: design, version: emptyVersion)
        
        #expect(world.entities.count == 0)
        #expect(!world.hasIssues)
    }
    
    // MARK: - Spawn/Despawn
    @Test func spawn() throws {
        let world = World(design: design, version: self.emptyVersion)
        let ent: RuntimeEntity = world.spawn(TestComponent(text: "test"))
        
        #expect(world.entities.count == 1)
        #expect(world.contains(ent))
        
        let component: TestComponent = try #require(ent.component())
        #expect(component.text == "test")
    }
    @Test func despawn() throws {
        let world = World(design: design, version: self.emptyVersion)
        let ent: RuntimeEntity = world.spawn(TestComponent(text: "test"))
        world.despawn(ent)
        
        #expect(world.entities.count == 0)
        #expect(!world.contains(ent))
        let component: TestComponent? = ent.component()
        #expect(component == nil)
    }
    
    // MARK: - Components
    @Test func setAndGetComponent() throws {
        let world = World(design: design, version: self.emptyVersion)
        let ent: RuntimeEntity = world.spawn()
        
        #expect(!ent.contains(TestComponent.self))
        let empty: TestComponent? = ent.component()
        #expect(empty == nil)
        
        ent.setComponent(TestComponent(text: "test"))
        #expect(ent.contains(TestComponent.self))
        
        let retrieved: TestComponent = try #require(ent.component())
        #expect(retrieved.text == "test")
        
    }
    
    @Test func replaceComponent() throws {
        let world = World(design: design, version: self.emptyVersion)
        let ent: RuntimeEntity = world.spawn()
        
        ent.setComponent(TestComponent(text: "first"))
        ent.setComponent(TestComponent(text: "second"))
        
        let retrieved: TestComponent = try #require(ent.component())
        #expect(retrieved.text == "second")
    }
    
    @Test func removeComponent() throws {
        let world = World(design: design, version: self.emptyVersion)
        let ent: RuntimeEntity = world.spawn()
        
        ent.setComponent(TestComponent(text: "test"))
        #expect(ent.contains(TestComponent.self))
        ent.removeComponent(TestComponent.self)
        #expect(!ent.contains(TestComponent.self))
        
        let empty: TestComponent? = ent.component()
        #expect(empty == nil)
    }
    
    @Test func multipleComponentsPerEntity() throws {
        let world = World(design: design, version: self.emptyVersion)
        let ent: RuntimeEntity = world.spawn()
        
        ent.setComponent(TestComponent(text: "test"))
        ent.setComponent(IntegerComponent(value: 1024))
        
        let testComp: TestComponent = try #require(ent.component())
        let intComp: IntegerComponent = try #require(ent.component())
        
        #expect(testComp.text == "test")
        #expect(intComp.value == 1024)
    }
    
    @Test func componentsIsolatedPerEntity() throws {
        let world = World(design: design, version: self.emptyVersion)
        let ent1: RuntimeEntity = world.spawn()
        let ent2: RuntimeEntity = world.spawn()
        
        ent1.setComponent(TestComponent(text: "obj1"))
        ent2.setComponent(TestComponent(text: "obj2"))
        
        let comp1: TestComponent = try #require(ent1.component())
        let comp2: TestComponent = try #require(ent2.component())
        
        #expect(comp1.text == "obj1")
        #expect(comp2.text == "obj2")
    }
    
    // MARK: - Query
    
    @Test func queryComponent() throws {
        let world = World(design: design, version: self.emptyVersion)
        let ent1: RuntimeEntity = world.spawn()
        let ent2: RuntimeEntity = world.spawn()
        let ent3: RuntimeEntity = world.spawn()
        
        let empty: QueryResult<RuntimeEntity> = world.query(TestComponent.self)
        #expect(Array(empty).isEmpty)
        
        ent1.setComponent(TestComponent(text: "test1"))
        ent2.setComponent(TestComponent(text: "test2"))
        
        let some: QueryResult<RuntimeEntity> = world.query(TestComponent.self)
        let ids: [RuntimeID] = some.map { $0.runtimeID }
        #expect(ids.count == 2)
        #expect(ids.contains(ent1.runtimeID))
        #expect(ids.contains(ent2.runtimeID))
        #expect(!ids.contains(ent3.runtimeID))
    }
    
    @Test func querySkipsNonMatchingEntities() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        let ent1: RuntimeEntity = world.spawn(TestComponent(text: "first"))
        let ent2: RuntimeEntity = world.spawn(IntegerComponent(value: 10))
        let ent3: RuntimeEntity = world.spawn(IntegerComponent(value: 20))
        let ent4: RuntimeEntity = world.spawn(TestComponent(text: "second"))
        let ent5: RuntimeEntity = world.spawn(IntegerComponent(value: 30))
        let ent6: RuntimeEntity = world.spawn(TestComponent(text: "third"))
        
        let results: Array<RuntimeEntity> = Array(world.query(TestComponent.self))
        
        #expect(results.count == 3)
        // Matches
        #expect(results.contains(where: { $0.runtimeID == ent1.runtimeID }))
        #expect(results.contains(where: { $0.runtimeID == ent4.runtimeID }))
        #expect(results.contains(where: { $0.runtimeID == ent6.runtimeID }))
        
        // Non-matches
        #expect(!results.contains(where: { $0.runtimeID == ent2.runtimeID }))
        #expect(!results.contains(where: { $0.runtimeID == ent3.runtimeID }))
        #expect(!results.contains(where: { $0.runtimeID == ent5.runtimeID }))
    }
    
    @Test func queryDifferentComponents() throws {
        let world = World(design: design, version: self.emptyVersion)
        let entT1: RuntimeEntity = world.spawn(TestComponent(text: "test"))
        let entT2: RuntimeEntity = world.spawn(TestComponent(text: "test2"))
        let entI: RuntimeEntity = world.spawn(IntegerComponent(value: 42))
        
        let withText: Array<RuntimeEntity> = Array(world.query(TestComponent.self))
        #expect(withText.count == 2)
        #expect(withText.contains(where: {$0.runtimeID == entT1.runtimeID}))
        #expect(withText.contains(where: {$0.runtimeID == entT2.runtimeID}))
        
        let withInt: Array<RuntimeEntity> = Array(world.query(IntegerComponent.self))
        #expect(withInt.count == 1)
        #expect(withInt.contains(where: {$0.runtimeID == entI.runtimeID}))
    }
    
    // MARK: - Composite version
    @Test func versionObjectEntities() throws {
        let world = World(design: design, version: self.testVersion)
        
        let ent0 = try #require(world.entity(objectIDs[0]))
        let ref0: ObjectReference = try #require(ent0.component())
        #expect(ref0.objectID == objectIDs[0])
        #expect(world.contains(ent0))
        
        let ent1 = try #require(world.entity(objectIDs[1]))
        let ref1: ObjectReference = try #require(ent1.component())
        #expect(ref1.objectID == objectIDs[1])
        #expect(world.contains(ent0))

        let ent2 = try #require(world.entity(objectIDs[2]))
        let ref2: ObjectReference = try #require(ent2.component())
        #expect(ref2.objectID == objectIDs[2])
        #expect(world.contains(ent0))
    }
    @Test func versionRemovedObjects() throws {
        let world = World(design: design, version: self.testVersion)
        world.setVersion(self.emptyVersion)
        #expect(world.entities.count == 0)
        
        #expect(world.objectToEntity(objectIDs[0]) == nil)
        #expect(world.objectToEntity(objectIDs[1]) == nil)
        #expect(world.objectToEntity(objectIDs[2]) == nil)
    }
    @Test func versionAddedObjects() throws {
        let world = World(design: design, version: self.emptyVersion)
        world.setVersion(self.testVersion)
        #expect(world.entities.count == 3)
        
        #expect(world.objectToEntity(objectIDs[0]) != nil)
        #expect(world.objectToEntity(objectIDs[1]) != nil)
        #expect(world.objectToEntity(objectIDs[2]) != nil)
    }
    // MARK: - Singleton
    @Test func setAndGetSingletonComponent() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        let component = TestSingletonComponent(orderedIDs: objectIDs)
        world.setSingleton(component)
        
        let retrieved: TestSingletonComponent = try #require(world.singleton())
        #expect(retrieved.orderedIDs == objectIDs)
    }
    
    @Test func getSingletonReturnsNilWhenNotSet() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        let component: TestSingletonComponent? = world.singleton()
        #expect(component == nil)
    }
    
    @Test func replaceSingleton() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        world.setSingleton(TestSingletonComponent(orderedIDs: [objectIDs[0]]))
        world.setSingleton(TestSingletonComponent(orderedIDs: objectIDs))
        
        let retrieved: TestSingletonComponent = try #require(world.singleton())
        #expect(retrieved.orderedIDs.count == 3)
    }
    
    @Test func hasSingleton() throws {
        let world = World(design: design, version: emptyVersion)
        
        #expect(!world.hasSingleton(TestSingletonComponent.self))
        
        world.setSingleton(TestSingletonComponent(orderedIDs: objectIDs))
        
        #expect(world.hasSingleton(TestSingletonComponent.self))
    }
    
    @Test func removeSingleton() throws {
        let world = World(design: design, version: emptyVersion)
        
        // Set version component
        world.setSingleton(TestSingletonComponent(orderedIDs: objectIDs))
        #expect(world.hasSingleton(TestSingletonComponent.self))
        
        // Remove it
        world.removeSingleton(TestSingletonComponent.self)
        
        #expect(!world.hasSingleton(TestSingletonComponent.self))
        let retrieved: TestSingletonComponent? = world.singleton()
        #expect(retrieved == nil)
    }
    
    @Test func multipleSingletons() throws {
        let world = World(design: design, version: emptyVersion)
        
        world.setSingleton(TestSingletonComponent(orderedIDs: objectIDs))
        world.setSingleton(IntegerComponent(value: 100))
        
        let orderComp: TestSingletonComponent = try #require(world.singleton())
        let intComp: IntegerComponent = try #require(world.singleton())
        
        #expect(orderComp.orderedIDs.count == 3)
        #expect(intComp.value == 100)
    }
    
    // MARK: - Relationships and Dependencies
    
    @Test func removeDependency() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        let parent: RuntimeEntity = world.spawn()
        let child: RuntimeEntity = world.spawn()
        let unrelated: RuntimeEntity = world.spawn()
        
        child.relate(ChildOf(), to: parent.runtimeID)
        
        world.despawn(parent)
        
        #expect(!world.contains(parent))
        #expect(!world.contains(child))
        #expect(world.contains(unrelated))
    }
    
    @Test func removeCycledDependency() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        let left: RuntimeEntity = world.spawn()
        let right: RuntimeEntity = world.spawn()
        
        left.relate(ChildOf(), to: right.runtimeID)
        right.relate(ChildOf(), to: left.runtimeID)
        
        world.despawn(left)
        
        #expect(!world.contains(left))
        #expect(!world.contains(right))
    }
    
    @Test func cascadingEntityRelationshipRemoval() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        let grandparent: RuntimeEntity = world.spawn()
        let parent: RuntimeEntity = world.spawn()
        let child: RuntimeEntity = world.spawn()
        
        parent.relate(ChildOf(), to: grandparent.runtimeID)
        child.relate(ChildOf(), to: parent.runtimeID)
        
        #expect(world.contains(grandparent))
        #expect(world.contains(parent))
        #expect(world.contains(child))
        
        world.despawn(grandparent)
        
        #expect(!world.contains(grandparent))
        #expect(!world.contains(parent))
        #expect(!world.contains(child))
    }
    
    @Test func removeWeakRelationshipComponent() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        let target: RuntimeEntity = world.spawn()
        let source: RuntimeEntity = world.spawn()
        
        source.relate(WeakRelationship(), to: target.runtimeID)
        #expect(source.relates(WeakRelationship.self))
        
        world.despawn(target)
        
        #expect(!world.contains(target))
        #expect(world.contains(source))
        #expect(!source.relates(WeakRelationship.self))
    }
    
    @Test func keepUnrelatedWeakRelationshipComponent() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        let target: RuntimeEntity = world.spawn()
        let source: RuntimeEntity = world.spawn()
        let unrelated: RuntimeEntity = world.spawn()
        
        source.relate(WeakRelationship(), to: target.runtimeID)
        unrelated.relate(WeakRelationship(), to: source.runtimeID)
        #expect(source.relates(WeakRelationship.self))
        #expect(unrelated.relates(WeakRelationship.self))
        
        world.despawn(target)
        
        #expect(!world.contains(target))
        #expect(world.contains(source))
        #expect(!source.relates(WeakRelationship.self))
        #expect(unrelated.relates(WeakRelationship.self))
    }
    @Test func relationshipCardinalityOne() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        let child: RuntimeEntity = world.spawn()
        let parent: RuntimeEntity = world.spawn()
        let other: RuntimeEntity = world.spawn()

        child.relate(ChildOf(), to: parent.runtimeID)
        #expect(child.relates(ChildOf.self, to: parent.runtimeID))
        #expect(!child.relates(ChildOf.self, to: other.runtimeID))

        child.relate(ChildOf(), to: other.runtimeID)
        #expect(!child.relates(ChildOf.self, to: parent.runtimeID))
        #expect(child.relates(ChildOf.self, to: other.runtimeID))
    }
    @Test func relationshipCardinalityMany() throws {
        let world = World(design: design, version: self.emptyVersion)
        
        let origin: RuntimeEntity = world.spawn()
        let other1: RuntimeEntity = world.spawn()
        let other2: RuntimeEntity = world.spawn()

        origin.relate(ManyRelationship(), to: other1.runtimeID)
        #expect(origin.relates(ManyRelationship.self, to: other1.runtimeID))
        #expect(!origin.relates(ManyRelationship.self, to: other2.runtimeID))

        origin.relate(ManyRelationship(), to: other2.runtimeID)
        #expect(origin.relates(ManyRelationship.self, to: other1.runtimeID))
        #expect(origin.relates(ManyRelationship.self, to: other2.runtimeID))
    }

    // MARK: - Unrelate

    @Test func unrelateAllOfType() throws {
        let world = World(design: design, version: self.emptyVersion)

        let origin: RuntimeEntity = world.spawn()
        let target1: RuntimeEntity = world.spawn()
        let target2: RuntimeEntity = world.spawn()

        origin.relate(ManyRelationship(), to: target1.runtimeID)
        origin.relate(ManyRelationship(), to: target2.runtimeID)
        #expect(origin.relates(ManyRelationship.self, to: target1.runtimeID))
        #expect(origin.relates(ManyRelationship.self, to: target2.runtimeID))

        origin.unrelate(ManyRelationship.self)

        #expect(!origin.relates(ManyRelationship.self))
        #expect(!origin.relates(ManyRelationship.self, to: target1.runtimeID))
        #expect(!origin.relates(ManyRelationship.self, to: target2.runtimeID))
    }

    @Test func unrelateSpecificTarget() throws {
        let world = World(design: design, version: self.emptyVersion)

        let origin: RuntimeEntity = world.spawn()
        let target1: RuntimeEntity = world.spawn()
        let target2: RuntimeEntity = world.spawn()

        origin.relate(ManyRelationship(), to: target1.runtimeID)
        origin.relate(ManyRelationship(), to: target2.runtimeID)
        #expect(origin.relates(ManyRelationship.self, to: target1.runtimeID))
        #expect(origin.relates(ManyRelationship.self, to: target2.runtimeID))

        origin.unrelate(ManyRelationship.self, to: target1)

        #expect(!origin.relates(ManyRelationship.self, to: target1.runtimeID))
        #expect(origin.relates(ManyRelationship.self, to: target2.runtimeID))
    }

    @Test func unrelateSpecificWhenNoneExist() throws {
        let world = World(design: design, version: self.emptyVersion)

        let entity: RuntimeEntity = world.spawn()
        let other: RuntimeEntity = world.spawn()

        // Should not crash
        entity.unrelate(ChildOf.self)
        entity.unrelate(ChildOf.self, to: other)

        #expect(!entity.relates(ChildOf.self))
    }
    
    // MARK: - Composite version change
    
    @Test func setVersion() throws {
        let world = World(design: design, version: self.emptyVersion)
        #expect(world.entities.count == 0)
        
        world.setVersion(self.testVersion)
        #expect(world.entities.count == 3)

        for runtimeID in world.entities {
            let entity = try #require(world.entity(runtimeID))
            let objectID = try #require(entity.objectID)
            #expect(self.testVersion.contains(objectID))
        }
    }
    @Test func setEmptyVersion() throws {
        let world = World(design: design, version: self.testVersion)
        
        let survivor: RuntimeEntity = world.spawn()
        #expect(world.entities.count == 4)

        world.setVersion(self.emptyVersion)

        #expect(world.entities.count == 1)
        #expect(world.contains(survivor.runtimeID))
    }

    // MARK: - ObjectReference & design-object entity lifecycle

    @Test func queryObjectReference() throws {
        let world = World(design: design, version: self.testVersion)

        let result: QueryResult<(RuntimeEntity, ObjectReference)> = world.query(ObjectReference.self)
        let pairs = Array(result)

        #expect(pairs.count == 3)
        let ids = Set(pairs.map { $0.1.objectID })
        #expect(ids == Set(objectIDs))
    }

    @Test func removeVersionDespawnsDesignEntities() throws {
        let world = World(design: design, version: self.testVersion)
        #expect(world.entities.count == 3)

        world.removeVersion()

        #expect(world.version == nil)
        #expect(world.entities.count == 0)
    }

    @Test func setVersionCascadesToRepresentations() throws {
        let world = World(design: design, version: self.testVersion)
        let designEntity = try #require(world.entity(objectIDs[0]))
        let visual: RuntimeEntity = world.spawn()
        visual.relate(RepresentationOf(), to: designEntity)
        #expect(world.contains(visual))

        // Removing the version must also cascade-despawn the visual representation,
        // because RepresentationOf has targetRemovalPolicy == .despawn.
        world.setVersion(self.emptyVersion)

        #expect(world.entities.count == 0)
        #expect(!world.contains(visual))
    }
}
