//
//  DesignLoaderLoadIntoTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderLoadIntoTests {
    let loader: DesignLoader

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
    }

    @Test func rejectsUnknownMetamodelInDraft() throws {
        let metamodel = Metamodel(name: "TestMetamodel", merging: TestDomain.TestMetamodel)
        let loader = DesignLoader(metamodel: metamodel)
        let design = Design(metamodel: metamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        #expect(throws: DesignLoaderError.design(.unknownMetamodel("NoSuchMetamodel", expected: "TestMetamodel"))) {
            try loader.load(RawDesign(metamodelName: "NoSuchMetamodel"), into: draft)
        }
    }

    @Test func loadsObjectsIntoDraft() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let objectIDs = try loader.load(
            RawDesign(objects: [RawObject(typeName: "TestUnstructured")]),
            into: draft
        )

        #expect(objectIDs.count == 1)
        #expect(draft.objectIDs == objectIDs)
        #expect(draft.objects.count == 1)
        #expect(draft.hasChanges)
    }

    @Test func loadsCurrentMainVersionFromHistory() throws {
        // Roots and the history head choose the current main version to import.
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestNode",
                          versionID: .id(100),
                          objectID: .id(10),
                          topology: RawTopology("node")),
                RawObject(typeName: "TestNode",
                          versionID: .id(101),
                          objectID: .id(11),
                          topology: RawTopology("node"))
            ],
            composites: [
                RawComposite(versionID: .id(200),
                             compositeID: .id(20),
                             members: [.id(100)]),
                RawComposite(versionID: .id(201),
                             compositeID: .id(20),
                             members: [.id(101)])
            ],
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(300), sequence: 1, state: [.id(201)])
                ],
                head: .id(300),
                redo: []
            ),
            roots: ["main": .id(20)]
        )

        let objectIDs = try loader.load(raw, into: draft)

        #expect(objectIDs.count == 1)
        #expect(draft.objects.count == 1)
        #expect(draft.objects[0].versionID == 101)
        #expect(draft.objects[0].objectID == 11)
    }

    @Test func loadsAllObjectsWhenRawHasNoComposites() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestNode",
                          versionID: .id(100),
                          objectID: .id(10),
                          topology: RawTopology("node")),
                RawObject(typeName: "TestNode",
                          versionID: .id(101),
                          objectID: .id(11),
                          topology: RawTopology("node")),
                RawObject(typeName: "TestEdge",
                          versionID: .id(102),
                          objectID: .id(12),
                          topology: RawTopology("edge", references: [.id(10), .id(11)]))
            ]
        )

        let objectIDs = try loader.load(raw, into: draft)

        #expect(objectIDs.count == 3)
        #expect(draft.objects.count == 3)
        let edge = try #require(draft.objects.first(where: { $0.objectID == 12 }))
        #expect(edge.topology == .edge(ObjectID(10), ObjectID(11)))
    }

    @Test func rejectsMissingMainRootWhenCompositesExist() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(200), compositeID: .id(20))
            ]
        )

        #expect(throws: DesignLoaderError.design(.missingMainRoot)) {
            _ = try loader.load(raw, into: draft)
        }
    }

    @Test func rejectsMissingHistoryWhenCompositesExist() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(200), compositeID: .id(20))
            ],
            roots: ["main": .id(20)]
        )

        #expect(throws: DesignLoaderError.design(.missingHistory)) {
            _ = try loader.load(raw, into: draft)
        }
    }

    @Test func rejectsMissingHistoryHead() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(200), compositeID: .id(20))
            ],
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(300), sequence: 1)],
                head: nil,
                redo: []
            ),
            roots: ["main": .id(20)]
        )

        #expect(throws: DesignLoaderError.design(.missingHistoryHead)) {
            _ = try loader.load(raw, into: draft)
        }
    }

    @Test func rejectsUnknownCurrentVersion() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(200), compositeID: .id(20))
            ],
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(300), sequence: 1, state: [.id(999)])
                ],
                head: .id(300),
                redo: []
            ),
            roots: ["main": .id(20)]
        )

        #expect(throws: DesignLoaderError.design(.missingCurrentMainVersion(.id(20)))) {
            _ = try loader.load(raw, into: draft)
        }
    }

    @Test func rejectsBrokenObjectReference() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestEdge",
                          versionID: .id(100),
                          objectID: .id(30),
                          topology: RawTopology("edge", references: [.id(10), .id(20)]))
            ]
        )

        #expect(throws: DesignLoaderError.item(.objects, 0, .unknownID(.id(10)))) {
            _ = try loader.load(raw, into: draft)
        }
    }

    @Test func rejectsDuplicateObjectIdentity() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestNode", versionID: .id(100), objectID: .id(10)),
                RawObject(typeName: "TestNode", versionID: .id(101), objectID: .id(10))
            ]
        )

        #expect(throws: DesignLoaderError.item(.objects, 1, .duplicateObject(10, index: 1))) {
            _ = try loader.load(raw, into: draft)
        }
    }

    @Test func draftLoadDoesNotMutateDesignBeforeCommit() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let initialTransaction = design.beginTransaction()
        let initialDraft = initialTransaction.createComposite()
        try design.commit(initialTransaction)
        let initialVersionID = initialDraft.id
        let originalVersionIDs = design.compositeVersions.map(\.id)

        let transaction = design.beginTransaction()
        let draft = transaction.create(deriving: initialVersionID)
        _ = try loader.load(
            RawDesign(objects: [RawObject(typeName: "TestNode", objectID: .id(10))]),
            into: draft
        )

        #expect(draft.objects.count == 1)
        #expect(design.compositeVersions.map(\.id) == originalVersionIDs)
        #expect(design.compositeVersion(draft.id) == nil)

        design.abortTransaction(transaction)
    }

    @Test func createNewIgnoresProvidedIdentities() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestNode", versionID: .id(100), objectID: .id(10))
            ]
        )

        try loader.load(raw, into: draft, identityStrategy: .createNew)

        #expect(draft.objects.count == 1)
        #expect(draft.objects[0].versionID != 100)
        #expect(draft.objects[0].objectID != 10)
    }

    @Test func preserveOrCreateKeepsAvailableIdentities() throws {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestNode", versionID: .id(100), objectID: .id(10))
            ]
        )

        try loader.load(raw, into: draft, identityStrategy: .preserveOrCreate)

        #expect(draft.objects.count == 1)
        #expect(draft.objects[0].versionID == 100)
        #expect(draft.objects[0].objectID == 10)
    }

    @Test func repeatedLoadCreatesNewObjects() throws {
        // Default preserveOrCreate gives a second import fresh identities.
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        let raw = RawDesign(
            objects: [
                RawObject(typeName: "TestNode", versionID: .id(100), objectID: .id(10))
            ]
        )

        try loader.load(raw, into: draft)
        try loader.load(raw, into: draft)

        #expect(draft.objects.count == 2)
        #expect(draft.objects[0].versionID != draft.objects[1].versionID)
        #expect(draft.objects[0].objectID != draft.objects[1].objectID)
    }
}
