//
//  DesignLoaderIdentityTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderIdentityTests {
    @Test func createNewIgnoresProvidedIdentities() {
    }

    @Test func requireProvidedPreservesIdentities() {
    }

    @Test func conflictingRequiredIdentityFails() {
    }

    @Test func preserveOrCreateKeepsAvailableIdentities() {
    }

    @Test func preserveOrCreateCreatesNewForUnavailableIdentities() {
    }

    @Test func preserveOrCreateCreatesNewForMissingIdentities() {
    }

    @Test func historyPointIdentitiesAreResolved() {
    }

    @Test func sharedObjectIdentityIsResolvedOnce() {
        // Versions of the same object share one object identity.
    }
}

// Legacy tests retained commented for rewrite.
// Do not uncomment as-is; the API and raw model have changed since they were written.
// Old identity reservation suite
/*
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
*/
