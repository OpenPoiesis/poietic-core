//
//  DesignLoaderObjectResolutionTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderObjectResolutionTests {
    let loader: DesignLoader

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
    }

    private func resolveObjects(_ objects: [RawObject],
                                using loader: DesignLoader? = nil)
    throws (DesignLoaderError) -> DesignLoader.ObjectResolution
    {
        let loader = loader ?? self.loader
        let raw = RawDesign(objects: objects)
        let identities = try loader.resolveIdentities(
            rawDesign: raw,
            identityStrategy: .requireProvided,
            identityManager: IdentityManager()
        )
        return try loader.resolveObjectVersions(rawDesign: raw, identities: identities)
    }

    @Test func resolvesEmptyObjectList() throws {
        let result = try resolveObjects([])
        #expect(result.objects.isEmpty)
    }

    @Test func resolvesTopologyReferenceIDs() throws {
        let result = try resolveObjects([
            RawObject(typeName: "TestNode",
                      versionID: .id(100),
                      objectID: .id(10),
                      topology: RawTopology("node")),
            RawObject(typeName: "TestNode",
                      versionID: .id(200),
                      objectID: .id(20),
                      topology: RawTopology("node")),
            RawObject(typeName: "TestEdge",
                      versionID: .id(300),
                      objectID: .id(30),
                      topology: RawTopology("edge", references: [.id(20), .id(10)])),
            RawObject(typeName: "TestUnstructured",
                      versionID: .id(400),
                      objectID: .id(40),
                      topology: RawTopology("unstructured"),
                      attributes: ["name": Variant("free")])
        ])

        #expect(result.objects.count == 4)
        #expect(result.objects[0].topologyType == .node)
        #expect(result.objects[0].topologyReferences.isEmpty)
        #expect(result.objects[1].topologyType == .node)
        #expect(result.objects[1].topologyReferences.isEmpty)

        #expect(result.objects[2].topologyType == .edge)
        #expect(result.objects[2].topologyReferences == [ObjectID(20), ObjectID(10)])

        #expect(result.objects[3].topologyType == .unstructured)
        #expect(result.objects[3].topologyReferences.isEmpty)
        #expect(result.objects[3].attributes?["name"] == Variant("free"))
    }

    @Test func rejectsUnknownTopologyReference() throws {
        let objects = [
            RawObject(typeName: "TestEdge",
                      versionID: .id(100),
                      objectID: .id(10),
                      topology: RawTopology("edge", references: [.id(999), .id(999)]))
        ]

        #expect(throws: DesignLoaderError.item(.objects, 0, .unknownID(.id(999)))) {
            _ = try resolveObjects(objects)
        }
    }

    @Test func rejectsMissingObjectType() throws {
        let objects = [
            RawObject(versionID: .id(100),
                      objectID: .id(10),
                      topology: RawTopology("node"))
        ]

        #expect(throws: DesignLoaderError.item(.objects, 0, .missingObjectType)) {
            _ = try resolveObjects(objects)
        }
    }

    @Test func rejectsUnknownObjectType() throws {
        let resolved = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "NonExistentType",
            topologyType: .unstructured
        )

        #expect(throws: DesignLoaderError.ItemError.unknownObjectType("NonExistentType")) {
            _ = try loader.createObject(resolved)
        }
    }

    @Test func rejectsUnknownTopologyType() throws {
        let objects = [
            RawObject(typeName: "TestNode",
                      versionID: .id(100),
                      objectID: .id(10),
                      topology: RawTopology("carrot"))
        ]

        #expect(throws: DesignLoaderError.item(.objects, 0, .unknownTopologyType("carrot"))) {
            _ = try resolveObjects(objects)
        }
    }

    @Test func rejectsTopologyMismatch() throws {
        // A provided topology must match the object type's topology.
        let unstructuredAsNode = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "TestUnstructured",
            topologyType: .node
        )
        #expect(throws: DesignLoaderError.ItemError.topologyTypeMismatch(.unstructured)) {
            _ = try loader.createObject(unstructuredAsNode)
        }

        let nodeAsUnstructured = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(200),
            objectID: ObjectID(20),
            typeName: "TestNode",
            topologyType: .unstructured
        )
        #expect(throws: DesignLoaderError.ItemError.topologyTypeMismatch(.node)) {
            _ = try loader.createObject(nodeAsUnstructured)
        }

        let edgeAsNode = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(300),
            objectID: ObjectID(30),
            typeName: "TestEdge",
            topologyType: .node
        )
        #expect(throws: DesignLoaderError.ItemError.topologyTypeMismatch(.edge)) {
            _ = try loader.createObject(edgeAsNode)
        }
    }

    @Test func rejectsEdgeWithoutTwoEndpoints() throws {
        let noReferences = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "TestEdge",
            topologyType: .edge
        )
        #expect(throws: DesignLoaderError.ItemError.invalidTopologyType) {
            _ = try loader.createObject(noReferences)
        }

        let oneReference = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(200),
            objectID: ObjectID(20),
            typeName: "TestEdge",
            topologyType: .edge,
            topologyReferences: [ObjectID(10)]
        )
        #expect(throws: DesignLoaderError.ItemError.invalidTopologyType) {
            _ = try loader.createObject(oneReference)
        }

        let threeReferences = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(300),
            objectID: ObjectID(30),
            typeName: "TestEdge",
            topologyType: .edge,
            topologyReferences: [ObjectID(10), ObjectID(20), ObjectID(30)]
        )
        #expect(throws: DesignLoaderError.ItemError.invalidTopologyType) {
            _ = try loader.createObject(threeReferences)
        }
    }

    @Test func infersTopologyFromObjectType() throws {
        // A missing topology type falls back to the object type's topology.
        let unstructured = try loader.createObject(DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "TestUnstructured",
            topologyType: nil
        ))
        #expect(unstructured.topology == .unstructured)

        let node = try loader.createObject(DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(200),
            objectID: ObjectID(20),
            typeName: "TestNode",
            topologyType: nil
        ))
        #expect(node.topology == .node)
    }

    @Test func rejectsMissingTopologyForEdgeType() throws {
        let resolved = DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "TestEdge",
            topologyType: nil
        )

        #expect(throws: DesignLoaderError.ItemError.topologyTypeMismatch(.edge)) {
            _ = try loader.createObject(resolved)
        }
    }

    @Test func acceptsExplicitMatchingTopology() throws {
        let unstructured = try loader.createObject(DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "TestUnstructured",
            topologyType: .unstructured
        ))
        #expect(unstructured.topology == .unstructured)

        let node = try loader.createObject(DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(200),
            objectID: ObjectID(20),
            typeName: "TestNode",
            topologyType: .node
        ))
        #expect(node.topology == .node)

        let edge = try loader.createObject(DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(300),
            objectID: ObjectID(30),
            typeName: "TestEdge",
            topologyType: .edge,
            topologyReferences: [ObjectID(10), ObjectID(20)]
        ))
        #expect(edge.topology == .edge(ObjectID(10), ObjectID(20)))
    }

    @Test func appliesObjectTypeDefaultAttributes() throws {
        let unstructured = try loader.createObject(DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(100),
            objectID: ObjectID(10),
            typeName: "Unstructured",
            topologyType: .unstructured
        ))
        #expect(unstructured.attributes["value"] == Variant(0))

        let defaultText = try loader.createObject(DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(200),
            objectID: ObjectID(20),
            typeName: "DefaultText",
            topologyType: .unstructured
        ))
        #expect(defaultText.attributes["text"] == Variant("default"))

        let providedValue = try loader.createObject(DesignLoader.ResolvedObjectVersion(
            snapshotID: ObjectVersionID(300),
            objectID: ObjectID(30),
            typeName: "Unstructured",
            topologyType: .unstructured,
            attributes: ["value": Variant(42)]
        ))
        #expect(providedValue.attributes["value"] == Variant(42))
    }

    @Test func usesStringObjectIDAsNameWhenEnabled() throws {
        // Loader option useIDAsNameAttribute supplies a missing name.
        let optionLoader = DesignLoader(metamodel: TestDomain.TestMetamodel,
                                        options: .useIDAsNameAttribute)
        let objects = [
            RawObject(typeName: "TestNode",
                      versionID: .id(100),
                      objectID: .string("rabbit"),
                      topology: RawTopology("node")),
            RawObject(typeName: "TestNode",
                      versionID: .id(200),
                      objectID: .string("hare"),
                      topology: RawTopology("node"),
                      attributes: ["name": Variant("custom")])
        ]

        let result = try resolveObjects(objects, using: optionLoader)
        #expect(result.objects[0].attributes?["name"] == Variant("rabbit"))
        #expect(result.objects[1].attributes?["name"] == Variant("custom"))

        let defaultResult = try resolveObjects(objects)
        #expect(defaultResult.objects[0].attributes?["name"] == nil)
    }
}
