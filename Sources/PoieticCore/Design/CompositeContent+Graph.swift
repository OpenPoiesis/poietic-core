//
//  CompositeContent+Graph.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 20/05/2025.
//

extension CompositeContent {
    public var nodeKeys: [ObjectID] {
        return self.objects.filter { $0.topology.type == .node }.map { $0.objectID }
    }
    
    public var edgeKeys: [ObjectID] {
        return self.objects.filter { $0.topology.type == .edge }.map { $0.objectID }
    }

    public var edges: [DesignObjectEdge] {
        return self.objects.compactMap {
            DesignObjectEdge($0, in: self)
        }
    }
}

