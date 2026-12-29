//
//  JSONDesignReaderTests.swift
//  poietic-core
//

import Foundation
import Testing
@testable import PoieticCore

@Suite struct JSONDesignReaderTests {
    let reader: JSONDesignReader

    init() {
        self.reader = JSONDesignReader()
    }

    @Test func rejectsInvalidJSON() {
        do {
            _ = try reader.read(data: Data("not json".utf8))
            Issue.record("Expected reader to reject invalid JSON")
        }
        catch {
            guard case .dataCorrupted = error else {
                Issue.record("Expected dataCorrupted, got \(error)")
                return
            }
        }
    }

    @Test func rejectsMissingFormatVersion() throws {
        let data = Data("{}".utf8)

        #expect(throws: RawDesignReaderError.propertyNotFound("format_version", [])) {
            try reader.read(data: data)
        }
    }

    @Test func rejectsUnknownFormatVersion() throws {
        let data = Data("""
        {
            "format_version": "99.0.0"
        }
        """.utf8)

        #expect(throws: RawDesignReaderError.unknownFormatVersion("99.0.0")) {
            try reader.read(data: data)
        }
    }

    @Test func rejectsUnknownFormatVersionBeforeOlderReaders() throws {
        let data = Data("""
        {
            "format_version": "0.9.9",
            "metamodel": "StockFlow",
            "composites": [],
            "history": {"head": 3, "points": []},
            "roots": {}
        }
        """.utf8)

        #expect(throws: RawDesignReaderError.unknownFormatVersion("0.9.9")) {
            try reader.read(data: data)
        }
    }

    @Test func doesNotReadUnknownVersionAsMakeshiftStore() throws {
        let data = Data("""
        {
            "format_version": "0.9.9",
            "metamodel": "StockFlow",
            "snapshots": [],
            "frames": [],
            "state": {
                "undoable_frames": [],
                "redoable_frames": []
            }
        }
        """.utf8)

        #expect(throws: RawDesignReaderError.unknownFormatVersion("0.9.9")) {
            try reader.read(data: data)
        }
    }

    @Test func rejectsNonObjectDocument() throws {
        let data = Data("[]".utf8)

        #expect(throws: RawDesignReaderError.invalidDocumentRoot) {
            try reader.read(data: data)
        }
    }

    @Test func rejectsInvalidVariantType() throws {
        let data = Data("""
        {
            "format_version": "0.3.0",
            "objects": [
                {
                    "type": "Auxiliary",
                    "version_id": 5,
                    "object_id": 6,
                    "topology": "node",
                    "attributes": {
                        "formula": {
                            "type": "lightyear",
                            "value": "1"
                        }
                    }
                }
            ]
        }
        """.utf8)

        do {
            _ = try reader.read(data: data)
            Issue.record("Expected reader to reject invalid variant type")
        }
        catch {
            #expect(error.description.contains("Invalid variant type 'lightyear'"))
            #expect(!error.description.contains("invalidValueTypeCode"))
        }
    }

    @Test func dispatchesToCurrentFormat() throws {
        // The reader tries the current format before legacy formats.
        let raw = try reader.read(data: Data("""
        {
            "format_version": "\(JSONDesignReader.CurrentFormatVersion.description)",
            "objects": [
                {
                    "type": "TestNode",
                    "version_id": 10,
                    "object_id": 100,
                    "topology": "node"
                }
            ]
        }
        """.utf8))

        #expect(raw.objects.count == 1)
        #expect(raw.objects[0].typeName == "TestNode")
        #expect(raw.objects[0].versionID == .id(10))
        #expect(raw.objects[0].objectID == .id(100))
    }
}
