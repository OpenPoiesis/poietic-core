//
//  File.swift
//  
//
//  Created by Stefan Urbanek on 04/09/2023.
//

import Testing
@testable import PoieticCore

struct DraftAsGraphTests {
    let design: Design
    let draft: CompositeDraft
    
    init() {
        design = Design()
        draft = design.beginTransaction().createComposite()
    }
    
    @Test func basic() throws {
        let n1 = draft.create(TestDomain.Types.TestNode, topology: .node)
        let n2 = draft.create(TestDomain.Types.TestNode, topology: .node)
        let _ = draft.create(TestDomain.Types.TestUnstructured, topology: .unstructured)
        let e1 = draft.create(TestDomain.Types.TestEdge, topology: .edge(n1.objectID, n2.objectID))

        #expect(draft.nodeKeys.count == 2)
        #expect(draft.nodeKeys.contains(n1.objectID))
        #expect(draft.nodeKeys.contains(n2.objectID))
        
        #expect(draft.edgeKeys.count == 1)
        #expect(draft.edgeKeys.contains(e1.objectID))

    }
}

private struct GraphOrderTestEdge: EdgeProtocol {
    typealias NodeKey = Int
    typealias EdgeKey = Int

    let id: Int
    let origin: Int
    let target: Int
}

@Suite struct GraphOrderingTests {
    @Test func nodeKeysPreserveInputOrder() {
        let graph = Graph<Int, GraphOrderTestEdge>(nodes: [3, 1, 2, 1], edges: [])
        #expect(graph.nodeKeys == [3, 1, 2])
    }

    @Test func topologicalSortPrefersEarlierNode() {
        let edges = [
            GraphOrderTestEdge(id: 1, origin: 1, target: 3),
            GraphOrderTestEdge(id: 2, origin: 2, target: 4),
        ]
        let graph = Graph<Int, GraphOrderTestEdge>(nodes: [1, 3, 2, 4], edges: edges)
        #expect(graph.topologicalSort() == [1, 3, 2, 4])
    }
}
