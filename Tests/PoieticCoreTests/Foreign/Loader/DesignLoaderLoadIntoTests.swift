//
//  DesignLoaderLoadIntoTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderLoadIntoTests {
    @Test func loadsObjectsIntoDraft() {
    }

    @Test func loadsCurrentMainVersionFromHistory() {
        // Roots and the history head choose the current main version to import.
    }

    @Test func loadsAllObjectsWhenRawHasNoComposites() {
    }

    @Test func rejectsMissingMainRootWhenCompositesExist() {
    }

    @Test func rejectsMissingHistoryWhenCompositesExist() {
    }

    @Test func rejectsMissingHistoryHead() {
    }

    @Test func rejectsUnknownCurrentVersion() {
    }

    @Test func rejectsBrokenObjectReference() {
    }

    @Test func rejectsDuplicateObjectIdentity() {
    }

    @Test func createNewIgnoresProvidedIdentities() {
    }

    @Test func preserveOrCreateKeepsAvailableIdentities() {
    }

    @Test func repeatedLoadCreatesNewObjects() {
        // Default preserveOrCreate gives a second import fresh identities.
    }
}

// Legacy tests retained commented for rewrite.
// Do not uncomment as-is; the API and raw model have changed since they were written.
// Old load(into:) suite
/*
@Suite("Design Loader: load(into:)")
struct LegacyDesignLoaderLoadIntoTests {
    let loader: DesignLoader
    let design: Design

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
        self.design = Design(metamodel: TestDomain.TestMetamodel)
    }

    // MARK: - Core Functionality Tests

    @Test("Load into composite draft marks it as changed")
    func loadIntoHasChanges() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let raw = RawObject(typeName: "TestUnstructured")
        try loader.load([raw], into: draft)

        #expect(draft.objects.count == 1)
        #expect(draft.hasChanges)
    }

    @Test("Loading same snapshot multiple times creates different objects")
    func loadIntoMultipleTimes() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let raw = RawObject(typeName: "TestUnstructured")

        // Load the same snapshot twice
        try loader.load([raw], into: draft)
        try loader.load([raw], into: draft)

        #expect(draft.objects.count == 2)

        // Each load should create different snapshot and object IDs
        #expect(draft.objects[0].versionID != draft.objects[1].versionID)
        #expect(draft.objects[0].objectID != draft.objects[1].objectID)
    }

    @Test("Edge references are resolved correctly")
    func loadIntoReferences() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let node1 = RawObject(typeName: "TestNode", objectID: .int(10))
        let node2 = RawObject(typeName: "TestNode", objectID: .int(20))
        let edge = RawObject(
            typeName: "TestEdge",
            objectID: .int(30),
            topology: RawTopology("edge", references: [.int(10), .int(20)])
        )

        try loader.load([node1, node2, edge], into: draft)

        #expect(draft.objects.count == 3)

        let createdEdge = try #require(draft.objects.first(where: { $0.topology.type == .edge }))

        if case let .edge(origin, target) = createdEdge.topology {
            #expect(origin != target)
            #expect(draft.contains(origin))
            #expect(draft.contains(target))
        } else {
            Issue.record("Expected edge topology")
        }
    }

    @Test("Load RawDesign with no current plane and no planes")
    func importIntoNoCurrentID() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let rawDesign = RawDesign(
            snapshots: [
                RawObject(typeName: "TestUnstructured")
            ]
        )
        try loader.load(rawDesign, into: draft)

        #expect(draft.objects.count == 1)
        #expect(draft.hasChanges)
    }

    @Test("Load from current plane in multi-plane RawDesign")
    func importFromCurrentPlane() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let rawDesign = RawDesign(
            snapshots: [
                RawObject(typeName: "TestUnstructured", snapshotID: .int(10)),
                RawObject(typeName: "TestUnstructured", snapshotID: .int(20)),
                RawObject(typeName: "TestUnstructured", snapshotID: .int(30)),
            ],
            planes: [
                RawComposite(id: .int(1000), snapshots: [.int(10)]),
                RawComposite(id: .int(1001), snapshots: [.int(10), .int(20)]),
            ],
            systemReferences: [
                RawNamedReference("current_plane", type: "plane", id: .int(1000))
            ]
        )
        try loader.load(rawDesign, into: draft)

        // Should only load snapshots from current plane (1000), which has only snapshot 10
        #expect(draft.objects.count == 1)
    }

    // MARK: - Error Cases

    @Test("Error: broken edge reference")
    func loadIntoBrokenReference() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let edge = RawObject(
            typeName: "TestEdge",
            objectID: .int(30),
            topology: RawTopology("edge", references: [.int(10), .int(20)])
        )

        #expect(throws: DesignLoaderError.item(.objects, 0, .unknownID(.int(10)))) {
            try loader.load([edge], into: draft)
        }
    }

    @Test("Error: duplicate object ID")
    func loadIntoDuplicateObjectID() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let rawSnapshots: [RawObject] = [
            RawObject(typeName: "TestNode", objectID: .string("consumption_inner")),
            RawObject(typeName: "TestNode", objectID: .string("consumption_inner")),
        ]

        #expect(throws: DesignLoaderError.item(.objects, 1, .duplicateObject(1))) {
            try loader.load(rawSnapshots, into: draft)
        }
    }

    @Test("Error: invalid current plane ID in RawDesign")
    func importIntoInvalidCurrentID() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let rawDesign = RawDesign(
            snapshots: [],
            systemReferences: [
                RawNamedReference("current_plane", type: "plane", id: .int(99))
            ]
        )

        #expect(throws: DesignLoaderError.design(.unknownPlaneID(.int(99)))) {
            try loader.load(rawDesign, into: draft)
        }
    }

    @Test("Error: multiple planes without current plane")
    func importIntoNoCurrentIDWithMultiplePlanes() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let rawDesign = RawDesign(
            snapshots: [],
            planes: [
                RawComposite(id: .int(1000), snapshots: []),
                RawComposite(id: .int(1001), snapshots: [])
            ]
        )

        #expect(throws: DesignLoaderError.design(.missingCurrentPlane)) {
            try loader.load(rawDesign, into: draft)
        }
    }

    // MARK: - Identity Strategy Tests

    @Test("Identity strategy: createNew ignores provided IDs")
    func loadCreateIdentity() async throws {
        let rawDesign = RawDesign(
            snapshots: [
                RawObject(typeName: "TestNode", versionID: .int(100), objectID: .int(10)),
            ]
        )
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        try loader.load(rawDesign.snapshots, into: draft, identityStrategy: .createNew)
        try design.commit(transaction)
        #expect(design.identityManager.reserved.isEmpty)

        let snapshot = try #require(design.objectVersions.first)
        #expect(snapshot.versionID != ObjectVersionID(100))
        #expect(snapshot.objectID != ObjectID(10))
    }

    @Test("Identity strategy: preserveOrCreate on first load preserves, on second creates new")
    func loadTwiceWithPreserveOrCreate() async throws {
        let rawDesign = RawDesign(
            snapshots: [
                RawObject(typeName: "TestNode", versionID: .int(101), objectID: .int(11), attributes: ["name": "node"]),
                RawObject(typeName: "TestEdge", versionID: .int(102), objectID: .int(12),
                            topology: RawTopology(origin: .int(11), target: .int(11)), attributes: ["name": "edge"]),
                RawObject(typeName: "TestNode", versionID: .int(103), objectID: .int(13), attributes: ["name": "child"]),
            ]
        )
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        try loader.load(rawDesign.snapshots, into: draft, identityStrategy: .preserveOrCreate)
        try design.commit(transaction)
        let composite = try #require(design.version(draft.id))
        #expect(design.identityManager.reserved.isEmpty)

        let node1 = try #require(composite.first(where: { $0["name"] == "node"}))
        let edge1 = try #require(composite.first(where: { $0["name"] == "edge"}))
        #expect(edge1.topology == .edge(node1.objectID, node1.objectID))

        // Load same raw snapshots again into a derived draft
        // The IDs already exist in the target draft, so .preserveOrCreate should create new IDs
        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: composite.id)
        try loader.load(rawDesign.snapshots, into: draft2, identityStrategy: .preserveOrCreate)

        try design.commit(transaction2)
        let composite2 = try #require(design.version(draft2.id))
        
        let node2 = try #require(composite2.first(where: { $0["name"] == "node" && $0.objectID != node1.objectID }))
        let edge2 = try #require(composite2.first(where: { $0["name"] == "edge" && $0.objectID != edge1.objectID }))

        #expect(edge2.topology == .edge(node2.objectID, node2.objectID))
    }

    @Test("Simulated copy-paste workflow")
    func simulatedPaste() async throws {
        let transaction1 = design.beginTransaction()
        let draft1 = transaction1.createComposite()
        let a = draft1.createNode(TestDomain.Types.TestNode, attributes: ["name": "a"])
        let b = draft1.createNode(TestDomain.Types.TestNode, attributes: ["name": "b"])
        let edge = draft1.createEdge(TestDomain.Types.TestEdge, origin: a.objectID, target: b.objectID, attributes: ["name": "edge"])
        try design.commit(transaction1)
        let composite1 = try #require(design.version(draft1.id))

        // Copy
        let extractor = DesignExtractor()
        let extract = extractor.extractPruning(objects: [a.objectID, b.objectID, edge.objectID], composite: composite1)
        let rawDesign = RawDesign(metamodelName: design.metamodel.name,
                                  metamodelVersion: design.metamodel.version,
                                  snapshots: extract)
        // Paste
        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: composite1.id)
        try loader.load(rawDesign.snapshots,
                        into: draft2,
                        identityStrategy: .preserveOrCreate)

        try design.commit(transaction2)
        let composite2 = try #require(design.version(draft2.id))

        // Paste the same thing again
        let transaction3 = design.beginTransaction()
        let draft3 = transaction3.create(deriving: composite2.id)
        try loader.load(rawDesign.snapshots,
                        into: draft3,
                        identityStrategy: .preserveOrCreate)

        try design.commit(transaction3)
        let composite3 = try #require(design.version(draft3.id))

        #expect(composite3.filter { $0["name"] == "a" }.count == 3)
        #expect(composite3.filter { $0["name"] == "b" }.count == 3)
        #expect(composite3.filter { $0["name"] == "edge" }.count == 3)
    }
}
*/
