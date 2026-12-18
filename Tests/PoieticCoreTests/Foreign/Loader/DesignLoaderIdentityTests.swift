//
//  DesignLoaderIdentityTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderIdentityTests {
    let loader: DesignLoader

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
    }

    @Test func createNewIgnoresProvidedIdentities() throws {
        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(110), objectID: .id(10))
            ],
            composites: [
                RawComposite(versionID: .id(210), compositeID: .id(20))
            ]
        )
        let result = try loader.resolveIdentities(rawDesign: raw, identityStrategy: .createNew, identityManager: IdentityManager())

        #expect(result.rawIDMap.count == 4)
        #expect(result.reserved.count == 4)
        #expect(result.objectIdentities.count == 1)
        #expect(result.compositeIdentities.count == 1)

        #expect(result.rawIDMap[.id(110)] != 110)
        #expect(result.rawIDMap[.id(10)] != 10)
        #expect(result.rawIDMap[.id(210)] != 210)
        #expect(result.rawIDMap[.id(20)] != 20)

        #expect(result.objectIdentities[0].versionID != 110)
        #expect(result.objectIdentities[0].objectID != 10)
        #expect(result.compositeIdentities[0].versionID != 210)
        #expect(result.compositeIdentities[0].compositeID != 20)
    }

    @Test func requireProvidedPreservesIdentities() throws {
        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(110), objectID: .id(10))
            ],
            composites: [
                RawComposite(versionID: .id(210), compositeID: .id(20))
            ]
        )
        let result = try loader.resolveIdentities(rawDesign: raw, identityStrategy: .requireProvided, identityManager: IdentityManager())

        #expect(result.rawIDMap.count == 4)
        #expect(result.reserved.count == 4)
        #expect(result.rawIDMap[.id(110)] == 110)
        #expect(result.rawIDMap[.id(10)] == 10)
        #expect(result.rawIDMap[.id(210)] == 210)
        #expect(result.rawIDMap[.id(20)] == 20)
        #expect(result.objectIdentities[0].versionID == 110)
        #expect(result.objectIdentities[0].objectID == 10)
        #expect(result.compositeIdentities[0].versionID == 210)
        #expect(result.compositeIdentities[0].compositeID == 20)
    }

    @Test func conflictingRequiredIdentityFails() throws {
        let objectVersionManager = IdentityManager()
        objectVersionManager.reserve(PersistentID(10), type: .object)
        let objectVersionRaw = RawDesign(
            objects: [RawObject(versionID: .id(10))]
        )
        #expect(throws: DesignLoaderError.item(
            .objects, 0, .reservationConflict(.objectVersion, .id(10))
        )) {
            _ = try loader.resolveIdentities(
                rawDesign: objectVersionRaw,
                identityStrategy: .requireProvided,
                identityManager: objectVersionManager
            )
        }

        let objectManager = IdentityManager()
        objectManager.reserve(PersistentID(20), type: .objectVersion)
        let objectRaw = RawDesign(
            objects: [RawObject(objectID: .id(20))]
        )
        #expect(throws: DesignLoaderError.item(
            .objects, 0, .reservationConflict(.object, .id(20))
        )) {
            _ = try loader.resolveIdentities(
                rawDesign: objectRaw,
                identityStrategy: .requireProvided,
                identityManager: objectManager
            )
        }

        let compositeVersionManager = IdentityManager()
        compositeVersionManager.reserve(PersistentID(30), type: .object)
        let compositeVersionRaw = RawDesign(
            composites: [RawComposite(versionID: .id(30))]
        )
        #expect(throws: DesignLoaderError.item(
            .composites, 0, .reservationConflict(.compositeVersion, .id(30))
        )) {
            _ = try loader.resolveIdentities(
                rawDesign: compositeVersionRaw,
                identityStrategy: .requireProvided,
                identityManager: compositeVersionManager
            )
        }

        let compositeManager = IdentityManager()
        compositeManager.reserve(PersistentID(40), type: .objectVersion)
        let compositeRaw = RawDesign(
            composites: [RawComposite(compositeID: .id(40))]
        )
        #expect(throws: DesignLoaderError.item(
            .composites, 0, .reservationConflict(.composite, .id(40))
        )) {
            _ = try loader.resolveIdentities(
                rawDesign: compositeRaw,
                identityStrategy: .requireProvided,
                identityManager: compositeManager
            )
        }

        let historyManager = IdentityManager()
        historyManager.reserve(PersistentID(50), type: .object)
        let historyRaw = RawDesign(
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(50))],
                head: .id(50),
                redo: []
            )
        )
        #expect(throws: DesignLoaderError.item(
            .history, 0, .reservationConflict(.historyPoint, .id(50))
        )) {
            _ = try loader.resolveIdentities(
                rawDesign: historyRaw,
                identityStrategy: .requireProvided,
                identityManager: historyManager
            )
        }

        let unavailableManager = IdentityManager()
        let unavailableRaw = RawDesign(
            objects: [RawObject(objectID: .id(60))]
        )
        #expect(throws: DesignLoaderError.item(
            .objects, 0, .reservationConflict(.object, .id(60))
        )) {
            _ = try loader.resolveIdentities(
                rawDesign: unavailableRaw,
                identityStrategy: .requireProvided,
                identityManager: unavailableManager,
                unavailableIDs: [60]
            )
        }
    }

    @Test func preserveOrCreateKeepsAvailableIdentities() throws {
        let identityManager = IdentityManager()
        identityManager.reserve(PersistentID(10), type: .object)
        identityManager.reserve(PersistentID(20), type: .composite)

        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(110), objectID: .id(10))
            ],
            composites: [
                RawComposite(versionID: .id(210), compositeID: .id(20))
            ]
        )
        let result = try loader.resolveIdentities(
            rawDesign: raw,
            identityStrategy: .preserveOrCreate,
            identityManager: identityManager
        )

        #expect(result.rawIDMap[.id(110)] == 110)
        #expect(result.rawIDMap[.id(10)] == 10)
        #expect(result.rawIDMap[.id(210)] == 210)
        #expect(result.rawIDMap[.id(20)] == 20)
        #expect(result.objectIdentities[0].versionID == 110)
        #expect(result.objectIdentities[0].objectID == 10)
        #expect(result.compositeIdentities[0].versionID == 210)
        #expect(result.compositeIdentities[0].compositeID == 20)
    }

    @Test func preserveOrCreateCreatesNewForUnavailableIdentities() throws {
        let identityManager = IdentityManager()
        identityManager.reserve(PersistentID(10), type: .objectVersion)

        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(110), objectID: .id(10))
            ],
            composites: [
                RawComposite(versionID: .id(210), compositeID: .id(20))
            ]
        )
        let result = try loader.resolveIdentities(
            rawDesign: raw,
            identityStrategy: .preserveOrCreate,
            identityManager: identityManager,
            unavailableIDs: [20]
        )

        #expect(result.rawIDMap[.id(110)] == 110)
        #expect(result.rawIDMap[.id(210)] == 210)
        #expect(result.rawIDMap[.id(10)] != 10)
        #expect(result.rawIDMap[.id(20)] != 20)
        #expect(result.objectIdentities[0].versionID == 110)
        #expect(result.objectIdentities[0].objectID != 10)
        #expect(result.compositeIdentities[0].versionID == 210)
        #expect(result.compositeIdentities[0].compositeID != 20)
    }

    @Test func preserveOrCreateCreatesNewForMissingIdentities() throws {
        let raw = RawDesign(
            objects: [RawObject()],
            composites: [RawComposite()]
        )
        let result = try loader.resolveIdentities(rawDesign: raw, identityStrategy: .preserveOrCreate, identityManager: IdentityManager())

        #expect(result.rawIDMap.isEmpty)
        #expect(result.reserved.count == 4)
        #expect(result.objectIdentities.count == 1)
        #expect(result.compositeIdentities.count == 1)
        #expect(result.objectIdentities[0].versionID != result.objectIdentities[0].objectID)
        #expect(result.compositeIdentities[0].versionID != result.compositeIdentities[0].compositeID)
    }

    @Test func preserveOrCreateSharesObjectIdentity() throws {
        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(110), objectID: .id(10)),
                RawObject(versionID: .id(120), objectID: .id(10))
            ]
        )
        let result = try loader.resolveIdentities(
            rawDesign: raw,
            identityStrategy: .preserveOrCreate,
            identityManager: IdentityManager()
        )

        #expect(result.objectIdentities.count == 2)
        #expect(result.objectIdentities[0].versionID == 110)
        #expect(result.objectIdentities[1].versionID == 120)
        #expect(result.objectIdentities[0].objectID == 10)
        #expect(result.objectIdentities[1].objectID == 10)
        #expect(result.rawIDMap[.id(10)] == 10)
        #expect(result.rawIDMap.count == 3)
        #expect(result.reserved.count == 3)
    }

    @Test func preserveOrCreateSharesCompositeIdentity() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(210), compositeID: .id(20)),
                RawComposite(versionID: .id(220), compositeID: .id(20))
            ]
        )
        let result = try loader.resolveIdentities(
            rawDesign: raw,
            identityStrategy: .preserveOrCreate,
            identityManager: IdentityManager()
        )

        #expect(result.compositeIdentities.count == 2)
        #expect(result.compositeIdentities[0].versionID == 210)
        #expect(result.compositeIdentities[1].versionID == 220)
        #expect(result.compositeIdentities[0].compositeID == 20)
        #expect(result.compositeIdentities[1].compositeID == 20)
        #expect(result.rawIDMap[.id(20)] == 20)
        #expect(result.rawIDMap.count == 3)
        #expect(result.reserved.count == 3)
    }

    @Test func historyPointIdentitiesAreResolved() throws {
        let raw = RawDesign(
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(310), sequence: 1),
                    RawHistoryPoint(id: .id(311), sequence: 2, base: .id(310))
                ],
                head: .id(311),
                redo: []
            )
        )
        let result = try loader.resolveIdentities(rawDesign: raw, identityStrategy: .requireProvided, identityManager: IdentityManager())

        #expect(result.reserved.count == 2)
        #expect(result.historyPointIDs == [310, 311])
        #expect(result.rawIDMap[.id(310)] == 310)
        #expect(result.rawIDMap[.id(311)] == 311)
    }

    @Test func sharedObjectIdentityIsResolvedOnce() throws {
        // Versions of the same object share one object identity.
        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(110), objectID: .id(10)),
                RawObject(versionID: .id(120), objectID: .id(10))
            ]
        )
        let result = try loader.resolveIdentities(rawDesign: raw, identityStrategy: .requireProvided, identityManager: IdentityManager())

        #expect(result.objectIdentities.count == 2)
        #expect(result.objectIdentities[0].versionID == 110)
        #expect(result.objectIdentities[0].objectID == 10)
        #expect(result.objectIdentities[1].versionID == 120)
        #expect(result.objectIdentities[1].objectID == 10)
        #expect(result.rawIDMap.count == 3)
        #expect(result.reserved.count == 3)
    }

    @Test func sharedCompositeIdentityIsResolvedOnce() throws {
        // Versions of the same composite share one composite identity.
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(210), compositeID: .id(20)),
                RawComposite(versionID: .id(220), compositeID: .id(20))
            ]
        )
        let result = try loader.resolveIdentities(rawDesign: raw, identityStrategy: .requireProvided, identityManager: IdentityManager())

        #expect(result.compositeIdentities.count == 2)
        #expect(result.compositeIdentities[0].versionID == 210)
        #expect(result.compositeIdentities[0].compositeID == 20)
        #expect(result.compositeIdentities[1].versionID == 220)
        #expect(result.compositeIdentities[1].compositeID == 20)
        #expect(result.rawIDMap.count == 3)
        #expect(result.reserved.count == 3)
    }

    @Test func reservationOrderingBug() throws {
        // Regression: a generated ID must not consume a value that is
        // requested by a later provided ID.
        let identityManager = IdentityManager()
        _ = identityManager.reserveNew(type: .objectVersion)

        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(3)),
                RawObject(),
                RawObject(versionID: .id(2))
            ]
        )
        let result = try loader.resolveIdentities(
            rawDesign: raw,
            identityStrategy: .preserveOrCreate,
            identityManager: identityManager
        )

        #expect(result.objectIdentities.map(\.versionID) == [3, 4, 2])
        #expect(result.rawIDMap[.id(3)] == 3)
        #expect(result.rawIDMap[.id(2)] == 2)
    }

    @Test func emptyDesignResolvesNoIdentities() throws {
        let raw = RawDesign()
        let result = try loader.resolveIdentities(
            rawDesign: raw,
            identityStrategy: .createNew,
            identityManager: IdentityManager()
        )

        #expect(result.reserved.isEmpty)
        #expect(result.rawIDMap.isEmpty)
        #expect(result.objectIdentities.isEmpty)
        #expect(result.compositeIdentities.isEmpty)
        #expect(result.historyPointIDs.isEmpty)
    }

    @Test func rawIDRepresentationsResolveToDesignIdentities() throws {
        let raw = RawDesign(
            objects: [
                RawObject(versionID: .int(110), objectID: .int(10)),
                RawObject(versionID: .string("120"), objectID: .string("20")),
                RawObject(versionID: .id(130), objectID: .id(30))
            ],
            composites: [
                RawComposite(versionID: .int(210), compositeID: .int(40))
            ]
        )
        let result = try loader.resolveIdentities(
            rawDesign: raw,
            identityStrategy: .requireProvided,
            identityManager: IdentityManager()
        )

        #expect(result.rawIDMap[.int(110)] == 110)
        #expect(result.rawIDMap[.string("120")] == 120)
        #expect(result.rawIDMap[.id(130)] == 130)
        #expect(result.rawIDMap[.int(210)] == 210)
        #expect(result.rawIDMap[.int(40)] == 40)
        #expect(result.objectIdentities.map(\.versionID) == [110, 120, 130])
        #expect(result.objectIdentities.map(\.objectID) == [10, 20, 30])
        #expect(result.compositeIdentities[0].versionID == 210)
        #expect(result.compositeIdentities[0].compositeID == 40)
    }

    @Test func nonNumericStringIDsResolveToSharedGeneratedIdentity() throws {
        let raw = RawDesign(
            objects: [
                RawObject(versionID: .string("snap"), objectID: .string("object")),
                RawObject(versionID: .string("snap-2"), objectID: .string("object"))
            ]
        )
        let result = try loader.resolveIdentities(
            rawDesign: raw,
            identityStrategy: .requireProvided,
            identityManager: IdentityManager()
        )

        #expect(result.rawIDMap[.string("snap")] != nil)
        #expect(result.rawIDMap[.string("snap-2")] != nil)
        #expect(result.rawIDMap[.string("object")] != nil)
        #expect(result.objectIdentities.count == 2)
        #expect(result.objectIdentities[0].objectID == result.objectIdentities[1].objectID)
        #expect(result.reserved.count == 3)
    }
}

