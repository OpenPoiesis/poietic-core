//
//  DesignExtractorTests.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 10/05/2025.
//

import Testing
@testable import PoieticCore

@Suite struct DesignExtractorTests {
    
    @Test func exportsEmptyDesign() {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let raw = DesignExtractor().extract(design)

        #expect(raw.metamodelName == TestDomain.TestMetamodel.name)
        #expect(raw.metamodelVersion == TestDomain.TestMetamodel.version)
        #expect(raw.objects.isEmpty)
        #expect(raw.composites.isEmpty)
        #expect(raw.roots.isEmpty)
        #expect(raw.history?.points.isEmpty == true)
        #expect(raw.history?.head == nil)
        #expect(raw.history?.redo.isEmpty == true)
    }

    @Test func exportsDesignMetadata() {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let extractor = DesignExtractor()

        let raw = extractor.extract(design)
        #expect(raw.metamodelName == TestDomain.TestMetamodel.name)
        #expect(raw.metamodelVersion == TestDomain.TestMetamodel.version)

        let stub = extractor.extractStub(design)
        #expect(stub.metamodelName == TestDomain.TestMetamodel.name)
        #expect(stub.metamodelVersion == TestDomain.TestMetamodel.version)
        #expect(stub.objects.isEmpty)
        #expect(stub.composites.isEmpty)
        #expect(stub.roots.isEmpty)
        #expect(stub.history == nil)
    }

    @Test func exportsObjectsAndComposites() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        draft.create(TestDomain.Types.TestNode,
                     objectID: ObjectID(10),
                     versionID: ObjectVersionID(100),
                     topology: .node,
                     attributes: ["name": Variant("node a")])
        draft.create(TestDomain.Types.TestNode,
                     objectID: ObjectID(11),
                     versionID: ObjectVersionID(101),
                     topology: .node)
        draft.create(TestDomain.Types.TestEdge,
                     objectID: ObjectID(12),
                     versionID: ObjectVersionID(102),
                     topology: .edge(ObjectID(10), ObjectID(11)))
        try design.commit(transaction)

        let raw = DesignExtractor().extract(design)

        #expect(raw.objects.count == 3)
        let nodeA = try #require(raw.objects.first(where: { $0.versionID == .id(100) }))
        #expect(nodeA.typeName == "TestNode")
        #expect(nodeA.objectID == .id(10))
        #expect(nodeA.topology == RawTopology("node"))
        #expect(nodeA.attributes["name"] == Variant("node a"))

        let edge = try #require(raw.objects.first(where: { $0.versionID == .id(102) }))
        #expect(edge.typeName == "TestEdge")
        #expect(edge.objectID == .id(12))
        #expect(edge.topology == RawTopology("edge", references: [.id(10), .id(11)]))

        #expect(raw.composites.count == 1)
        let rawComposite = try #require(raw.composites.first)
        #expect(rawComposite.compositeID == .id(draft.compositeID))
        #expect(rawComposite.versionID == .id(draft.id))
        #expect(Set(rawComposite.members) == Set<RawEntityID>([.id(100), .id(101), .id(102)]))
    }

    @Test func exportsHistory() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)

        let transaction1 = design.beginTransaction()
        let draft1 = transaction1.createComposite()
        try design.commit(transaction1)
        let firstVersionID = draft1.id

        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: firstVersionID)
        try design.commit(transaction2)
        let secondVersionID = draft2.id

        #expect(design.undo())

        let raw = DesignExtractor().extract(design)
        let history = try #require(raw.history)

        #expect(history.points.count == 2)
        #expect(history.points.map(\.sequence) == [1, 2])
        #expect(history.points[0].base == nil)
        #expect(history.points[1].base == history.points[0].id)
        #expect(history.points[0].state == [.id(firstVersionID)])
        #expect(history.points[1].state == [.id(secondVersionID)])
        #expect(history.head == history.points[0].id)
        #expect(history.redo == [try #require(history.points[1].id)])
    }

    @Test func exportsRoots() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(200), compositeID: .id(20)),
                RawComposite(versionID: .id(201), compositeID: .id(21))
            ],
            roots: [
                "main": .id(20),
                "library": .id(21)
            ]
        )
        let design = try DesignLoader(metamodel: TestDomain.TestMetamodel).load(raw)
        let extracted = DesignExtractor().extract(design)

        #expect(extracted.roots.count == 2)
        #expect(extracted.roots["main"] == .id(20))
        #expect(extracted.roots["library"] == .id(21))
    }

    @Test func extractPruning() async throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let parent = ObjectVersion(type: TestDomain.Types.TestUnstructured, versionID: 100, objectID: 10)
        let child = ObjectVersion(type: TestDomain.Types.TestUnstructured, versionID: 101, objectID: 11)
        let node1 = ObjectVersion(type: TestDomain.Types.TestNode, versionID: 102, objectID: 12)
        let node2 = ObjectVersion(type: TestDomain.Types.TestNode, versionID: 103, objectID: 13)
        let edge = ObjectVersion(type: TestDomain.Types.TestEdge, versionID: 104, objectID: 14, topology: .edge(node1.objectID, node2.objectID))
        let composite = CompositeVersion(compositeID: 1, versionID: 1001,
                                objects: [parent, child, node1, node2, edge ])
        design.unsafeInsert(composite)

        let extractor = DesignExtractor()

        let extract1: [RawObject] = extractor.extractPruning(objects: [node1.objectID, node2.objectID, edge.objectID], composite: composite)
        #expect(extract1.map { $0.objectID } == [.id(node1.objectID),
                                                 .id(node2.objectID),
                                                 .id(edge.objectID)])

        let extract2: [RawObject] = extractor.extractPruning(objects: [node1.objectID,
                                                          edge.objectID], composite: composite)
        #expect(extract2.map { $0.objectID } == [.id(node1.objectID)])

        let extract3: [RawObject] = extractor.extractPruning(objects: [edge.objectID], composite: composite)
        #expect(extract3.map { $0.objectID } == [])
    }

}
