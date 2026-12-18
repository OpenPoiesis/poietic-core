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

        // The versioned decoders reject their version and the makeshift fallback
        // cannot decode the minimal document.
        #expect(throws: RawDesignReaderError.propertyNotFound("metamodel", [])) {
            try reader.read(data: data)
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
