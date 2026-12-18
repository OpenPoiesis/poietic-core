//
//  WorldVersionChangeTests.swift
//  poietic-core
//
//  Tests for World.setVersion(_:) behaviour — entity lifecycle across composite version changes,
//  relationship cascading, and ObjectID→RuntimeID mapping.
//
import Testing
@testable import PoieticCore

@Suite struct WorldVersionChangeTests {
    // MARK: - Fixture Versions

    let design: Design
    let emptyVersion: CompositeVersion
    /// Composite version with two node objects: first → Stock("A"), second → FlowRate("B").
    let versionWithTwo: CompositeVersion
    let firstObjectID: ObjectID
    let secondObjectID: ObjectID
    /// Composite version derived from `versionWithTwo` where the first object was mutated
    /// (text changed from "A" → "Changed"). Same ObjectIDs, different object versions.
    let versionWithMutation: CompositeVersion
    /// Composite version derived from `versionWithTwo` where the second object was removed.
    let versionWithRemoval: CompositeVersion

    init() throws {
        self.design = Design(metamodel: TestDomain.TestMetamodel)

        // --- emptyVersion ---
        let transaction0 = design.beginTransaction()
        let draft0 = transaction0.createComposite()
        try design.commit(transaction0)
        self.emptyVersion = try #require(design.compositeVersion(draft0.id))

        // --- versionWithTwo ---
        let transaction1 = design.beginTransaction()
        let draft1 = transaction1.createComposite()
        let obj1 = draft1.create(TestDomain.Types.Stock, topology: .node, attributes: ["text": "A"])
        let obj2 = draft1.create(TestDomain.Types.FlowRate, topology: .node, attributes: ["text": "B"])
        self.firstObjectID = obj1.objectID
        self.secondObjectID = obj2.objectID

        try design.commit(transaction1)
        self.versionWithTwo = try #require(design.compositeVersion(draft1.id))

        // --- versionWithMutation: first object text changed ---
        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: versionWithTwo.id)
        let mutated = draft2.mutate(firstObjectID)
        mutated["text"] = "Changed"
        try design.commit(transaction2)
        self.versionWithMutation = try #require(design.compositeVersion(draft2.id))

