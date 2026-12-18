//
//  DesignLoaderRootsTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderRootsTests {
    @Test func loadsNamedRoots() {
    }

    @Test func loadsMainRoot() {
    }

    @Test func allowsNoRoots() {
    }

    @Test func rejectsUnknownRootComposite() {
    }

    @Test func rejectsRootThatIsNotAComposite() {
        // Root values must resolve to composite identities.
    }

    @Test func allowsRootsWithoutHistory() {
        // Roots are document names and do not require history points.
    }
}
