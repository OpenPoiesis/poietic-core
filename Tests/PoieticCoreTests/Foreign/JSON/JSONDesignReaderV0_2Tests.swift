//
//  JSONDesignReaderV0_2Tests.swift
//  poietic-core
//

import Foundation
import Testing
@testable import PoieticCore

@Suite struct JSONDesignReaderV0_2Tests {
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
            "format_version": "0.2.0"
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
            "format_version": "0.2.0",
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
            "format_version": "0.2.0",
            "snapshots": [
                {
                    "type": "Stock",
                    "snapshot_id": 10,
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
                    "snapshot_id": 20,
                    "object_id": 200,
                    "topology": "node"
                },
                {
                    "type": "Flow",
                    "snapshot_id": 30,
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

    @Test func readsCompositeVersions() throws {
        let raw = try read("""
        {
            "format_version": "0.2.0",
            "planes": [
                {"id": 100, "snapshots": [10]},
                {"id": 101, "snapshots": [10, 20]}
            ]
        }
        """)

        #expect(raw.composites.count == 2)
        let mainID = try #require(raw.roots["main"])

        let first = raw.composites[0]
        #expect(first.versionID == .id(100))
        #expect(first.compositeID == mainID)
        #expect(first.members == [.id(10)])

        let second = raw.composites[1]
        #expect(second.versionID == .id(101))
        #expect(second.compositeID == mainID)
        #expect(second.members == [.id(10), .id(20)])
        #expect(raw.composites.allSatisfy { $0.compositeID == mainID })
    }

    @Test func readsHistory() throws {
        let raw = try read("""
        {
            "format_version": "0.2.0",
            "planes": [
                {"id": 100, "snapshots": []},
                {"id": 110, "snapshots": []},
                {"id": 120, "snapshots": []},
                {"id": 130, "snapshots": []},
                {"id": 140, "snapshots": []}
            ],
            "system_references": [
                {"name": "current_plane", "type": "plane", "id": 120}
            ],
            "system_lists": [
                {"name": "undo", "item_type": "plane", "ids": [100, 110]},
                {"name": "redo", "item_type": "plane", "ids": [130, 140]}
            ]
        }
        """)

        let mainID = try #require(raw.roots["main"])
        let history = try #require(raw.history)

        #expect(history.points.count == 5)
        #expect(history.points.map(\.sequence) == [1, 2, 3, 4, 5])
        #expect(history.head == .string("%history_head"))
        #expect(history.head == history.points[2].id)
        #expect(history.points[0].base == nil)
        #expect(history.points[1].base == history.points[0].id)
        #expect(history.points[2].base == history.points[1].id)
        #expect(history.points[3].base == history.points[2].id)
        #expect(history.points[4].base == history.points[3].id)
        #expect(history.points.map { $0.state[mainID] } == [
            .id(100), .id(110), .id(120), .id(130), .id(140)
        ])

        let firstRedoID = try #require(history.points[3].id)
        let secondRedoID = try #require(history.points[4].id)
        #expect(history.redo == [firstRedoID, secondRedoID])
    }

    @Test func readsMainRoot() throws {
        let raw = try read("""
        {
            "format_version": "0.2.0",
            "planes": [
                {"id": 100, "snapshots": []}
            ]
        }
        """)

        let mainID = try #require(raw.roots["main"])
        #expect(raw.roots.count == 1)
        #expect(raw.history == nil)
        #expect(raw.composites.count == 1)
        #expect(raw.composites[0].compositeID == mainID)
    }
}
