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

    @Test func rejectsUnknownMetamodel() throws {
        let metamodel = Metamodel(name: "TestMetamodel", merging: TestDomain.TestMetamodel)
        let loader = DesignLoader(metamodel: metamodel)

        #expect(throws: DesignLoaderError.design(.unknownMetamodel("NoSuchMetamodel", expected: "TestMetamodel"))) {
            try loader.load(RawDesign(metamodelName: "NoSuchMetamodel"))
        }
    }

    @Test func acceptsDefaultMetamodelName() throws {
        let metamodel = Metamodel(name: "TestMetamodel", merging: TestDomain.TestMetamodel)
        let loader = DesignLoader(metamodel: metamodel)

        let design = try loader.load(RawDesign(metamodelName: "default"))
        #expect(design.isEmpty)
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

        #expect(throws: DesignLoaderError.item(.composites, 0, .duplicateObject(10, index: 1))) {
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

        #expect(throws: DesignLoaderError.item(.composites, 0, .duplicateObject(10, index: 1))) {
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
