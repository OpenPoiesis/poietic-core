//
//  DesignLoaderIntegrationTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderIntegrationTests {
    let loader: DesignLoader

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
    }

    @Test func loadsEmptyDesign() throws {
        let design = try loader.load(RawDesign())

        #expect(design.isEmpty)
        #expect(design.roots.isEmpty)
        #expect(design.objectVersions.isEmpty)
        #expect(design.composites.isEmpty)
        #expect(design.compositeVersions.isEmpty)
        #expect(design.mainCompositeID == nil)
        #expect(design.currentVersionID == nil)
        #expect(!design.canUndo)
        #expect(!design.canRedo)
    }

    @Test func loadsCompleteDesign() throws {
        // Objects, composites, history and roots survive one whole-design load.
        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestUnstructured",
                          versionID: .id(100),
                          objectID: .id(10),
                          topology: RawTopology("unstructured")),
                RawObject(typeName: "TestNode",
                          versionID: .id(101),
                          objectID: .id(11),
                          topology: RawTopology("node")),
                RawObject(typeName: "TestNode",
                          versionID: .id(102),
                          objectID: .id(12),
                          topology: RawTopology("node")),
                RawObject(typeName: "TestEdge",
                          versionID: .id(103),
                          objectID: .id(13),
                          topology: RawTopology("edge", references: [.id(11), .id(12)]))
            ],
            composites: [
                RawComposite(versionID: .id(200),
                             compositeID: .id(20),
                             members: [.id(100), .id(101), .id(102), .id(103)]),
                RawComposite(versionID: .id(201),
                             compositeID: .id(20),
                             members: [.id(100), .id(101), .id(102), .id(103)])
            ],
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(300), sequence: 1, state: [.id(200)]),
                    RawHistoryPoint(id: .id(301), sequence: 2, base: .id(300), state: [.id(201)]),
                    RawHistoryPoint(id: .id(302), sequence: 3, base: .id(301), state: [.id(200)])
                ],
                head: .id(301),
                redo: [.id(302)]
            ),
            roots: ["main": .id(20)]
        )
        let design = try loader.load(raw)

        #expect(design.mainCompositeID == 20)
        #expect(design.roots["main"]?.compositeID == 20)
        #expect(design.objectVersions.count == 4)
        #expect(design.composites.count == 1)
        #expect(design.compositeVersions.count == 2)
        #expect(design.compositeVersion(200)?.objects.count == 4)
        #expect(design.compositeVersion(201)?.objects.count == 4)

        let edge = try #require(design.objectVersion(ObjectVersionID(103)))
        #expect(edge.topology == .edge(ObjectID(11), ObjectID(12)))

        #expect(design.currentVersionID == 201)
        #expect(design.canUndo)
        #expect(design.canRedo)

        #expect(design.undo())
        #expect(design.currentVersionID == 200)
        #expect(design.redo())
        #expect(design.currentVersionID == 201)
    }

    @Test func loadsDesignWithoutRoots() throws {
        // A library design can exist without a main root.
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(200), compositeID: .id(20)),
                RawComposite(versionID: .id(201), compositeID: .id(20))
            ],
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(300), sequence: 1, state: [.id(200)]),
                    RawHistoryPoint(id: .id(301), sequence: 2, base: .id(300), state: [.id(201)])
                ],
                head: .id(301),
                redo: []
            )
        )
        let design = try loader.load(raw)

        #expect(design.roots.isEmpty)
        #expect(design.mainCompositeID == nil)
        #expect(design.compositeVersions.count == 2)
        #expect(design.currentVersionID == nil)
        #expect(design.canUndo)
        #expect(!design.canRedo)
    }

    @Test func loadsContentWithoutHistory() throws {
        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestUnstructured",
                          versionID: .id(100),
                          objectID: .id(10),
                          topology: RawTopology("unstructured"))
            ],
            composites: [
                RawComposite(versionID: .id(200),
                             compositeID: .id(20),
                             members: [.id(100)])
            ],
            roots: ["main": .id(20)]
        )
        let design = try loader.load(raw)

        #expect(design.mainCompositeID == 20)
        #expect(design.objectVersion(ObjectVersionID(100)) != nil)
        #expect(design.compositeVersion(200) != nil)
        #expect(design.currentVersionID == nil)
        #expect(!design.canUndo)
        #expect(!design.canRedo)
    }

    @Test func identityManagerContainsLoadedIDs() throws {
        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestUnstructured",
                          versionID: .id(100),
                          objectID: .id(10),
                          topology: RawTopology("unstructured"))
            ],
            composites: [
                RawComposite(versionID: .id(200),
                             compositeID: .id(20),
                             members: [.id(100)])
            ],
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(300), sequence: 1, state: [.id(200)])],
                head: .id(300),
                redo: []
            ),
            roots: ["main": .id(20)]
        )
        let design = try loader.load(raw)
        let manager = design.identityManager

        #expect(manager.isUsed(ObjectVersionID(100)))
        #expect(manager.isUsed(ObjectID(10)))
        #expect(manager.isUsed(CompositeVersionID(200)))
        #expect(manager.isUsed(CompositeID(20)))
        #expect(manager.isUsed(HistoryPointID(300)))

        #expect(!manager.isReserved(ObjectVersionID(100), type: .objectVersion))
        #expect(!manager.isReserved(ObjectID(10), type: .object))
        #expect(!manager.isReserved(CompositeVersionID(200), type: .compositeVersion))
        #expect(!manager.isReserved(CompositeID(20), type: .composite))
        #expect(!manager.isReserved(HistoryPointID(300), type: .historyPoint))
    }

    @Test func rejectsDuplicateObjectInComposite() throws {
        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestUnstructured", versionID: .id(100), objectID: .id(10)),
                RawObject(typeName: "TestUnstructured", versionID: .id(200), objectID: .id(10))
            ],
            composites: [
                RawComposite(versionID: .id(300),
                             compositeID: .id(30),
                             members: [.id(100), .id(200)])
            ],
            roots: ["main": .id(30)]
        )

        #expect(throws: DesignLoaderError.item(.composites, 0, .duplicateObject(1))) {
            _ = try loader.load(raw)
        }
    }

    @Test func loadsUnselectedCompositeVersions() throws {
        // Composite versions not selected by history are still content.
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(200), compositeID: .id(20)),
                RawComposite(versionID: .id(201), compositeID: .id(20))
            ],
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(300), sequence: 1, state: [.id(200)])],
                head: .id(300),
                redo: []
            ),
            roots: ["main": .id(20)]
        )
        let design = try loader.load(raw)

        #expect(design.compositeVersions.count == 2)
        #expect(design.compositeVersion(200) != nil)
        #expect(design.compositeVersion(201) != nil)
        #expect(design.currentVersionID == 200)
    }

    @Test func unselectedObjectVersionsAreNotLoaded() throws {
        // Legacy behaviour: objects not selected by any composite are dropped.
        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestUnstructured", versionID: .id(100), objectID: .id(10)),
                RawObject(typeName: "TestUnstructured", versionID: .id(101), objectID: .id(11))
            ],
            composites: [
                RawComposite(versionID: .id(200),
                             compositeID: .id(20),
                             members: [.id(100)])
            ],
            roots: ["main": .id(20)]
        )
        let design = try loader.load(raw)

        #expect(design.objectVersion(ObjectVersionID(100)) != nil)
        #expect(design.objectVersion(ObjectVersionID(101)) == nil)
        #expect(design.objectVersions.count == 1)
        #expect(design.compositeVersion(200)?.objects.count == 1)
    }

    @Test func loadsContentOnlyRawAsImplicitMainComposite() throws {
        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestUnstructured",
                          versionID: .id(100),
                          objectID: .id(10),
                          topology: RawTopology("unstructured")),
                RawObject(typeName: "TestNode",
                          versionID: .id(101),
                          objectID: .id(11),
                          topology: RawTopology("node"))
            ]
        )
        let design = try loader.load(raw)

        let mainID = try #require(design.mainCompositeID)
        #expect(design.roots["main"]?.compositeID == mainID)
        #expect(design.compositeVersions.count == 1)
        let version = try #require(design.compositeVersions.first)
        #expect(version.compositeID == mainID)
        #expect(version.objects.count == 2)
        #expect(design.currentVersionID == version.id)
        #expect(!design.canUndo)
        #expect(!design.canRedo)
        #expect(design.objectVersion(ObjectVersionID(100))?.objectID == 10)
        #expect(design.objectVersion(ObjectVersionID(101))?.objectID == 11)
        #expect(design.identityManager.isUsed(mainID))
        #expect(design.identityManager.isUsed(version.id))
    }

    @Test func contentOnlyInitialHistoryCanBeDisabled() throws {
        let loader = DesignLoader(metamodel: TestDomain.TestMetamodel,
                                  options: .noImplicitMainHistory)
        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestUnstructured",
                          versionID: .id(100),
                          objectID: .id(10))
            ]
        )
        let design = try loader.load(raw)

        #expect(design.mainCompositeID != nil)
        #expect(design.roots["main"]?.compositeID == design.mainCompositeID)
        #expect(design.compositeVersions.count == 1)
        #expect(design.currentVersionID == nil)
        #expect(!design.canUndo)
        #expect(!design.canRedo)
    }

    @Test func contentOnlyAcceptsEmptyHistory() throws {
        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestUnstructured",
                          versionID: .id(100),
                          objectID: .id(10))
            ],
            history: RawHistory(points: [], head: nil, redo: [])
        )
        let design = try loader.load(raw)

        #expect(design.mainCompositeID != nil)
        #expect(design.compositeVersions.count == 1)
        #expect(design.currentVersionID != nil)
    }

    @Test func contentOnlyRejectsRootsOrHistory() throws {
        let withRoot = RawDesign(
            objects: [RawObject(typeName: "TestUnstructured", versionID: .id(100), objectID: .id(10))],
            roots: ["main": .id(999)]
        )
        #expect(throws: DesignLoaderError.design(.contentOnlyWithRootsOrHistory)) {
            _ = try loader.load(withRoot)
        }

        let withHistory = RawDesign(
            objects: [RawObject(typeName: "TestUnstructured", versionID: .id(100), objectID: .id(10))],
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(300), sequence: 1)],
                head: .id(300),
                redo: []
            )
        )
        #expect(throws: DesignLoaderError.design(.contentOnlyWithRootsOrHistory)) {
            _ = try loader.load(withHistory)
        }
    }

    @Test func contentOnlyRejectsMultipleObjectVersions() throws {
        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestUnstructured", versionID: .id(100), objectID: .id(10)),
                RawObject(typeName: "TestUnstructured", versionID: .id(101), objectID: .id(10))
            ]
        )

        #expect(throws: DesignLoaderError.item(.composites, 0, .duplicateObject(1))) {
            _ = try loader.load(raw)
        }
    }

    @Test func contentOnlyUsesGeneratedObjectVersionIDsAsMembers() throws {
        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestUnstructured"),
                RawObject(typeName: "TestNode", topology: RawTopology("node"))
            ]
        )
        let design = try loader.load(raw)

        #expect(design.objectVersions.count == 2)
        #expect(design.compositeVersions.count == 1)
        #expect(design.compositeVersions.first?.objects.count == 2)
        #expect(design.currentVersionID != nil)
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
