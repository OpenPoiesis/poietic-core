//
//  DesignLoaderValidationTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderValidationTests {
    let loader: DesignLoader

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
    }

    @Test func acceptsEmptyRawDesign() throws {
        try loader.validate(rawDesign: RawDesign())
    }

    @Test func duplicateObjectVersionID() throws {
        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(10)),
                RawObject(versionID: .id(20)),
                RawObject(versionID: .id(10))
            ]
        )

        #expect(throws: DesignLoaderError.item(.objects, 2, .duplicateForeignID(.id(10)))) {
            try loader.validate(rawDesign: raw)
        }
    }

    @Test func duplicateCompositeVersionID() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(11)),
                RawComposite(versionID: .id(21)),
                RawComposite(versionID: .id(11))
            ]
        )

        #expect(throws: DesignLoaderError.item(.composites, 2, .duplicateForeignID(.id(11)))) {
            try loader.validate(rawDesign: raw)
        }
    }

    @Test func duplicateHistoryPointID() throws {
        let raw = RawDesign(
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(30), sequence: 1),
                    RawHistoryPoint(id: .id(40), sequence: 2),
                    RawHistoryPoint(id: .id(30), sequence: 3)
                ],
                head: .id(30),
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.item(.history, 2, .duplicateForeignID(.id(30)))) {
            try loader.validate(rawDesign: raw)
        }
    }

    @Test func duplicateIDAcrossEntityKinds() throws {
        let objectAndComposite = RawDesign(
            objects: [RawObject(versionID: .id(10))],
            composites: [RawComposite(versionID: .id(10))]
        )
        #expect(throws: DesignLoaderError.item(.composites, 0, .duplicateForeignID(.id(10)))) {
            try loader.validate(rawDesign: objectAndComposite)
        }

        let objectAndHistory = RawDesign(
            objects: [RawObject(versionID: .id(20))],
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(20), sequence: 1)],
                head: .id(20),
                redo: []
            )
        )
        #expect(throws: DesignLoaderError.item(.history, 0, .duplicateForeignID(.id(20)))) {
            try loader.validate(rawDesign: objectAndHistory)
        }

        let compositeAndHistory = RawDesign(
            composites: [RawComposite(versionID: .id(30))],
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(30), sequence: 1)],
                head: .id(30),
                redo: []
            )
        )
        #expect(throws: DesignLoaderError.item(.history, 0, .duplicateForeignID(.id(30)))) {
            try loader.validate(rawDesign: compositeAndHistory)
        }
    }

    @Test func acceptsSharedObjectIdentityIDs() throws {
        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(110), objectID: .id(10)),
                RawObject(versionID: .id(120), objectID: .id(10))
            ]
        )

        try loader.validate(rawDesign: raw)
    }

    @Test func acceptsSharedCompositeIdentityIDs() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(210), compositeID: .id(20)),
                RawComposite(versionID: .id(220), compositeID: .id(20))
            ]
        )

        try loader.validate(rawDesign: raw)
    }

    @Test func rejectsSharedIDAcrossEntityKinds() throws {
        let objectAndHistory = RawDesign(
            objects: [RawObject(objectID: .id(30))],
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(30), sequence: 1)],
                head: .id(30),
                redo: []
            )
        )
        #expect(throws: DesignLoaderError.item(.history, 0, .duplicateForeignID(.id(30)))) {
            try loader.validate(rawDesign: objectAndHistory)
        }

        let compositeAndHistory = RawDesign(
            composites: [RawComposite(compositeID: .id(40))],
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(40), sequence: 1)],
                head: .id(40),
                redo: []
            )
        )
        #expect(throws: DesignLoaderError.item(.history, 0, .duplicateForeignID(.id(40)))) {
            try loader.validate(rawDesign: compositeAndHistory)
        }

        let objectAndComposite = RawDesign(
            objects: [RawObject(objectID: .id(50))],
            composites: [RawComposite(compositeID: .id(50))]
        )
        #expect(throws: DesignLoaderError.item(.composites, 0, .duplicateForeignID(.id(50)))) {
            try loader.validate(rawDesign: objectAndComposite)
        }
    }
}
