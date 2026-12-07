//
//  StructuralValidator.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 06/11/2025.
//

/// Namespace for methods validating snapshots and composites.
///
public struct StructuralValidator {
    /// Validates that snapshot's structural references within a context of a composite.
    ///
    /// Intended use is to check whether the snapshot can be added to a composite.
    ///
    /// What is validated:
    ///
    /// - If it is an edge: whether origin and target exist in the composite and are of type
    ///   ``TopologyType/node``.
    /// - If it is an ordered set: whether the owner and all IDs exist in the composite.
    ///
    /// The validator does not check anything related to metamodel. This is a low-level structural
    /// validation, without any model semantic checks.
    ///
    /// - SeeAlso: Use ``ConstraintChecker`` to validate design semantics through ``Metamodel``.
    ///
    public static func validate(_ object: some ObjectProtocol, in composite: some CompositeContent)
    throws (StructuralIntegrityError) {
        switch object.topology {
        case .unstructured: break // Nothing to validate.
        case .node: break // Nothing to validate.
        case let .edge(originID, targetID):
            guard let origin = composite[originID],
                  let target = composite[targetID]
            else {
                throw .brokenStructureReference
            }
            guard origin.topology == .node && target.topology == .node else {
                throw .edgeEndpointNotANode
            }
        }
    }

    /// Return a list of objects that the provided object refers to and
    /// that do not exist within the composite.
    ///
    /// composite with broken references can not be made stable and accepted
    /// by the design.
    ///
    /// The following references from the snapshot are being considered:
    ///
    /// - If the topology type is an edge (``Topology/edge(_:_:)``)
    ///   then the origin and target is considered.
    ///
    public static func brokenReferences(_ object: some ObjectProtocol, in composite: some CompositeContent) -> Set<ObjectID> {
        // NOTE: Sync with brokenReferences() for all snapshots within the composite
        //
        var broken: Set<ObjectID> = []
        
        switch object.topology {
        case .unstructured: break // Nothing broken.
        case .node: break // Nothing broken.
        case let .edge(originID, targetID):
            if !composite.contains(originID) {
                broken.insert(originID)
            }
            if !composite.contains(targetID) {
                broken.insert(targetID)
            }
        }
        
        return broken
    }

    /// Validates complete structural integrity of a collection of snapshots
    ///
    /// The method validates structural integrity of objects:
    ///
    /// - Edge endpoints must exist within the composite and must be nodes.
    ///
    /// If the validation fails, detailed information can be provided by the ``brokenReferences()``
    /// method.
    ///
    /// The validator does not check anything related to metamodel. This is a low-level structural
    /// validation, without any model semantic checks.
    ///
    /// - Precondition: The composite must be in transient state – must not be
    ///   previously accepted or discarded.
    ///
    /// - SeeAlso: ``Design/accept(_:appendHistory:)``, ``Design/validate(_:metamodel:)``
    /// - SeeAlso: Use ``ConstraintChecker`` to validate design semantics through ``Metamodel``.
    static func validate(objects: [ObjectVersion], in composite: some CompositeContent)
    throws (StructuralIntegrityError) {
        for object in objects {
            try validate(object, in: composite)
        }
    }
    
    /// Get a list of object IDs that are referenced within the composite
    /// but do not exist in the composite.
    ///
    /// Composite with broken references can not be made stable and accepted
    /// by the design.
    ///
    /// The following references from the snapshot are being considered:
    ///
    /// - If the topology type is an edge (``Topology/edge(_:_:)``)
    ///   then the origin and target is considered.
    ///
    /// - Note: This is semi-internal function to validate correct workings
    ///   of the system. You should rarely use it. Typical scenario when you
    ///   want to use this function is when you are constructing a composite
    ///   in an unsafe way.
    ///
    /// - SeeAlso: ``StructuralValidator/validate(_:in:)``
    ///
    public func brokenReferences(_ objects: [ObjectVersion], in composite: some CompositeContent) -> Set<ObjectID> {
        // NOTE: Sync with brokenReferences(snapshot:)
        //
        var broken: Set<ObjectID> = []
        
        for snapshot in objects {
            broken.formUnion(Self.brokenReferences(snapshot, in: composite))
        }
        
        return broken
    }

}
