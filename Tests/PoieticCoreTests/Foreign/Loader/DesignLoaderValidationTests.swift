//
//  DesignLoaderValidationTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderValidationTests {
    @Test func acceptsEmptyRawDesign() {
    }

    @Test func duplicateObjectVersionID() {
    }

    @Test func duplicateCompositeVersionID() {
    }

    @Test func duplicateHistoryPointID() {
    }

    @Test func duplicateIDAcrossEntityKinds() {
        // One raw ID shared by different entity collections is a duplicate.
    }
}

// Legacy tests retained commented for rewrite.
// Do not uncomment as-is; the API and raw model have changed since they were written.
// Old validation suite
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
*/
