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
