//
//  CopyPasteTests.swift
//  poietic-core
//

import Foundation
import Testing
@testable import PoieticCore

@Suite struct CopyPasteTests {
    let loader: DesignLoader

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
    }

    private func makeSourceDesign() throws -> (Design, CompositeVersionID) {
        let design = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()

        draft.create(TestDomain.Types.TestNode,
                     objectID: ObjectID(10),
                     versionID: ObjectVersionID(100),
                     topology: .node,
                     attributes: ["name": Variant("a")])
        draft.create(TestDomain.Types.TestNode,
                     objectID: ObjectID(11),
                     versionID: ObjectVersionID(101),
                     topology: .node,
                     attributes: ["name": Variant("b")])
        draft.create(TestDomain.Types.TestEdge,
                     objectID: ObjectID(12),
                     versionID: ObjectVersionID(102),
                     topology: .edge(ObjectID(10), ObjectID(11)),
                     attributes: ["name": Variant("edge")])
        try design.commit(transaction)
        return (design, draft.id)
    }

    private func clipboardPayload(from design: Design,
                                  versionID: CompositeVersionID,
                                  objectIDs: [ObjectID]) throws -> RawDesign
    {
        let version = try #require(design.compositeVersion(versionID))
        let objects = DesignExtractor().extractPruning(
            objects: objectIDs,
            composite: version
        )
        return RawDesign(
            metamodelName: design.metamodel.name,
            metamodelVersion: design.metamodel.version,
            objects: objects
        )
    }

    private func roundTripClipboardPayload(_ payload: RawDesign) throws -> RawDesign {
        let writer = JSONDesignWriter()
        let text: String? = writer.write(payload)
        let data = Data(try #require(text).utf8)
        return try JSONDesignReader().read(data: data)
    }

    @Test func pastesCompleteSelectionIntoNewDesignPreservingIdentities() throws {
        let (source, versionID) = try makeSourceDesign()
        let payload = try clipboardPayload(
            from: source,
            versionID: versionID,
            objectIDs: [ObjectID(10), ObjectID(11), ObjectID(12)]
        )
        let clipboard = try roundTripClipboardPayload(payload)

        let target = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = target.beginTransaction()
        let draft = transaction.createComposite()
        let pastedIDs = try loader.load(clipboard, into: draft)
        try target.commit(transaction)

        #expect(pastedIDs == [ObjectID(10), ObjectID(11), ObjectID(12)])
        let current = try #require(target.compositeVersion(draft.id))
        #expect(current.objects.count == 3)
        #expect(current.object(ObjectID(12))?.topology == .edge(ObjectID(10), ObjectID(11)))
        #expect(current.object(ObjectID(10))?.attributes["name"] == Variant("a"))
    }

    @Test func copiesSelectionFromNonCurrentVersion() throws {
        // The extracted content must come from the requested composite version, not the current one.
        let source = Design(metamodel: TestDomain.TestMetamodel)

        let transaction1 = source.beginTransaction()
        let draft1 = transaction1.createComposite()
        draft1.create(TestDomain.Types.TestNode,
                      objectID: ObjectID(10),
                      versionID: ObjectVersionID(100),
                      topology: .node,
                      attributes: ["name": Variant("old")])
        try source.commit(transaction1)

        let transaction2 = source.beginTransaction()
        let draft2 = transaction2.create(deriving: draft1.id)
        let node = draft2.mutate(ObjectID(10))
        node["name"] = Variant("new")
        try source.commit(transaction2)

        let current = try #require(source.compositeVersion(draft2.id))
        #expect(current.object(ObjectID(10))?.attributes["name"] == Variant("new"))

        let payload = try clipboardPayload(
            from: source,
            versionID: draft1.id,
            objectIDs: [ObjectID(10)]
        )
        #expect(payload.objects.first?.versionID == .id(100))
        #expect(payload.objects.first?.attributes["name"] == Variant("old"))

        let target = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = target.beginTransaction()
        let draft = transaction.createComposite()
        try loader.load(payload, into: draft)
        try target.commit(transaction)

        #expect(target.objectVersion(ObjectVersionID(100))?.attributes["name"] == Variant("old"))
    }

    @Test func prunesEdgesWithUnselectedEndpointsWhenPasting() throws {
        // Selected edges survive only when both endpoints are in the copied selection.
        let source = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = source.beginTransaction()
        let draft = transaction.createComposite()

        draft.create(TestDomain.Types.TestNode,
                     objectID: ObjectID(10),
                     versionID: ObjectVersionID(100),
                     topology: .node)
        draft.create(TestDomain.Types.TestNode,
                     objectID: ObjectID(11),
                     versionID: ObjectVersionID(101),
                     topology: .node)
        draft.create(TestDomain.Types.TestNode,
                     objectID: ObjectID(12),
                     versionID: ObjectVersionID(102),
                     topology: .node)
        draft.create(TestDomain.Types.TestEdge,
                     objectID: ObjectID(13),
                     versionID: ObjectVersionID(103),
                     topology: .edge(ObjectID(10), ObjectID(11)))
        draft.create(TestDomain.Types.TestEdge,
                     objectID: ObjectID(14),
                     versionID: ObjectVersionID(104),
                     topology: .edge(ObjectID(11), ObjectID(12)))
        try source.commit(transaction)

        let payload = try clipboardPayload(
            from: source,
            versionID: draft.id,
            objectIDs: [ObjectID(10), ObjectID(11), ObjectID(13), ObjectID(14)]
        )

        #expect(payload.objects.map(\.objectID) == [
            .id(10), .id(11), .id(13)
        ])

        let target = Design(metamodel: TestDomain.TestMetamodel)
        let targetTransaction = target.beginTransaction()
        let targetDraft = targetTransaction.createComposite()
        try loader.load(payload, into: targetDraft)
        try target.commit(targetTransaction)

        let current = try #require(target.compositeVersion(targetDraft.id))
        #expect(current.objects.count == 3)
        #expect(target.objectVersion(ObjectVersionID(102)) == nil)
        #expect(target.objectVersion(ObjectVersionID(104)) == nil)
        #expect(target.objectVersion(ObjectVersionID(103))?.topology == .edge(ObjectID(10), ObjectID(11)))
    }

    @Test func pastesSelectionIntoDerivedDraftWithNewIdentities() throws {
        // A paste into the same design must regenerate unavailable identities and rewire edges.
        let (design, versionID) = try makeSourceDesign()
        let payload = try clipboardPayload(
            from: design,
            versionID: versionID,
            objectIDs: [ObjectID(10), ObjectID(11), ObjectID(12)]
        )

        let transaction = design.beginTransaction()
        let draft = transaction.create(deriving: versionID)
        let pastedIDs = try loader.load(payload, into: draft)
        try design.commit(transaction)

        #expect(pastedIDs[0] != 10)
        #expect(pastedIDs[1] != 11)
        #expect(pastedIDs[2] != 12)

        let current = try #require(design.compositeVersion(draft.id))
        #expect(current.objects.count == 6)
        #expect(current.object(pastedIDs[2])?.topology
                == .edge(pastedIDs[0], pastedIDs[1]))
        #expect(current.object(ObjectID(12))?.topology == .edge(ObjectID(10), ObjectID(11)))
    }

    @Test func repeatedPasteCreatesIndependentCopies() throws {
        // Each paste gets its own objects and its edges point to its own copy.
        let (design, versionID) = try makeSourceDesign()
        let payload = try clipboardPayload(
            from: design,
            versionID: versionID,
            objectIDs: [ObjectID(10), ObjectID(11), ObjectID(12)]
        )

        let transaction1 = design.beginTransaction()
        let draft1 = transaction1.create(deriving: versionID)
        let pasted1 = try loader.load(payload, into: draft1)
        try design.commit(transaction1)

        let transaction2 = design.beginTransaction()
        let draft2 = transaction2.create(deriving: draft1.id)
        let pasted2 = try loader.load(payload, into: draft2)
        try design.commit(transaction2)

        let current = try #require(design.compositeVersion(draft2.id))
        #expect(current.objects.count == 9)
        #expect(current.object(pasted1[2])?.topology == .edge(pasted1[0], pasted1[1]))
        #expect(current.object(pasted2[2])?.topology == .edge(pasted2[0], pasted2[1]))
        #expect(Set([pasted1[0], pasted1[1], pasted1[2],
                    pasted2[0], pasted2[1], pasted2[2]]).count == 6)
    }

    @Test func extractedSelectionLoadsAsContentOnlyDesign() throws {
        // The extracted clipboard payload can also go through the whole-design loader and implicit main composite.
        let (source, versionID) = try makeSourceDesign()
        let payload = try clipboardPayload(
            from: source,
            versionID: versionID,
            objectIDs: [ObjectID(10), ObjectID(11), ObjectID(12)]
        )
        let clipboard = try roundTripClipboardPayload(payload)

        let design = try loader.load(clipboard)

        #expect(design.mainCompositeID != nil)
        #expect(design.roots["main"]?.compositeID == design.mainCompositeID)
        #expect(design.currentVersionID != nil)
        #expect(design.currentVersion?.objects.count == 3)
        #expect(design.currentVersion?.object(ObjectID(12))?.topology
                == .edge(ObjectID(10), ObjectID(11)))
        #expect(design.objectVersion(ObjectVersionID(100))?.attributes["name"] == Variant("a"))
    }

    @Test func emptySelectionPastesNothing() throws {
        let (design, versionID) = try makeSourceDesign()
        let payload = try clipboardPayload(
            from: design,
            versionID: versionID,
            objectIDs: []
        )
        #expect(payload.objects.isEmpty)

        let transaction = design.beginTransaction()
        let draft = transaction.create(deriving: versionID)
        let pastedIDs = try loader.load(payload, into: draft)

        #expect(pastedIDs.isEmpty)
        #expect(draft.objects.count == 3)
        #expect(!draft.hasChanges)

        design.abortTransaction(transaction)
    }

    @Test func pastesSelectionWithPartialIdentityConflicts() throws {
        // Some copied identities are available, some conflict; references must follow the resolved identities.
        let source = Design(metamodel: TestDomain.TestMetamodel)
        let sourceTransaction = source.beginTransaction()
        let sourceDraft = sourceTransaction.createComposite()
        sourceDraft.create(TestDomain.Types.TestNode,
                           objectID: ObjectID(100),
                           versionID: ObjectVersionID(1000),
                           topology: .node,
                           attributes: ["name": Variant("a")])
        sourceDraft.create(TestDomain.Types.TestNode,
                           objectID: ObjectID(200),
                           versionID: ObjectVersionID(2000),
                           topology: .node,
                           attributes: ["name": Variant("b")])
        sourceDraft.create(TestDomain.Types.TestEdge,
                           objectID: ObjectID(300),
                           versionID: ObjectVersionID(3000),
                           topology: .edge(ObjectID(100), ObjectID(200)))
        try source.commit(sourceTransaction)

        let payload = try clipboardPayload(
            from: source,
            versionID: sourceDraft.id,
            objectIDs: [ObjectID(100), ObjectID(200), ObjectID(300)]
        )

        let target = Design(metamodel: TestDomain.TestMetamodel)
        let targetTransaction1 = target.beginTransaction()
        let targetDraft1 = targetTransaction1.createComposite()
        targetDraft1.create(TestDomain.Types.TestNode,
                            objectID: ObjectID(100),
                            versionID: ObjectVersionID(500),
                            topology: .node,
                            attributes: ["name": Variant("existing")])
        try target.commit(targetTransaction1)

        let targetTransaction2 = target.beginTransaction()
        let targetDraft2 = targetTransaction2.create(deriving: targetDraft1.id)
        let pastedIDs = try loader.load(payload, into: targetDraft2)
        try target.commit(targetTransaction2)

        #expect(pastedIDs.count == 3)
        #expect(pastedIDs[0] != 100)
        #expect(pastedIDs[1] == 200)
        #expect(pastedIDs[2] == 300)

        #expect(target.objectVersion(ObjectVersionID(1000))?.objectID == pastedIDs[0])
        #expect(target.objectVersion(ObjectVersionID(500))?.objectID == 100)

        let current = try #require(target.compositeVersion(targetDraft2.id))
        #expect(current.objects.count == 4)
        #expect(current.object(pastedIDs[2])?.topology
                == .edge(pastedIDs[0], ObjectID(200)))
    }
}
