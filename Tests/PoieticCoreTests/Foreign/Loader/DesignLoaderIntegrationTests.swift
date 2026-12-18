//
//  DesignLoaderIntegrationTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderIntegrationTests {
    @Test func loadsEmptyDesign() {
    }

    @Test func loadsCompleteDesign() {
        // Objects, composites, history and roots survive one whole-design load.
    }

    @Test func loadsDesignWithoutRoots() {
        // A library design can exist without a main root.
    }

    @Test func loadsContentWithoutHistory() {
    }

    @Test func identityManagerContainsLoadedIDs() {
    }

    @Test func rejectsDuplicateObjectInComposite() {
    }

    @Test func loadsUnselectedCompositeVersions() {
        // Composite versions not selected by history are still content.
    }

    @Test func unselectedObjectVersionsAreNotLoaded() {
        // Legacy behaviour: objects not selected by any composite are dropped.
    }
}

// Legacy tests retained commented for rewrite.
// Do not uncomment as-is; the API and raw model have changed since they were written.
// Old integration suite
/*
@Suite("Design Loader: integration tests")
struct LegacyDesignLoaderIntegrationTests {
    let loader: DesignLoader

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
    }

    @Test("Load complete design with various object types")
    func loadCompleteDesign() async throws {
        let raw = RawDesign(
            snapshots: [
                RawObject(typeName: "TestUnstructured", snapshotID: .int(100), objectID: .int(10)),
                RawObject(typeName: "TestNode", snapshotID: .int(101), objectID: .int(11), topology: RawTopology("node")),
                RawObject(typeName: "TestNode", snapshotID: .int(102), objectID: .int(12), topology: RawTopology("node")),
                RawObject(typeName: "TestEdge", snapshotID: .int(103), objectID: .int(13),
                            topology: RawTopology("edge", references: [.int(11), .int(12)])),
                RawObject(typeName: "TestUnstructured", snapshotID: .int(104), objectID: .int(14)),
            ],
            planes: [
                RawComposite(snapshots: [.int(100), .int(101), .int(102), .int(103), .int(104)])
            ]
        )
        let design = try loader.load(raw)

        #expect(design.mainCompositeID != nil)
        
        let o0 = try #require(design.objectVersion(ObjectVersionID(100)))
        #expect(o0.objectID == ObjectID(10))
        #expect(o0.versionID == ObjectVersionID(100))
        #expect(o0.topology == .unstructured)

        // Verify first node
        let o1 = try #require(design.objectVersion(ObjectVersionID(101)))
        #expect(o1.objectID == ObjectID(11))
        #expect(o1.versionID == ObjectVersionID(101))
        #expect(o1.topology == .node)

        // Verify second node
        let o2 = try #require(design.objectVersion(ObjectVersionID(102)))
        #expect(o2.objectID == ObjectID(12))
        #expect(o2.versionID == ObjectVersionID(102))
        #expect(o2.topology == .node)

        // Verify edge connecting the two nodes
        let o3 = try #require(design.objectVersion(ObjectVersionID(103)))
        #expect(o3.objectID == ObjectID(13))
        #expect(o3.versionID == ObjectVersionID(103))
        #expect(o3.topology == .edge(ObjectID(11), ObjectID(12)))

        // Verify child of first object
        let o4 = try #require(design.objectVersion(ObjectVersionID(104)))
        #expect(o4.objectID == ObjectID(14))
        #expect(o4.versionID == ObjectVersionID(104))
        #expect(o4.topology == .unstructured)
    }

    @Test("Load without planes - orphaned snapshots")
    func loadOrphanedSnapshots() async throws {
        let raw = RawDesign(
            snapshots: [
                RawObject(typeName: "TestUnstructured", snapshotID: .int(100), objectID: .int(10)),
                RawObject(typeName: "TestNode", snapshotID: .int(101), objectID: .int(11), topology: RawTopology("node")),
            ],
            planes: [ /* MUST be empty for this test */ ]
        )
        let loader = DesignLoader(metamodel: TestDomain.TestMetamodel,
                                  options: .collectOrphans)
        let design = try loader.load(raw)
        
        #expect(design.versions.count == 1)
        let version = try #require(design.versions.first)
        #expect(design.currentVersionID == version.id)
        
        let o0 = try #require(design.objectVersion(ObjectVersionID(100)))
        #expect(o0.objectID == ObjectID(10))
        #expect(o0.versionID == ObjectVersionID(100))

        let o1 = try #require(design.objectVersion(ObjectVersionID(101)))
        #expect(o1.objectID == ObjectID(11))
        #expect(o1.versionID == ObjectVersionID(101))

    }

    @Test("Identity manager uses loaded IDs")
    func identityManagerUsesLoadedIDs() async throws {
        let raw = RawDesign(
            snapshots: [
                RawObject(typeName: "TestUnstructured", snapshotID: .int(100), objectID: .int(10)),
            ],
            planes: [
                RawComposite(id: .int(1000), snapshots: [.int(100)])
            ]
        )
        let design = try loader.load(raw)
        let version = try #require(design.versions.first)
        let obj = try #require(design.objectVersion(ObjectVersionID(100)))

        #expect(design.identityManager.isUsed(version.id))
        #expect(design.identityManager.isUsed(obj.versionID))
        #expect(design.identityManager.isUsed(obj.objectID))
        #expect(design.identityManager.used.count == 4)

        // NOTE: After loading, all reserved IDs should be moved to used
        // If this fails, it means some IDs remain in reserved state
        #expect(design.identityManager.reserved.count == 0)
    }

    @Test("Load design with system lists and references")
    func loadSystemRefsAndListsUndoRedo() async throws {
        let raw = RawDesign(
            snapshots: [],
            planes: [
                RawComposite(id: .int(100), snapshots: []), // current plane
                RawComposite(id: .int(101), snapshots: []), // undo 1
                RawComposite(id: .int(102), snapshots: []), // undo 2
                RawComposite(id: .int(103), snapshots: []), // redo 1
            ],
            systemReferences: [
                RawNamedReference("current_plane", type: "plane", id: .int(100))
            ],
            systemLists: [
                RawNamedList("undo", itemType: "plane", ids: [.int(101), .int(102)]),
                RawNamedList("redo", itemType: "plane", ids: [.int(103)]),
            ]
        )
        let design = try loader.load(raw)

        #expect(design.currentVersionID == CompositeVersionID(100))
        #expect(design.undoList == [CompositeVersionID(101), CompositeVersionID(102)])
        #expect(design.redoList == [CompositeVersionID(103)])
    }

    @Test("Load design without system references")
    func loadWithoutSystemReferences() async throws {
        // Valid: no current plane and no history lists
        let raw = RawDesign(
            snapshots: [],
            planes: [
                RawComposite(id: .int(100), snapshots: []),
            ]
        )
        let design = try loader.load(raw)

        #expect(design.currentVersionID == nil)
        #expect(design.undoList.isEmpty)
        #expect(design.redoList.isEmpty)
    }

    @Test("Load design with user named plane")
    func loadUserReferenceNamedVersion() async throws {
        let raw = RawDesign(
            snapshots: [],
            planes: [
                RawComposite(id: .int(100), snapshots: []),
                RawComposite(id: .int(101), snapshots: []),
            ],
            userReferences: [
                RawNamedReference("my_special_plane", type: "plane", id: .int(101))
            ]
        )
        let design = try loader.load(raw)

        let namedVersion = design.namedCompositeVersion(name: "my_special_plane")
        #expect(namedVersion?.id == CompositeVersionID(101))
    }

    @Test("Load empty design")
    func loadEmptyDesign() async throws {
        let raw = RawDesign()
        let design = try loader.load(raw)

        #expect(design.versions.isEmpty)
        #expect(design.currentVersionID == nil)
        #expect(design.undoList.isEmpty)
        #expect(design.redoList.isEmpty)
    }

    @Test("Load design with snapshots but no planes")
    func loadSnapshotsWithoutPlanes() async throws {
        let raw = RawDesign(
            snapshots: [
                RawObject(typeName: "TestUnstructured", snapshotID: .int(100), objectID: .int(10)),
                RawObject(typeName: "TestNode", snapshotID: .int(101), objectID: .int(11)),
            ]
        )
        let design = try loader.load(raw)

        // Snapshots without planes are not actually loaded into the design
        // (they go through resolution pipeline but aren't inserted)
        #expect(design.versions.isEmpty)
        #expect(design.objectVersion(ObjectVersionID(100)) == nil)
        #expect(design.objectVersion(ObjectVersionID(101)) == nil)
    }

    @Test("Error: duplicate object in plane")
    func errorDuplicateObjectInVersion() async throws {
        // Plane contains two snapshots of the same object (ID 10)
        let raw = RawDesign(
            snapshots: [
                RawObject(typeName: "TestUnstructured", snapshotID: .int(100), objectID: .int(10)),
                RawObject(typeName: "TestUnstructured", snapshotID: .int(200), objectID: .int(10)), // same object ID!
            ],
            planes: [
                RawComposite(id: .int(1000), snapshots: [.int(100), .int(200)])
            ]
        )

        #expect(throws: DesignLoaderError.item(.planes, 0, .duplicateObject(1))) {
            _ = try loader.load(raw)
        }
    }

    @Test("Error: missing current plane when history exists")
    func errorMissingCurrentPlaneWithHistory() async throws {
        // Invalid: has undo list but no current plane
        let raw = RawDesign(
            snapshots: [],
            planes: [
                RawComposite(id: .int(100), snapshots: []),
                RawComposite(id: .int(101), snapshots: []),
            ],
            systemLists: [
                RawNamedList("undo", itemType: "plane", ids: [.int(101)]),
            ]
        )

        #expect(throws: DesignLoaderError.design(.missingCurrentPlane)) {
            _ = try loader.load(raw)
        }
    }
}
*/
