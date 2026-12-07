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
        let frame = design.createVersion()
        let stock = frame.createNode(TestDomain.Types.Stock)
        let flow = frame.createNode(TestDomain.Types.FlowRate)
        let edge = frame.createEdge(TestDomain.Types.Arrow, origin: stock.objectID, target: flow.objectID)
        let frozen = try design.accept(frame)
        
        try checker.validate(edge: frozen.edge(edge.objectID)!, in: frozen)
    }
    
    @Test func noRuleForEdge() throws {
        let frame = design.createVersion()
        let a = frame.createNode(TestDomain.Types.Stock)
        let b = frame.createNode(TestDomain.Types.Stock)
        let e = frame.createEdge(TestDomain.Types.IllegalEdge, origin: a.objectID, target: b.objectID)
        
        #expect {
            try design.accept(frame)
            // try checker.validate(edge: frozen.edge(e.objectID)!, in: frozen)
        }
        throws: {
            guard let error = $0 as? CompositeValidationError,
                  case let .edgeRuleViolation(objectID, violation) = error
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
        let frame = design.createVersion()
        let a = frame.createNode(TestDomain.Types.Stock)
        let b = frame.createNode(TestDomain.Types.Stock)
        let e = frame.createEdge(TestDomain.Types.Flow, origin: a.objectID, target: b.objectID)
        
        #expect {
            try checker.validate(edge: frame.edge(e.objectID)!, in: frame)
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
        let frame = design.createVersion()
        let a = frame.createNode(TestDomain.Types.Stock)
        let b = frame.createNode(TestDomain.Types.FlowRate)
        let e1 = frame.createEdge(TestDomain.Types.Flow, origin: a.objectID, target: b.objectID)
        let e2 = frame.createEdge(TestDomain.Types.Flow, origin: a.objectID, target: b.objectID)
        
        #expect {
            try checker.validate(edge: frame.edge(e1.objectID)!, in: frame)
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
            try checker.validate(edge: frame.edge(e2.objectID)!, in: frame)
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
        let frame = design.createVersion()
        let a = frame.createNode(TestDomain.Types.FlowRate)
        let b = frame.createNode(TestDomain.Types.Stock)
        let e1 = frame.createEdge(TestDomain.Types.Flow, origin: a.objectID, target: b.objectID)
        let e2 = frame.createEdge(TestDomain.Types.Flow, origin: a.objectID, target: b.objectID)
        
        #expect {
            try checker.validate(edge: frame.edge(e1.objectID)!, in: frame)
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
            try checker.validate(edge: frame.edge(e2.objectID)!, in: frame)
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
        let frame = design.createVersion()
        let stock = frame.createNode(TestDomain.Types.Stock)
        let rate = frame.createNode(TestDomain.Types.FlowRate)
        let _ = frame.createEdge(TestDomain.Types.Flow, origin: stock.objectID, target: rate.objectID)
        let frozen = try design.accept(frame)
        
        #expect(checker.canConnect(type: TestDomain.Types.Arrow, from: stock.objectID, to: rate.objectID, in: frozen))
        #expect(!checker.canConnect(type: TestDomain.Types.IllegalEdge, from: stock.objectID, to: rate.objectID, in: frozen))
        // Cardinality violation
        #expect(!checker.canConnect(type: TestDomain.Types.Flow, from: stock.objectID, to: rate.objectID, in: frozen))
        #expect(checker.canConnect(type: TestDomain.Types.Flow, from: rate.objectID, to: stock.objectID, in: frozen))
    }
}
