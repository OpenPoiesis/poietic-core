//
//  Test.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 04/05/2025.
//

// TODO: Test createPlane when ID is reserved
// TODO: Test create object when both IDs are reserved
// TODO: Validate undo/redo is plane list
// TODO: Validate current_frame is plane

import Testing
@testable import PoieticCore

// FIXME(tests): Disabled while the raw design and loader fixture API is
// reworked for the composite/history model. Rewrite this suite in the
// loader/persistence test pass. See dev/analysis/Core-Test-Inventory.md.
/*
@Suite("Design Loader: raw design validation")
struct DesignLoaderValidationTest {
    let strayIdentityManager: IdentityManager
    let loader: DesignLoader
    
    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
        self.strayIdentityManager = IdentityManager()
    }
    
    @Test func validateEmpty() async throws {
        let rawDesign = RawDesign()
        let result = try loader.validate(rawDesign: rawDesign,
                                         identityManager: strayIdentityManager)
        #expect(result.objects.isEmpty)
        #expect(result.composites.isEmpty)
    }
    
    @Test func duplicateSnapshotID() async throws {
        let rawDesign = RawDesign(snapshots: [
            RawObject(snapshotID: .int(10)),
            RawObject(snapshotID: .int(20)),
            RawObject(snapshotID: .int(10)),
        ])
        
        #expect(throws: DesignLoaderError.item(.objectSnapshots, 2, .duplicateForeignID(.int(10)))) {
            _ = try loader.validate(rawDesign: rawDesign,
                                    identityManager: strayIdentityManager)
        }
    }
    @Test func duplicatePlaneID() async throws {
        let rawDesign = RawDesign(planes: [
            RawComposite(id: .int(11)),
            RawComposite(id: .int(21)),
            RawComposite(id: .int(11)),
        ])
        
        #expect(throws: DesignLoaderError.item(.planes, 2, .duplicateForeignID(.int(11)))) {
            _ = try loader.validate(rawDesign: rawDesign,
                                    identityManager: strayIdentityManager)
        }
    }

    @Test func unknownEntityType() async throws {
        let rawDesign1 = RawDesign(userReferences: [
            RawNamedReference("", type: "carrots", id: .int(1))
        ])
        
        #expect(throws: DesignLoaderError.item(.userReferences, 0, .unknownEntityType("carrots"))) {
            _ = try loader.validate(rawDesign: rawDesign1,
                                    identityManager: strayIdentityManager)
        }
        let rawDesign2 = RawDesign(systemReferences: [
            RawNamedReference("", type: "carrots", id: .int(1))
        ])
        
        #expect(throws: DesignLoaderError.item(.systemReferences, 0, .unknownEntityType("carrots"))) {
            _ = try loader.validate(rawDesign: rawDesign2,
                                    identityManager: strayIdentityManager)
        }

        let rawDesign3 = RawDesign(userLists: [
            RawNamedList("", itemType: "carrots", ids: [])
        ])
        
        #expect(throws: DesignLoaderError.item(.userLists, 0, .unknownEntityType("carrots"))) {
            _ = try loader.validate(rawDesign: rawDesign3,
                                    identityManager: strayIdentityManager)
        }

        let rawDesign4 = RawDesign(systemLists: [
            RawNamedList("", itemType: "carrots", ids: [])
        ])
        
        #expect(throws: DesignLoaderError.item(.systemLists, 0, .unknownEntityType("carrots"))) {
            _ = try loader.validate(rawDesign: rawDesign4,
                                    identityManager: strayIdentityManager)
        }
    }
    @Test func duplicateName() async throws {
        let rawDesign1 = RawDesign(userReferences: [
            RawNamedReference("ref", type: "object", id: .int(1)),
            RawNamedReference("ref", type: "object", id: .int(1)),
        ])
        
        #expect(throws: DesignLoaderError.item(.userReferences, 1, .duplicateName("ref"))) {
            _ = try loader.validate(rawDesign: rawDesign1,
                                    identityManager: strayIdentityManager)
        }
        let rawDesign2 = RawDesign(systemReferences: [
            RawNamedReference("ref", type: "object", id: .int(1)),
            RawNamedReference("ref", type: "object", id: .int(1)),
        ])
        
        #expect(throws: DesignLoaderError.item(.systemReferences, 1, .duplicateName("ref"))) {
            _ = try loader.validate(rawDesign: rawDesign2,
                                    identityManager: strayIdentityManager)
        }

        let rawDesign3 = RawDesign(userLists: [
            RawNamedList("list", itemType: "object", ids: []),
            RawNamedList("list", itemType: "object", ids: [])
        ])
        
        #expect(throws: DesignLoaderError.item(.userLists, 1, .duplicateName("list"))) {
            _ = try loader.validate(rawDesign: rawDesign3,
                                    identityManager: strayIdentityManager)
        }

        let rawDesign4 = RawDesign(systemLists: [
            RawNamedList("list", itemType: "object", ids: []),
            RawNamedList("list", itemType: "object", ids: [])
        ])
        
        #expect(throws: DesignLoaderError.item(.systemLists, 1, .duplicateName("list"))) {
            _ = try loader.validate(rawDesign: rawDesign4,
                                    identityManager: strayIdentityManager)
        }
    }

}

@Suite("Design Loader: identity reservation")
struct DesignLoaderReservationTests {
    let strayIdentityManager: IdentityManager
    let loader: DesignLoader
    
    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
        self.strayIdentityManager = IdentityManager()
    }

    @Test func empty() async throws {
        let resolution = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [],
            rawPlanes: []
        )
        let result = try loader.resolveIdentities(resolution: resolution,
                                                  identityStrategy: .createNew)
        #expect(result.reserved.count == 1)
        #expect(result.rawIDMap.isEmpty)
        #expect(result.compositeVersionIDs.isEmpty)
        #expect(result.objectVersionIDs.isEmpty)
        #expect(result.objectIDs.isEmpty)
        #expect(result.snapshotIndex.isEmpty)
        #expect(result.roots.count == 1)
        #expect(result.roots["main"] != nil)
    }
    @Test("Strategy: create new IDs")
    func createNewStrategy() async throws {
        let resolution = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(),
                RawObject(snapshotID: .int(10)),
                RawObject(snapshotID: .string("thing")),
                RawObject(snapshotID: .id(20)),
            ],
            rawPlanes: [
                RawComposite(),
                RawComposite(id: .int(110)),
                RawComposite(id: .string("frame")),
                RawComposite(id: .id(210)),
            ]
        )
        // .createNew strategy should never raise
        let result = try loader.resolveIdentities(resolution: resolution,
                                                  identityStrategy: .createNew)
        // roots + comp.versions + obj.versions * 2 (for objects)
        #expect(result.reserved.count == (12 + 1))

        #expect(result.rawIDMap.count == 6)
        #expect(result.rawIDMap[.int(10)] != nil)
        #expect(result.rawIDMap[.string("thing")] != nil)
        #expect(result.rawIDMap[.id(20)] != nil)
        #expect(result.rawIDMap[.int(110)] != nil)
        #expect(result.rawIDMap[.string("frame")] != nil)
        #expect(result.rawIDMap[.id(210)] != nil)
        
        #expect(result.planeIDs.count == 4)
        #expect(result.snapshotIDs.count == 4)
        #expect(result.objectIDs.count == 4)
        #expect(result.snapshotIndex.count == 4)
        #expect(Set(result.snapshotIndex.keys) == Set(result.snapshotIDs))
    }
    
    @Test("Strategy: require provided IDs")
    func requireProvidedStrategy() async throws {
        let resolution = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(snapshotID: .int(110), objectID: .int(10)),
                RawObject(snapshotID: .int(120), objectID: .int(10)),
                RawObject(snapshotID: .string("snap"), objectID: .string("object")),
            ],
            rawPlanes: [
                RawComposite(id: .int(200)),
                RawComposite(id: .string("frame")),
            ]
        )
        // .createNew strategy should never raise
        let result = try loader.resolveIdentities(resolution: resolution,
                                                  identityStrategy: .requireProvided)
        #expect(result.reserved.count == 8) // fr + snap + obj + roots
        #expect(result.rawIDMap.count == 7)
        #expect(result.rawIDMap[.int(110)] == 110)
        #expect(result.rawIDMap[.int(120)] == 120)
        #expect(result.rawIDMap[.int(10)] == 10)
        #expect(result.rawIDMap[.int(200)] == 200)

        #expect(result.rawIDMap[.string("snap")] != nil)
        #expect(result.rawIDMap[.string("object")] != nil)

        #expect(result.objectIDs.count == 3)
        #expect(result.objectIDs[0] == 10)
        #expect(result.objectIDs[1] == 10)

        #expect(result.snapshotIDs.count == 3)
        #expect(result.snapshotIDs[0] == 110)
        #expect(result.snapshotIDs[1] == 120)

        #expect(result.planeIDs.count == 2)
        #expect(result.planeIDs[0] == 200)
    }
    
    @Test("ID conflict when requiring already reserved (require)")
    func requireProvidedStrategyConflict() async throws {
        strayIdentityManager.reserve(ObjectVersionID(10), type: .objectVersion)
        
        let resolution = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(snapshotID: .int(10)),
            ]
        )
        #expect(throws: DesignLoaderError.item(.objectSnapshots, 0, .reservationConflict(.objectVersion, .int(10)))) {
            _ = try loader.resolveIdentities(resolution: resolution,
                                             identityStrategy: .requireProvided)
        }

        let resolution2 = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(snapshotID: .int(110), objectID: .int(10)),
            ]
        )
        #expect(throws: DesignLoaderError.item(.objectSnapshots, 0, .reservationConflict(.object, .int(10)))) {
            _ = try loader.resolveIdentities(resolution: resolution2,
                                             identityStrategy: .requireProvided)
        }

        let resolution3 = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawPlanes: [
                RawComposite(id: .int(10)),
            ]
        )
        // .createNew strategy should never raise
        #expect(throws: DesignLoaderError.item(.planes, 0, .reservationConflict(.compositeVersion, .int(10)))) {
            _ = try loader.resolveIdentities(resolution: resolution3,
                                             identityStrategy: .requireProvided)
        }
    }
    @Test("ID conflict when requesting from unavailable list (require)")
    func requireProvidedUnavailableObjectID() async throws {
        let resolution = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(objectID: .int(10)),
            ]
        )
        #expect(throws: DesignLoaderError.item(.objects, 0, .reservationConflict(.object, .int(10)))) {
            _ = try loader.resolveIdentities(resolution: resolution,
                                             identityStrategy: .requireProvided,
                                             unavailableIDs: [10])
        }
    }

    @Test("Strategy: preserve or create if reserved")
    func preserveOrCreateStrategy() async throws {
        strayIdentityManager.reserve(ObjectID(999), type: .object)
        strayIdentityManager.reserve(ObjectID(99), type: .object)
        strayIdentityManager.reserve(ObjectID(888), type: .object)

        let resolution = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(snapshotID: .int(110), objectID: .int(10)), // Preserve both
                RawObject(snapshotID: .int(999), objectID: .int(99)), // Create both
                RawObject(snapshotID: .string("snap"), objectID: .string("object")),
            ],
            rawPlanes: [
                RawComposite(id: .int(200)), // Preserve
                RawComposite(id: .int(888)), // Create
                RawComposite(id: .string("frame")),
            ]
        )
        // .createNew strategy should never raise
        let result = try loader.resolveIdentities(resolution: resolution,
                                                  identityStrategy: .preserveOrCreate)
        #expect(result.reserved.count == 10) // fr + snap + obj + roots
        #expect(result.rawIDMap.count == 9)
        #expect(result.rawIDMap[.int(110)] == 110)
        #expect(result.rawIDMap[.int(10)] == 10)
        #expect(result.rawIDMap[.int(200)] == 200)

        #expect(result.rawIDMap[.int(999)] != 999)
        #expect(result.rawIDMap[.int(99)] == 99)
        #expect(result.rawIDMap[.int(888)] != 888)

        #expect(result.rawIDMap[.string("snap")] != nil)
        #expect(result.rawIDMap[.string("object")] != nil)

        #expect(result.objectIDs.count == 3)
        #expect(result.objectIDs[0] == 10)
        #expect(result.objectIDs.contains(99))

        #expect(result.snapshotIDs.count == 3)
        #expect(result.snapshotIDs[0] == 110)
        #expect(result.snapshotIDs[1] != 999)

        #expect(result.planeIDs.count == 3)
        #expect(result.planeIDs[0] == 200)
        #expect(result.planeIDs[1] != 888)
    }
    @Test("ID Conflict when not available (preserve or create)")
    func preserveOrCreateWithUnavailableObjectID() async throws {
        let resolution = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(objectID: .int(10)),
            ]
        )
        let result = try loader.resolveIdentities(resolution: resolution,
                                                  identityStrategy: .preserveOrCreate,
                                                  unavailableIDs: [10])
        #expect(!result.reserved.contains(10))
        #expect(!result.objectIDs.contains(10))
        #expect(result.rawIDMap[.int(10)] != 10)

    }
    @Test("Prevent conflict with request first - create later")
    func reservationOrderingBug() async throws {
        // There was a bug where an ID might have been reserved through regular sequence before
        // an actual ID with the same value was requested later, which resulted in conflict.
        // We need to simulate the situation and make sure it is OK.
        let resolution = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(snapshotID: .int(3)),
                RawObject(snapshotID: nil),
                RawObject(snapshotID: .int(2)),
            ]
        )
        let result = try loader.resolveIdentities(resolution: resolution,
                                                  identityStrategy: .preserveOrCreate)
        #expect(result.snapshotIDs[0] == 3)
        #expect(result.snapshotIDs[1] != 2)
        #expect(result.snapshotIDs[2] == 2)

    }
}

@Suite("Design Loader: snapshot resolution")
struct DesignLoaderSnapshotResolutionTests {
    let strayIdentityManager: IdentityManager
    let loader: DesignLoader
    
    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
        self.strayIdentityManager = IdentityManager()
    }
    
    @Test func empty() async throws {
        let validation = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [],
            rawPlanes: []
        )
        let identities = try loader.resolveIdentities(resolution: validation,
                                                      identityStrategy: .preserveOrCreate)
        let snapshots = try loader.resolveObjectSnapshots(resolution: validation, identities: identities)
        #expect(snapshots.objectSnapshots.isEmpty)
    }
    
    // TEST: .unknownID for snapshot reference

    @Test("Unknown ID in object snapshot topology")
    func unknownIDinStructure() async throws {
        let validation = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(snapshotID: .int(10), objectID: .int(20),
                            topology: RawTopology("edge", references: [.int(999), .int(999)]))
            ],
        )
        let identities = try loader.resolveIdentities(resolution: validation,
                                                      identityStrategy: .requireProvided)
        
        #expect(throws: DesignLoaderError.item(.objectSnapshots, 0, .unknownID(.int(999)))) {
            _ = try loader.resolveObjectSnapshots(resolution: validation,
                                                  identities: identities)
        }
    }

    @Test("Invalid structural type")
    func invalidStructure() async throws {
        let validation = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(typeName: "Test",
                            snapshotID: .int(10), objectID: .int(20),
                            topology: RawTopology("carrot", references: []))
            ],
        )
        let identities = try loader.resolveIdentities(resolution: validation,
                                                      identityStrategy: .requireProvided)
        
        #expect(throws: DesignLoaderError.item(.objectSnapshots, 0, .invalidStructuralType)) {
            _ = try loader.resolveObjectSnapshots(resolution: validation,
                                                  identities: identities)
        }
    }
    @Test("Missing object type name")
    func missingTypeName() async throws {
        let validation = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(typeName: nil,
                            snapshotID: .int(10), objectID: .int(20))
            ],
        )
        let identities = try loader.resolveIdentities(resolution: validation,
                                                      identityStrategy: .requireProvided)
        
        #expect(throws: DesignLoaderError.item(.objectSnapshots, 0, .missingObjectType)) {
            _ = try loader.resolveObjectSnapshots(resolution: validation,
                                                  identities: identities)
        }
    }
    @Test("Name from Object ID (compatibility)")
    func nameFromObjectID() async throws {
        let loader = DesignLoader(metamodel: TestDomain.TestMetamodel,
                                  options: .useIDAsNameAttribute)

        let validation = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(typeName: "Test",
                            snapshotID: .int(10), objectID: .string("rabbit"))
            ],
        )
        let identities: DesignLoader.IdentityResolution =
            try loader.resolveIdentities(resolution: validation,
                                         identityStrategy: DesignLoader.IdentityStrategy.requireProvided)
        
        let snapshots = try loader.resolveObjectSnapshots(resolution: validation,
                                                          identities: identities)
        #expect(snapshots.objectSnapshots[0].typeName == "Test")
        #expect(snapshots.objectSnapshots[0].snapshotID == ObjectVersionID(10))
        #expect(snapshots.objectSnapshots[0].attributes?["name"] == Variant("rabbit"))
    }

    @Test("Correct Resolve")
    func correctResolve() async throws {
        let validation = DesignLoader.ValidationResolution(
            identityManager: strayIdentityManager,
            rawSnapshots: [
                RawObject(typeName: "Test",
                            snapshotID: .int(100), objectID: .int(10),
                            topology: RawTopology("node"),
                            attributes: ["name": Variant("rabbit")]),
                RawObject(typeName: "Test",
                            snapshotID: .int(200), objectID: .int(20),
                            topology: RawTopology("edge", references: [.int(20), .int(20)])),
                RawObject(typeName: "Test",
                            snapshotID: .int(300), objectID: .int(30),
                            topology: RawTopology("unstructured")),
            ],
        )
        let identities = try loader.resolveIdentities(resolution: validation,
                                                      identityStrategy: .requireProvided)
        
        let result = try loader.resolveObjectSnapshots(resolution: validation,
                                                       identities: identities)
        let snapshots = result.objectSnapshots
        #expect(snapshots.count == 3)
        #expect(snapshots[0].typeName == "Test")
        #expect(snapshots[0].snapshotID == ObjectVersionID(100))
        #expect(snapshots[0].objectID == ObjectID(10))
        #expect(snapshots[0].structureType == .node)
        #expect(snapshots[0].structureReferences == [])
        #expect(snapshots[0].attributes == ["name": Variant("rabbit")])
        
        #expect(snapshots[1].snapshotID == ObjectVersionID(200))
        #expect(snapshots[1].objectID == ObjectID(20))
        #expect(snapshots[1].structureType == .edge)
        #expect(snapshots[1].structureReferences == [ObjectID(20), ObjectID(20)])

        #expect(snapshots[2].snapshotID == ObjectVersionID(300))
        #expect(snapshots[2].objectID == ObjectID(30))
        #expect(snapshots[2].structureType == .unstructured)
        #expect(snapshots[2].structureReferences == [])
    }
}

@Suite("Design Loader: integration tests")
struct DesignLoaderIntegrationTests {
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