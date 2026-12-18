//
//  JSONDesignReaderV0_3Tests.swift
//  poietic-core
//

import Foundation
import Testing
@testable import PoieticCore

@Suite struct JSONDesignReaderV0_3Tests {
    let reader: JSONDesignReader

    init() {
        self.reader = JSONDesignReader()
    }

    private func read(_ json: String) throws -> RawDesign {
        try reader.read(data: Data(json.utf8))
    }

    @Test func readsEmptyDesign() throws {
        let raw = try read("""
        {
            "format_version": "0.3.0"
        }
        """)

        #expect(raw.metamodelName == nil)
        #expect(raw.metamodelVersion == nil)
        #expect(raw.objects.isEmpty)
        #expect(raw.composites.isEmpty)
        #expect(raw.history == nil)
        #expect(raw.roots.isEmpty)
    }

    @Test func readsMetamodelMetadata() throws {
        let raw = try read("""
        {
            "format_version": "0.3.0",
            "metamodel": "StockFlow",
            "metamodel_version": "0.1"
        }
        """)

        #expect(raw.metamodelName == "StockFlow")
        #expect(raw.metamodelVersion == SemanticVersion(0, 1, 0))
    }

    @Test func readsObjects() throws {
        let raw = try read("""
        {
            "format_version": "0.3.0",
            "objects": [
                {
                    "type": "Stock",
                    "version_id": 10,
                    "object_id": 100,
                    "topology": "node",
                    "attributes": {
                        "name": {"type": "string", "value": "prey"},
                        "formula": {"type": "string", "value": "100"},
                        "position": {"type": "point", "value": [200, 250]},
                        "allows_negative": {"type": "bool", "value": false}
                    }
                },
                {
                    "type": "Auxiliary",
                    "version_id": 20,
                    "object_id": 200,
                    "topology": "node"
                },
                {
                    "type": "Flow",
                    "version_id": 30,
                    "object_id": 300,
                    "topology": "edge",
                    "references": [200, 100]
                }
            ]
        }
        """)

        #expect(raw.objects.count == 3)

        let stock = raw.objects[0]
        #expect(stock.typeName == "Stock")
        #expect(stock.versionID == .id(10))
        #expect(stock.objectID == .id(100))
        #expect(stock.topology == RawTopology("node", references: []))
        #expect(stock.attributes["name"] == Variant("prey"))
        #expect(stock.attributes["formula"] == Variant("100"))
        #expect(stock.attributes["position"] == Variant(Point(200.0, 250.0)))
        #expect(stock.attributes["allows_negative"] == Variant(false))

        let auxiliary = raw.objects[1]
        #expect(auxiliary.typeName == "Auxiliary")
        #expect(auxiliary.versionID == .id(20))
        #expect(auxiliary.objectID == .id(200))
        #expect(auxiliary.topology == RawTopology("node", references: []))
        #expect(auxiliary.attributes.isEmpty)

        let flow = raw.objects[2]
        #expect(flow.typeName == "Flow")
        #expect(flow.versionID == .id(30))
        #expect(flow.objectID == .id(300))
        #expect(flow.topology == RawTopology("edge", references: [.id(200), .id(100)]))
    }

    @Test func readsComposites() throws {
        let raw = try read("""
        {
            "format_version": "0.3.0",
            "composites": [
                {"composite_id": 1, "version_id": 100, "members": [10, 20]},
                {"composite_id": 1, "version_id": 101, "members": [10]},
                {"composite_id": 2, "version_id": 200, "members": []}
            ]
        }
        """)

        #expect(raw.composites.count == 3)

        let first = raw.composites[0]
        #expect(first.compositeID == .id(1))
        #expect(first.versionID == .id(100))
        #expect(first.members == [.id(10), .id(20)])

        let second = raw.composites[1]
        #expect(second.compositeID == .id(1))
        #expect(second.versionID == .id(101))
        #expect(second.members == [.id(10)])

        let other = raw.composites[2]
        #expect(other.compositeID == .id(2))
        #expect(other.versionID == .id(200))
        #expect(other.members.isEmpty)
    }

    @Test func readsHistoryWithBasesAndRedo() throws {
        let raw = try read("""
        {
            "format_version": "0.3.0",
            "composites": [
                {"composite_id": 1, "version_id": 101, "members": []},
                {"composite_id": 1, "version_id": 102, "members": []},
                {"composite_id": 1, "version_id": 103, "members": []}
            ],
            "history": {
                "head": 2,
                "points": [
                    {"id": 1, "sequence": 1, "state": [101]},
                    {"id": 2, "sequence": 2, "base": 1, "state": [102]},
                    {"id": 3, "sequence": 3, "base": 2, "state": [103]}
                ],
                "redo": [3]
            }
        }
        """)

        let history = try #require(raw.history)

        #expect(history.head == .id(2))
        #expect(history.points.count == 3)
        #expect(history.points.map(\.sequence) == [1, 2, 3])
        #expect(history.points[0].base == nil)
        #expect(history.points[1].base == .id(1))
        #expect(history.points[2].base == .id(2))
        #expect(history.points[0].state == [.id(101)])
        #expect(history.points[1].state == [.id(102)])
        #expect(history.points[2].state == [.id(103)])
        #expect(history.redo == [.id(3)])
    }

    @Test func readsRoots() throws {
        let raw = try read("""
        {
            "format_version": "0.3.0",
            "roots": {
                "main": 1,
                "archive": "composite-archive"
            }
        }
        """)

        #expect(raw.roots.count == 2)
        #expect(raw.roots["main"] == .id(1))
        #expect(raw.roots["archive"] == .string("composite-archive"))
    }

    @Test func rejectsMalformedObjects() throws {
        let data = Data("""
        {
            "format_version": "0.3.0",
            "objects": {}
        }
        """.utf8)

        #expect(throws: RawDesignReaderError.typeMismatch("array", ["objects"])) {
            try reader.read(data: data)
        }
    }

    @Test func rejectsMalformedObjectAttributes() throws {
        let data = Data("""
        {
            "format_version": "0.3.0",
            "objects": [
                {
                    "type": "Stock",
                    "version_id": 10,
                    "object_id": 100,
                    "attributes": []
                }
            ]
        }
        """.utf8)

        #expect(throws: RawDesignReaderError.typeMismatch(
            "dictionary", ["objects", "Index 0", "attributes"]
        )) {
            try reader.read(data: data)
        }
    }

    @Test func rejectsMalformedHistoryPoints() throws {
        let data = Data("""
        {
            "format_version": "0.3.0",
            "history": {"points": {}}
        }
        """.utf8)

        #expect(throws: RawDesignReaderError.typeMismatch(
            "array", ["history", "points"]
        )) {
            try reader.read(data: data)
        }
    }

    @Test func rejectsMalformedHistoryState() throws {
        let data = Data("""
        {
            "format_version": "0.3.0",
            "history": {
                "points": [
                    {"id": 1, "state": {"1": 101}}
                ]
            }
        }
        """.utf8)

        #expect(throws: RawDesignReaderError.typeMismatch(
            "array", ["history", "points", "Index 0", "state"]
        )) {
            try reader.read(data: data)
        }
    }

    @Test func rejectsMalformedRoots() throws {
        let data = Data("""
        {
            "format_version": "0.3.0",
            "roots": []
        }
        """.utf8)

        #expect(throws: RawDesignReaderError.typeMismatch("dictionary", ["roots"])) {
            try reader.read(data: data)
        }
    }
}
