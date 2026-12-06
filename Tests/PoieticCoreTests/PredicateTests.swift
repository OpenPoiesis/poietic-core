//
//  PredicateTests.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 13/11/2024.
//

import Testing
@testable import PoieticCore

@Suite struct PredicateTest {
    let design: Design
    let frame: CompositeVersion
    let empty: ObjectVersion
    let textObject: ObjectVersion

    init() throws {
        design = Design()
        
        empty = ObjectVersion(type: TestDomain.Types.TestUnstructured,
                               snapshotID: design.identityManager.reserveNew(type: .objectVersion),
                               objectID: design.identityManager.reserveNew(type: .object))
        textObject = ObjectVersion(type: TestDomain.Types.DefaultText,
                                    snapshotID: design.identityManager.reserveNew(type: .objectVersion),
                                    objectID: design.identityManager.reserveNew(type: .object))
        
        frame = CompositeVersion(design: design,
                            id: design.identityManager.reserveNew(type: .compositeVersion),
                            snapshots: [empty, textObject]
        )
    }

    
    @Test func anyPredicate() throws {
        #expect(Predicate.any.match(empty, in: frame))
    }

    @Test func notPredicate() throws {
        let predicate = Predicate.not(.any)
        #expect(!predicate.match(empty, in: frame))
    }
    @Test func typePredicate() throws {
        #expect(Predicate.isType("TestUnstructured").match(empty, in: frame))
        #expect(!Predicate.isType("TestEdge").match(empty, in: frame))
    }
    @Test func traitPredicate() throws {
        #expect(Predicate.hasTrait("DefaultText").match(textObject, in: frame))
        #expect(!Predicate.hasTrait("NoDefaultText").match(textObject, in: frame))
    }

}
