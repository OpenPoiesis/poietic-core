//
//  JSONDesignWriterTests.swift
//  poietic-core
//

import Foundation
import Testing
@testable import PoieticCore

@Suite struct JSONDesignWriterTests {
    let writer: JSONDesignWriter

    init() {
        self.writer = JSONDesignWriter()
    }

    @Test func writesCurrentFormatVersion() throws {
        let data: Data = writer.write(RawDesign())
        let json = try #require(
            try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any]
        )

        #expect(json["format_version"] as? String == JSONDesignReader.CurrentFormatVersion.description)
    }

    @Test func roundTripsEmptyDesign() throws {
        let data: Data = writer.write(RawDesign())
        let decoded = try JSONDesignReader().read(data: data)

        #expect(decoded.metamodelName == nil)
        #expect(decoded.metamodelVersion == nil)
        #expect(decoded.objects.isEmpty)
        #expect(decoded.composites.isEmpty)
        #expect(decoded.history == nil)
        #expect(decoded.roots.isEmpty)
    }

    @Test func roundTripsObjectsAndComposites() throws {
        let nodeA = RawObject(
            typeName: "TestNode",
            versionID: .id(100),
            objectID: .id(10),
            topology: RawTopology("node"),
            attributes: ["name": Variant("a")]
        )
        let nodeB = RawObject(
            typeName: "TestNode",
            versionID: .id(101),
            objectID: .id(11),
            topology: RawTopology("node")
        )
        let edge = RawObject(
            typeName: "TestEdge",
            versionID: .id(102),
            objectID: .id(12),
            topology: RawTopology("edge", references: [.id(10), .id(11)])
        )
        let composite = RawComposite(
            versionID: .id(1000),
            compositeID: .id(1),
            members: [.id(100), .id(101), .id(102)]
        )
        let raw = RawDesign(
            metamodelName: "TestMetamodel",
            metamodelVersion: SemanticVersion(1, 2, 3),
            objects: [nodeA, nodeB, edge],
            composites: [composite]
        )

        let data: Data = writer.write(raw)
        let decoded = try JSONDesignReader().read(data: data)

        #expect(decoded.metamodelName == "TestMetamodel")
        #expect(decoded.metamodelVersion == SemanticVersion(1, 2, 3))
        #expect(decoded.objects.count == 3)

        let decodedNodeA = decoded.objects[0]
        #expect(decodedNodeA.typeName == "TestNode")
        #expect(decodedNodeA.versionID == .id(100))
        #expect(decodedNodeA.objectID == .id(10))
        #expect(decodedNodeA.topology == RawTopology("node"))
        #expect(decodedNodeA.attributes["name"] == Variant("a"))

        let decodedNodeB = decoded.objects[1]
        #expect(decodedNodeB.typeName == "TestNode")
        #expect(decodedNodeB.versionID == .id(101))
        #expect(decodedNodeB.objectID == .id(11))
        #expect(decodedNodeB.topology == RawTopology("node"))
        #expect(decodedNodeB.attributes.isEmpty)

        let decodedEdge = decoded.objects[2]
        #expect(decodedEdge.typeName == "TestEdge")
        #expect(decodedEdge.versionID == .id(102))
        #expect(decodedEdge.objectID == .id(12))
        #expect(decodedEdge.topology == RawTopology("edge", references: [.id(10), .id(11)]))

        #expect(decoded.composites.count == 1)
        let decodedComposite = try #require(decoded.composites.first)
        #expect(decodedComposite.compositeID == .id(1))
        #expect(decodedComposite.versionID == .id(1000))
        #expect(decodedComposite.members == [.id(100), .id(101), .id(102)])
    }

    @Test func roundTripsHistory() throws {
        let history = RawHistory(
            points: [
                RawHistoryPoint(id: .id(1), sequence: 1, state: [.id(100)]),
                RawHistoryPoint(id: .id(2), sequence: 2, base: .id(1), state: [.id(101)]),
                RawHistoryPoint(id: .id(3), sequence: 3, base: .id(2), state: [.id(102)])
            ],
            head: .id(2),
            redo: [.id(3)]
        )
        let raw = RawDesign(history: history)

        let data: Data = writer.write(raw)
        let decoded = try JSONDesignReader().read(data: data)

        #expect(decoded.history == history)
    }

    @Test func roundTripsRoots() throws {
        let roots: [String: RawEntityID] = [
            "main": .id(1),
            "archive": .string("composite-archive")
        ]
        let raw = RawDesign(roots: roots)

        let data: Data = writer.write(raw)
        let decoded = try JSONDesignReader().read(data: data)

        #expect(decoded.roots == roots)
    }
}
