//
//  DesignLoaderHistoryTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderHistoryTests {
    @Test func loadsHistoryPointsHeadAndRedo() {
    }

    @Test func preservesBaseSequenceAndState() {
    }

    @Test func rejectsDuplicateSequence() {
    }

    @Test func rejectsUnknownBasePoint() {
    }

    @Test func rejectsBaseThatIsNotAHistoryPoint() {
        // A base ID must resolve to a history point, not another entity kind.
    }

    @Test func rejectsBasePointAfterDependentPoint() {
        // A base must name an earlier point.
    }

    @Test func rejectsCycleInBaseRelation() {
    }

    @Test func rejectsMissingHead() {
    }

    @Test func rejectsStateWithUnknownComposite() {
    }

    @Test func rejectsStateWithWrongCompositeVersion() {
    }
}
