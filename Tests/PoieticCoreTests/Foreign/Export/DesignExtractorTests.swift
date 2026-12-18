//
//  DesignExtractorTests.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 10/05/2025.
//

import Testing
@testable import PoieticCore

@Suite struct DesignExtractorTests {
    // FIXME(tests): Legacy exporter tests retained commented for rewrite.
    // They use the previous raw shape and direct cursor/list mutation.
    // Rewrite against the current RawDesign/RawHistory.
    // See dev/analysis/Foreign-Test-Reorganisation.md.
    /*
    @Test func exportEmptyDesign() async throws {
        let design = Design()
        let exporter = DesignExtractor()
        let raw = exporter.extract(design)
        #expect(raw.metamodelName == nil)
        #expect(raw.metamodelVersion == nil)
        #expect(raw.objects.isEmpty)
        #expect(raw.composites.isEmpty)
        #expect(raw.userReferences.isEmpty)
        #expect(raw.userLists.isEmpty)
        #expect(raw.systemReferences.isEmpty)
        #expect(raw.systemLists.isEmpty)
    }
    @Test func exportSomeDesign() async throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)

        let first = CompositeVersion(compositeID: 11, versionID: 1000, objects: [])
        design.unsafeInsert(first)
        let _ = design.beginTransaction().create(deriving: first.id)
        let unstructured = ObjectVersion(type: TestDomain.Types.TestUnstructured, versionID: 100, objectID: 10)
        let node1 = ObjectVersion(type: TestDomain.Types.TestNode, versionID: 101, objectID: 11)
        let node2 = ObjectVersion(type: TestDomain.Types.TestNode, versionID: 102, objectID: 12)
        let edge = ObjectVersion(type: TestDomain.Types.TestEdge, versionID: 103, objectID: 13, topology: .edge(node1.objectID, node2.objectID))
        let composite = CompositeVersion(compositeID: 1, versionID: 1001,
                                objects: [unstructured, node1, node2, edge ])
        design.unsafeInsert(composite)
        design.currentVersionID = composite.id
        design.undoList = [first.id]

        
        let exporter = DesignExtractor()
        let raw: RawDesign = exporter.extract(design)

        #expect(raw.metamodelName == TestDomain.TestMetamodel.name)
        #expect(raw.metamodelVersion == nil)
        #expect(raw.objects.count == 4)
        #expect(raw.composites.count == 2)
        #expect(raw.userReferences.isEmpty)
        #expect(raw.userLists.isEmpty)

        #expect(raw.systemReferences.count == 1)
        let currentRef = try #require(raw.systemReferences.first)
        #expect(currentRef.name == "current_plane")
        #expect(currentRef.type == "plane")
        #expect(currentRef.id == .id(composite.id))

        #expect(raw.systemLists.count == 1)
        let undoRefList: RawNamedList = try #require(raw.systemLists.first { $0.name == "undo"} )
        #expect(undoRefList.itemType == "plane")
        #expect(undoRefList.ids == [.id(first.id)])
        
        let rawPlane: RawComposite = try #require(raw.planes.first {$0.id == .id(composite.id)})
        #expect(rawPlane.members.count == 4)
        #expect(rawPlane.members == [.id(unstructured.versionID),
                                       .id(node1.versionID),
                                       .id(node2.versionID),
                                       .id(edge.versionID)])
    }
    
    */
    
    @Test func exportsEmptyDesign() {
    }

    @Test func exportsDesignMetadata() {
    }

    @Test func exportsObjectsAndComposites() {
    }

    @Test func exportsHistory() {
        // History point IDs, bases, state, head and redo are exported.
    }

    @Test func exportsRoots() {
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
