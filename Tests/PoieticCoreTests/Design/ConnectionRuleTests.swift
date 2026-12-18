//
//  Test.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 20/02/2025.
//

import Testing
@testable import PoieticCore

@Suite struct ConnectionRuleTest {
    let metamodel: Metamodel
    let design: Design
    let checker: ConstraintChecker
    
    init() throws {
        self.metamodel = TestDomain.TestMetamodel
        self.design = Design(metamodel: self.metamodel)
        self.checker = ConstraintChecker(metamodel)
    }
    
    @Test func testAnyConnection() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let stock = draft.createNode(TestDomain.Types.Stock)
        let flow = draft.createNode(TestDomain.Types.FlowRate)
        let edge = draft.createEdge(TestDomain.Types.Arrow, origin: stock.objectID, target: flow.objectID)
        try design.commit(transaction)

        let result = try #require(design.compositeVersion(draft.id))
        
        try checker.validate(edge: result.edge(edge.objectID)!, in: result)
    }
    
    @Test func noRuleForEdge() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let a = draft.createNode(TestDomain.Types.Stock)
        let b = draft.createNode(TestDomain.Types.Stock)
        let e = draft.createEdge(TestDomain.Types.IllegalEdge, origin: a.objectID, target: b.objectID)
        
        #expect {
            try design.commit(transaction)
            // try checker.validate(edge: frozen.edge(e.objectID)!, in: frozen)
        }
        throws: {
            guard let error = $0 as? CommitError,
                  let validation = error.validation[draft.id],
                  case let .edgeRuleViolation(objectID, violation) = validation
            else {
                return false
            }
            switch violation {
            case .edgeNotAllowed: return objectID == e.objectID
            default: return false
            }
        }
    }
    
    @Test func noRuleSatisfied() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let a = draft.createNode(TestDomain.Types.Stock)
        let b = draft.createNode(TestDomain.Types.Stock)
        let e = draft.createEdge(TestDomain.Types.Flow, origin: a.objectID, target: b.objectID)
        
        #expect {
            try checker.validate(edge: draft.edge(e.objectID)!, in: draft)
        }
        throws: {
            guard let error = $0 as? EdgeRuleViolation else {
                Issue.record("Invalid error thrown")
                return false
            }
            switch error {
            case .noRuleSatisfied: return true
            default: return false
            }
        }
    }
    
    @Test func incomingCardinalityNotSatisfied() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let a = draft.createNode(TestDomain.Types.Stock)
        let b = draft.createNode(TestDomain.Types.FlowRate)
        let e1 = draft.createEdge(TestDomain.Types.Flow, origin: a.objectID, target: b.objectID)
        let e2 = draft.createEdge(TestDomain.Types.Flow, origin: a.objectID, target: b.objectID)
        
        #expect {
            try checker.validate(edge: draft.edge(e1.objectID)!, in: draft)
        }
        throws: {
            guard let error = $0 as? EdgeRuleViolation else {
                return false
            }
            guard case let .cardinalityViolation(_, direction) = error else {
                return false
            }
            return direction == .incoming
        }

        // Both edges should have the same error
        #expect {
            try checker.validate(edge: draft.edge(e2.objectID)!, in: draft)
        }
        throws: {
            guard let error = $0 as? EdgeRuleViolation else {
                return false
            }
            guard case let .cardinalityViolation(_, direction) = error else {
                return false
            }
            return direction == .incoming
        }
    }
    @Test func outgoingCardinalityNotSatisfied() throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let a = draft.createNode(TestDomain.Types.FlowRate)
        let b = draft.createNode(TestDomain.Types.Stock)
        let e1 = draft.createEdge(TestDomain.Types.Flow, origin: a.objectID, target: b.objectID)
        let e2 = draft.createEdge(TestDomain.Types.Flow, origin: a.objectID, target: b.objectID)
        
        #expect {
            try checker.validate(edge: draft.edge(e1.objectID)!, in: draft)
        }
        throws: {
            guard let error = $0 as? EdgeRuleViolation else {
                return false
            }
            guard case let .cardinalityViolation(_, direction) = error else {
                return false
            }
            return direction == .outgoing
        }

        // Both edges should have the same error
        #expect {
            try checker.validate(edge: draft.edge(e2.objectID)!, in: draft)
        }
        throws: {
            guard let error = $0 as? EdgeRuleViolation else {
                return false
            }
            guard case let .cardinalityViolation(_, direction) = error else {
                return false
            }
            return direction == .outgoing
        }
    }
    @Test func canConnect() async throws {
        let transaction = design.beginTransaction()
        let draft = transaction.createComposite()
        let stock = draft.createNode(TestDomain.Types.Stock)
        let rate = draft.createNode(TestDomain.Types.FlowRate)
        let _ = draft.createEdge(TestDomain.Types.Flow, origin: stock.objectID, target: rate.objectID)
        try design.commit(transaction)
        
        let result = try #require(design.compositeVersion(draft.id))
        
        #expect(checker.canConnect(type: TestDomain.Types.Arrow, from: stock.objectID, to: rate.objectID, in: result))
        #expect(!checker.canConnect(type: TestDomain.Types.IllegalEdge, from: stock.objectID, to: rate.objectID, in: result))
        // Cardinality violation
        #expect(!checker.canConnect(type: TestDomain.Types.Flow, from: stock.objectID, to: rate.objectID, in: result))
        #expect(checker.canConnect(type: TestDomain.Types.Flow, from: rate.objectID, to: stock.objectID, in: result))
    }
}
