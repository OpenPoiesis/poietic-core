//
//  DesignLoaderHistoryTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderHistoryTests {
    let loader: DesignLoader

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
    }

    private func resolveHistory(_ raw: RawDesign)
    throws (DesignLoaderError) -> History
    {
        let identities = try loader.resolveIdentities(
            rawDesign: raw,
            identityStrategy: .requireProvided,
            identityManager: IdentityManager()
        )
        return try loader.resolveHistory(rawDesign: raw, identities: identities)
    }

    @Test func loadsHistoryPointsHeadAndRedo() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(100), compositeID: .id(50)),
                RawComposite(versionID: .id(101), compositeID: .id(50))
            ],
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(1), sequence: 1, state: [.id(100)]),
                    RawHistoryPoint(id: .id(2), sequence: 2, base: .id(1), state: [.id(101)]),
                    RawHistoryPoint(id: .id(3), sequence: 3, base: .id(2), state: [.id(100)])
                ],
                head: .id(2),
                redo: [.id(3)]
            )
        )
        let history = try resolveHistory(raw)

        #expect(history.points.map(\.id) == [1, 2, 3])
        #expect(history.headID == 2)
        #expect(history.head?.id == 2)
        #expect(history.redoPoints == [3])
        #expect(history.points[1].state == [CompositeID(50): CompositeVersionID(101)])
    }

    @Test func preservesBaseSequenceAndState() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(100), compositeID: .id(1))
            ],
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(10), sequence: 5, state: [.id(100)]),
                    RawHistoryPoint(id: .id(20), sequence: 10, base: .id(10), state: [.id(100)])
                ],
                head: .id(20),
                redo: []
            )
        )
        let history = try resolveHistory(raw)

        #expect(history.points.map(\.id) == [10, 20])
        #expect(history.points.map(\.sequence) == [5, 10])
        #expect(history.points[0].base == nil)
        #expect(history.points[1].base == 10)
        #expect(history.points[0].state == [CompositeID(1): CompositeVersionID(100)])
        #expect(history.points[1].state == [CompositeID(1): CompositeVersionID(100)])
    }

    @Test func rejectsDuplicateSequence() throws {
        let raw = RawDesign(
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(1), sequence: 1),
                    RawHistoryPoint(id: .id(2), sequence: 1)
                ],
                head: .id(1),
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.item(.history, 1, .duplicateSequence(1))) {
            _ = try resolveHistory(raw)
        }
    }

    @Test func rejectsUnknownBasePoint() throws {
        let raw = RawDesign(
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(1), sequence: 1, base: .id(999))
                ],
                head: .id(1),
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.item(
            .history, 0, .unknownBaseHistoryPoint(.id(999))
        )) {
            _ = try resolveHistory(raw)
        }
    }

    @Test func rejectsBaseThatIsNotAHistoryPoint() throws {
        // A base ID must resolve to a history point, not another entity kind.
        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(500), objectID: .id(50))
            ],
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(1), sequence: 1, base: .id(500))
                ],
                head: .id(1),
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.item(
            .history, 0, .unknownBaseHistoryPoint(.id(500))
        )) {
            _ = try resolveHistory(raw)
        }
    }

    @Test func rejectsBasePointAfterDependentPoint() throws {
        // A base must name an earlier point.
        let raw = RawDesign(
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(1), sequence: 1, base: .id(2)),
                    RawHistoryPoint(id: .id(2), sequence: 2)
                ],
                head: .id(2),
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.item(
            .history, 0, .baseHistoryPointNotEarlier(.id(2))
        )) {
            _ = try resolveHistory(raw)
        }
    }

    @Test func rejectsCycleInBaseRelation() throws {
        // A cycle necessarily contains a base that is not earlier.
        let raw = RawDesign(
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(1), sequence: 1, base: .id(2)),
                    RawHistoryPoint(id: .id(2), sequence: 2, base: .id(1))
                ],
                head: .id(1),
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.item(
            .history, 0, .baseHistoryPointNotEarlier(.id(2))
        )) {
            _ = try resolveHistory(raw)
        }
    }

    @Test func rejectsMissingHead() throws {
        let raw = RawDesign(
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(1), sequence: 1)],
                head: nil,
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.design(.missingHistoryHead)) {
            _ = try resolveHistory(raw)
        }
    }

    @Test func rejectsUnknownHistoryHead() throws {
        let raw = RawDesign(
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(1), sequence: 1)],
                head: .id(999),
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.design(.unknownHistoryHead(.id(999)))) {
            _ = try resolveHistory(raw)
        }
    }

    @Test func rejectsUnknownRedoPoint() throws {
        let raw = RawDesign(
            history: RawHistory(
                points: [RawHistoryPoint(id: .id(1), sequence: 1)],
                head: .id(1),
                redo: [.id(999)]
            )
        )

        #expect(throws: DesignLoaderError.design(.unknownRedoPoint(.id(999)))) {
            _ = try resolveHistory(raw)
        }
    }

    @Test func rejectsStateWithUnknownComposite() throws {
        let raw = RawDesign(
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(1), sequence: 1, state: [.id(999)])
                ],
                head: .id(1),
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.item(.history, 0, .unknownID(.id(999)))) {
            _ = try resolveHistory(raw)
        }
    }

    @Test func rejectsStateWithWrongCompositeVersion() throws {
        let raw = RawDesign(
            objects: [
                RawObject(versionID: .id(500), objectID: .id(50))
            ],
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(1), sequence: 1, state: [.id(500)])
                ],
                head: .id(1),
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.item(.history, 0, .unknownID(.id(500)))) {
            _ = try resolveHistory(raw)
        }
    }

    @Test func rejectsDuplicateCompositeSelection() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(100), compositeID: .id(50)),
                RawComposite(versionID: .id(101), compositeID: .id(50))
            ],
            history: RawHistory(
                points: [
                    RawHistoryPoint(id: .id(1), sequence: 1, state: [.id(100), .id(101)])
                ],
                head: .id(1),
                redo: []
            )
        )

        #expect(throws: DesignLoaderError.item(
            .history, 0, .duplicateCompositeSelection(.id(101))
        )) {
            _ = try resolveHistory(raw)
        }
    }
}
