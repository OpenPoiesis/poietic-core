//
//  JSONDesignReaderTests.swift
//  poietic-core
//

import Foundation
import Testing
@testable import PoieticCore

@Suite struct JSONDesignReaderTests {
    @Test func rejectsInvalidJSON() {
    }

    @Test func rejectsMissingFormatVersion() {
    }

    @Test func rejectsUnknownFormatVersion() {
    }

    @Test func dispatchesToCurrentFormat() {
        // The reader tries the current format before legacy formats.
    }
}