        // --- versionWithRemoval: second object removed ---
        let transaction3 = design.beginTransaction()
        let draft3 = transaction3.create(deriving: versionWithTwo.id)
        draft3.removeCascading(secondObjectID)
        try design.commit(transaction3)
        self.versionWithRemoval = try #require(design.compositeVersion(draft3.id))
    }

    // MARK: - Survival of non-composite version entities

    @Test func setEmptyToEmptyPreservesNonVersionEntities() throws {
        let world = World(design: design, version: emptyVersion)
        let survivor = world.spawn(TestComponent(text: "alive"))

        world.setVersion(emptyVersion)

        #expect(world.contains(survivor))
    }

    @Test func setContentToEmptyPreservesNonVersionEntities() throws {
        let world = World(design: design, version: versionWithTwo)
        #expect(world.entities.count == 2)

        let survivor = world.spawn(TestComponent(text: "i-survive"))

        world.setVersion(emptyVersion)

        #expect(world.objectToEntity(firstObjectID) == nil)
        #expect(world.objectToEntity(secondObjectID) == nil)
        #expect(world.contains(survivor))
    }

    @Test func nonVersionEntitySurvivesAll() throws {
        let world = World(design: design, version: emptyVersion)
        let survivor = world.spawn(TestComponent(text: "persistent"))

        // empty → content
        world.setVersion(versionWithTwo)
        #expect(world.contains(survivor))

        // content → mutated
        world.setVersion(versionWithMutation)
        #expect(world.contains(survivor))

        // mutated → removed
        world.setVersion(versionWithRemoval)
        #expect(world.contains(survivor))

        // removed → empty
        world.setVersion(emptyVersion)
        #expect(world.contains(survivor))
    }

    @Test func nonVersionEntitiesNeverGetObjectTouched() throws {
        let world = World(design: design, version: versionWithTwo)
        let survivor: RuntimeEntity = world.spawn()

        world.setVersion(versionWithMutation)
        #expect(!survivor.contains(ObjectTouched.self))
    }

    // MARK: - ObjectID to RuntimeID mapping

    @Test func newEntities() throws {
        let world = World(design: design, version: emptyVersion)
        #expect(world.entities.count == 0)

        world.setVersion(versionWithTwo)
        #expect(world.entities.count == 2)

        let e1 = try #require(world.entity(firstObjectID))
        let e2 = try #require(world.entity(secondObjectID))

        #expect(e1.objectID == firstObjectID)
        #expect(e2.objectID == secondObjectID)

        #expect(e1.contains(ObjectTouched.self))
        #expect(e2.contains(ObjectTouched.self))

        let snap1: ObjectReference = try #require(e1.component())
        let snap2: ObjectReference = try #require(e2.component())
        
        #expect(snap1.versionID == versionWithTwo[firstObjectID]?.versionID)
        #expect(snap2.versionID == versionWithTwo[secondObjectID]?.versionID)
    }

    @Test func sameVersionPreservesEntities() throws {
        let world = World(design: design, version: versionWithTwo)

        let e1Before = try #require(world.entity(firstObjectID))
        let e2Before = try #require(world.entity(secondObjectID))

        world.setVersion(versionWithTwo)  // same composite version again
        let e1After = try #require(world.entity(firstObjectID))
        let e2After = try #require(world.entity(secondObjectID))

        #expect(e1Before.runtimeID == e1After.runtimeID)
        #expect(e2Before.runtimeID == e2After.runtimeID)

        // clear touch flag
        #expect(!e1After.contains(ObjectTouched.self))
        #expect(!e2After.contains(ObjectTouched.self))
    }

    // MARK: - Removal

    @Test func removedObjectEntityIsDespawned() throws {
        let world = World(design: design, version: versionWithTwo)
        let e1 = try #require(world.entity(firstObjectID))
        let e2 = try #require(world.entity(secondObjectID))

        #expect(world.entity(firstObjectID) != nil)
        #expect(world.entity(secondObjectID) != nil)

        world.setVersion(versionWithRemoval)
        #expect(world.entity(firstObjectID) != nil)
        #expect(world.entity(secondObjectID) == nil)
        #expect(world.contains(e1.runtimeID))
        #expect(!world.contains(e2.runtimeID))
    }

    // MARK: - Mutation

    @Test func mutationPreservesEntities() throws {
        let world = World(design: design, version: versionWithTwo)
        let changed = try #require(world.entity(firstObjectID))
        let unchanged = try #require(world.entity(secondObjectID))

        world.setVersion(versionWithMutation)

        #expect(world.contains(changed.runtimeID))
        #expect(world.contains(unchanged.runtimeID))
        
        #expect(changed.objectID == firstObjectID)
        #expect(unchanged.objectID == secondObjectID)
    }
    
    @Test func mutationTouchesChanged() throws {
        let world = World(design: design, version: versionWithTwo)
        let changed = try #require(world.entity(firstObjectID))
        let unchanged = try #require(world.entity(secondObjectID))

        world.setVersion(versionWithMutation)

        #expect(changed.contains(ObjectTouched.self))
        #expect(!unchanged.contains(ObjectTouched.self))
    }

    @Test func mutationIdentityBehaviour() throws {
        let world = World(design: design, version: versionWithTwo)
        let changed = try #require(world.entity(firstObjectID))
        let unchanged = try #require(world.entity(secondObjectID))

        let changedSnapBefore: ObjectReference = try #require(changed.component())
        let unchangedSnapBefore: ObjectReference = try #require(unchanged.component())

        world.setVersion(versionWithMutation)

        let changedSnapAfter: ObjectReference = try #require(changed.component())
        let unchangedSnapAfter: ObjectReference = try #require(unchanged.component())

        #expect(changed.objectID == firstObjectID)
        #expect(unchanged.objectID == secondObjectID)
        
        #expect(changedSnapBefore.versionID != changedSnapAfter.versionID)
        #expect(unchangedSnapBefore.versionID == unchangedSnapAfter.versionID)
    }

    @Test func preserveRelationships() throws {
        // Current limitation: mutation despawns the old entity, so any
        // `RepresentationOf` relationship pointing to it is cascade-removed.
        let world = World(design: design, version: versionWithTwo)
        let first = try #require(world.entity(firstObjectID))
        let second = try #require(world.entity(secondObjectID))

        let rep1: RuntimeEntity = world.spawn()
        rep1.relate(RepresentationOf(), to: first)
        let rep2: RuntimeEntity = world.spawn()
        rep2.relate(RepresentationOf(), to: second)

        world.setVersion(versionWithMutation)

        #expect(rep1.target(RepresentationOf.self)?.runtimeID == first.runtimeID)
        #expect(rep2.target(RepresentationOf.self)?.runtimeID == second.runtimeID)
    }
}
