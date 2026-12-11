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
    let composite: CompositeVersion
    let empty: ObjectVersion
    let textObject: ObjectVersion

    init() throws {
        design = Design()
        
        empty = ObjectVersion(type: TestDomain.Types.TestUnstructured,
                              versionID: design.identityManager.reserveNew(type: .objectVersion),
                              objectID: design.identityManager.reserveNew(type: .object))
        textObject = ObjectVersion(type: TestDomain.Types.DefaultText,
                                   versionID: design.identityManager.reserveNew(type: .objectVersion),
                                   objectID: design.identityManager.reserveNew(type: .object))
        
        composite = CompositeVersion(compositeID: design.identityManager.reserveNew(type: .composite),
                                     versionID: design.identityManager.reserveNew(type: .compositeVersion),
                                     objects: [empty, textObject]
        )
    }

    
    @Test func anyPredicate() throws {
        #expect(Predicate.any.match(empty, in: composite))
    }

    @Test func notPredicate() throws {
        let predicate = Predicate.not(.any)
        #expect(!predicate.match(empty, in: composite))
    }
    @Test func typePredicate() throws {
        #expect(Predicate.isType("TestUnstructured").match(empty, in: composite))
        #expect(!Predicate.isType("TestEdge").match(empty, in: composite))
    }
    @Test func traitPredicate() throws {
        #expect(Predicate.hasTrait("DefaultText").match(textObject, in: composite))
        #expect(!Predicate.hasTrait("NoDefaultText").match(textObject, in: composite))
    }

}
