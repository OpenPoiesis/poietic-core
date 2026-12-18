//
//  DesignLoaderObjectResolutionTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderObjectResolutionTests {
    @Test func resolvesTopologyReferenceIDs() {
    }

    @Test func rejectsUnknownTopologyReference() {
    }

    @Test func rejectsMissingObjectType() {
    }

    @Test func rejectsUnknownObjectType() {
    }

    @Test func rejectsInvalidTopologyType() {
    }

    @Test func rejectsTopologyMismatch() {
        // A provided topology must match the object type's topology.
    }

    @Test func rejectsEdgeWithoutTwoEndpoints() {
    }

    @Test func infersTopologyFromObjectType() {
        // A missing topology type falls back to the object type's topology.
    }

    @Test func appliesObjectTypeDefaultAttributes() {
    }

    @Test func usesStringObjectIDAsNameWhenEnabled() {
        // Loader option useIDAsNameAttribute supplies a missing name.
    }
}

// Legacy tests retained commented for rewrite.
// Do not uncomment as-is; the API and raw model have changed since they were written.
// Old snapshot resolution suite
/*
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
*/

// Legacy tests retained commented for rewrite.
// Do not uncomment as-is; the API and raw model have changed since they were written.
// Old snapshot creation suite
/*
@Suite("Design Loader: snapshot creation")
struct DesignLoaderSnapshotCreationTests {
    let loader: DesignLoader

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
    }

    // MARK: - Default Structural Type

    @Test("Default structural types")
    func defaultStructuralTypeUnstructured() async throws {
        let resolvedUnstr = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "TestUnstructured", // has .unstructured structural type
            structuralType: nil // not specified - should use default
        )

        let snapshotUnstr = try loader.createSnapshot(resolvedUnstr)

        #expect(snapshotUnstr.topology == .unstructured)
        #expect(snapshotUnstr.versionID == ObjectVersionID(100))
        #expect(snapshotUnstr.objectID == ObjectID(10))
        #expect(snapshotUnstr.type.name == "TestUnstructured")

        let resolvedNode = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(200),
            objectID: ObjectID(20),
            typeName: "TestNode", // has .node structural type
            structuralType: nil // not specified - should use default
        )

        let snapshotNode = try loader.createSnapshot(resolvedNode)

        #expect(snapshotNode.topology == .node)
    }

    @Test("Default structural type - edge not allowed")
    func defaultStructuralTypeEdgeNotAllowed() async throws {
        // Edge type CANNOT use default - must be explicitly specified
        let resolved = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(300),
            objectID: ObjectID(30),
            typeName: "TestEdge", // has .edge structural type
            structuralType: nil // not specified
        )

        #expect(throws: DesignLoaderError.ItemError.topologyTypeMismatch(.edge)) {
            _ = try loader.createSnapshot(resolved)
        }
    }

    // MARK: - Explicit Structural Type Matching

    @Test("Explicit topology type match")
    func explicitUnstructuredMatches() async throws {
        let resolvedUnstr = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "TestUnstructured",
            structuralType: .unstructured // explicitly specified
        )

        let snapshotUnstr = try loader.createSnapshot(resolvedUnstr)

        #expect(snapshotUnstr.topology == .unstructured)

        let resolvedNode = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(200),
            objectID: ObjectID(20),
            typeName: "TestNode",
            structuralType: .node // explicitly specified
        )

        let snapshotNode = try loader.createSnapshot(resolvedNode)

        #expect(snapshotNode.topology == .node)

        let resolvedEdge = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(300),
            objectID: ObjectID(30),
            typeName: "TestEdge",
            structuralType: .edge, // explicitly specified
            structureReferences: [ObjectID(10), ObjectID(20)]
        )

        let snapshotEdge = try loader.createSnapshot(resolvedEdge)

        #expect(snapshotEdge.topology == .edge(ObjectID(10), ObjectID(20)))
    }

    // MARK: - Structural Type Mismatch

    @Test("Structural type mismatch")
    func mismatchUnstructuredAsNode() async throws {
        let resolvedNode = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "TestUnstructured", // .unstructured type
            structuralType: .node // trying to use as node
        )

        #expect(throws: DesignLoaderError.ItemError.topologyTypeMismatch(.unstructured)) {
            _ = try loader.createSnapshot(resolvedNode)
        }

        let resolvedUnstr = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(200),
            objectID: ObjectID(20),
            typeName: "TestNode", // .node type
            structuralType: .unstructured // trying to use as unstructured
        )

        #expect(throws: DesignLoaderError.ItemError.topologyTypeMismatch(.node)) {
            _ = try loader.createSnapshot(resolvedUnstr)
        }

        let resolvedEdgeType = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(300),
            objectID: ObjectID(30),
            typeName: "TestEdge", // .edge type
            structuralType: .node // trying to use as node
        )

        #expect(throws: DesignLoaderError.ItemError.topologyTypeMismatch(.edge)) {
            _ = try loader.createSnapshot(resolvedEdgeType)
        }
    }

    // MARK: - Invalid Topology Type

    @Test("Invalid edge references")
    func invalidEdgeNoReferences() async throws {
        let resolvedEmpty = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(300),
            objectID: ObjectID(30),
            typeName: "TestEdge",
            structuralType: .edge,
            structureReferences: [] // should have exactly 2
        )

        #expect(throws: DesignLoaderError.ItemError.invalidTopologyType) {
            _ = try loader.createSnapshot(resolvedEmpty)
        }

        let resolvedOne = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(300),
            objectID: ObjectID(30),
            typeName: "TestEdge",
            structuralType: .edge,
            structureReferences: [ObjectID(10)] // should have exactly 2
        )

        #expect(throws: DesignLoaderError.ItemError.invalidTopologyType) {
            _ = try loader.createSnapshot(resolvedOne)
        }

        let resolvedTooMany = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(300),
            objectID: ObjectID(30),
            typeName: "TestEdge",
            structuralType: .edge,
            structureReferences: [ObjectID(10), ObjectID(20), ObjectID(30)] // should have exactly 2
        )

        #expect(throws: DesignLoaderError.ItemError.invalidTopologyType) {
            _ = try loader.createSnapshot(resolvedTooMany)
        }
    }

    // MARK: - Unknown Object Type

    @Test("Unknown object type")
    func unknownObjectType() async throws {
        let resolved = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(999),
            objectID: ObjectID(99),
            typeName: "NonExistentType", // doesn't exist in metamodel
            structuralType: .unstructured,
        )

        #expect(throws: DesignLoaderError.ItemError.unknownObjectType("NonExistentType")) {
            _ = try loader.createSnapshot(resolved)
        }
    }

    // MARK: - Attributes and Children

    @Test("Snapshot with attributes")
    func snapshotWithAttributes() async throws {
        let resolved = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "TestUnstructured",
            structuralType: .unstructured,
            attributes: ["name": Variant("test"), "value": Variant(42)]
        )

        let snapshot = try loader.createSnapshot(resolved)

        #expect(snapshot.attributes["name"] == Variant("test"))
        #expect(snapshot.attributes["value"] == Variant(42))
    }
}
*/
