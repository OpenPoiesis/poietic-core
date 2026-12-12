//
//  TransactionTests.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 11/12/2026.
//


import Testing
@testable import PoieticCore

@Suite struct TransactionTests {
    let design: Design
    
    init() throws {
        design = Design(metamodel: TestDomain.TestMetamodel)
    }
    
    @Test func reserveIfNeeded() async throws {
        let trans = design.beginTransaction()
        #expect(trans._reservations.isEmpty)
        #expect(trans.reserveIfNeeded(PersistentID(10), kind: .object))
        #expect(trans._reservations.contains(PersistentID(10)))
        #expect(trans._reservations.count == 1)

        #expect(trans.reserveIfNeeded(PersistentID(10), kind: .object))
        #expect(trans._reservations.contains(PersistentID(10)))
        #expect(trans._reservations.count == 1)

        #expect(!trans.reserveIfNeeded(PersistentID(10), kind: .composite))
        #expect(trans._reservations.count == 1)

        design.abortTransaction(trans)
    }
}
