//
//  Topology.swift
//
//
//  Created by Stefan Urbanek on 04/09/2023.
//

/// Topology type of an object.
///
/// Topology type denotes how the object can relate to other objects in
/// the design.
///
public enum TopologyType: String, Equatable, Codable, Sendable {
    /// Plain object without any relationships with other objects,
    /// has no dependencies and no objects depend on it.
    case unstructured
    
    /// Graph component representing a node. Can be connected to other nodes
    /// through an edge.
    case node
    
    /// Graph component representing a connection between two nodes.
    case edge
}

/// Topology defines relationship of an object with other objects.
///
/// - Note: There are other topology types considered that have not been
///   implemented but might be in the future, such as _proxy_ or a _port_.
///
public enum Topology: Equatable, CustomStringConvertible {
    /// The object has no relationships with other objects,
    /// has no structural dependencies and no objects depend on it.
    ///
    /// Unstructured objects can not be part of a graph, they can not
    /// be referenced by edges.
    ///
    case unstructured
    
    /// The object with this component is part of a graph and represents a node.
    ///
    /// Node objects can be referenced by objects of type edge.
    ///
    /// When a node is removed from a composite, all objects of topology type
    /// ``edge(_:_:)`` that refer to the removed node are removed
    /// as well. See ``CompositeDraft/removeCascading(_:)`` for more information.
    ///
    /// - SeeAlso: ``edge(_:_:)``
    ///
    case node

    /// The object with this component is part of a graph and represents an
    /// edge - a link between two nodes.
    ///
    /// When one of the objects referenced by the edge component is removed
    /// from a composite, then the object with the edge component is removed
    /// as well. See ``CompositeDraft/removeCascading(_:)`` for more information.
    ///
    /// - SeeAlso: ``node``
    ///
    case edge(ObjectID, ObjectID)
    
    // Should be interpreted as another object.
    // case proxy(ObjectID)
    
    /// A topology type.
    ///
    public var type: TopologyType {
        switch self {
        case .unstructured: .unstructured
        case .node: .node
        case .edge: .edge
        }
    }
    
    public var description: String {
        switch self {
        case .unstructured: "unstructured"
        case .node: "node"
        case .edge(let origin, let target): "edge(\(origin),\(target))"
        }
    }
}
