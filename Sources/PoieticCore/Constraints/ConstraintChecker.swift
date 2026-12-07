//
//  ConstraintChecker.swift
//  PoieticCore
//
//  Created by Stefan Urbanek on 18/09/2024.
//

/// An object that validates composite against a metamodel and checks constraints, object types and
/// edge rules.
///
/// There are two primary functions:
///
/// - ``validate(_:)``: Validates the composite and throws ``CompositeValidationError`` on first validation
///   issue detected.
/// - ``diagnose(_:)``: Collects all the validation issues and returns them in
///   ``CompositeValidationResult``.
///
/// The primary information used for validation is the ``Metamodel``:
///
/// - ``ObjectType`` from ``Metamodel/types``
/// - ``Constraint`` from ``Metamodel/constraints``
/// - ``EdgeRule`` from ``Metamodel/edgeRules``
///
/// - SeeAlso: ``Design/accept(_:appendHistory:)``, ``StructuralValidator``.
///
/// - Important: There must be at least one edge rule per edge type in the metamodel. To allow any edge
///   connections, add a rule similar to this example for each edge type:
///   ```swift
///   EdgeRule(type: MyEdgeType, incoming: .many, outgoing: .many),
///   ```
///
public struct ConstraintChecker {
    // IMPORTANT: Maintain validate(...) and diagnose(...) function pairs in sync.
    
    /// Metamodel associated with the constraint checker. Composites and objects
    /// will be validated using the constraints and object types defined
    /// in the metamodel.
    ///
    public let metamodel: Metamodel
    
    /// Create a new constraint checker and associate it with a metamodel.
    ///
    /// The objects and composites will be validated against constraints and
    /// object types in the metamodel.
    ///
    public init(_ metamodel: Metamodel) {
        self.metamodel = metamodel
    }
    
    public func validate(_ object: some ObjectProtocol, conformsTo type: ObjectType) throws (ObjectTypeError) {
        if object.topology.type != type.topologyType  {
            throw .topologyMismatch(object.type.topologyType)
        }
        
        for trait in type.traits {
            try validate(object, conformsTo: trait)
        }

    }
    public func diagnose(_ object: some ObjectProtocol, conformsTo type: ObjectType) -> [ObjectTypeError] {
        var errors:[ObjectTypeError] = []
        if object.topology.type != type.topologyType  {
            errors.append(.topologyMismatch(object.type.topologyType))
        }
        
        for trait in type.traits {
            errors += diagnose(object, conformsTo: trait)
        }
        return errors
    }
    /// Validate object's conformance to a trait.
    ///
    /// The object conforms to a trait if the following is true:
    ///
    /// - Object has values for all traits required attributes
    /// - All attributes from the trait that are present in the object
    ///   must be convertible to the type of the corresponding trait attribute.
    ///
    /// - Parameters:
    ///     - `trait`: Trait to be used for checking
    ///
    /// - Throws: ``ObjectTypeError`` for first violation detected.
    /// - SeeAlso: ``diagnose(_:conformsTo:)-(_,Trait)`` for collecting all issues with an object.
    ///
    public func validate(_ object: some ObjectProtocol, conformsTo trait: Trait) throws (ObjectTypeError) {
        for attr in trait.attributes {
            if let value = object[attr.name] {
                // For type validation to work correctly we must make sure that
                // the types are persisted and restored.
                //
                guard value.isRepresentable(as: attr.type) else {
                    throw .typeMismatch(attr, value.valueType)
                }
            }
            else if attr.optional {
                continue
            }
            else {
                throw .missingTraitAttribute(attr, trait.name)
            }
        }
    }

    /// Validate object's conformance to a trait and collect all issues.
    ///
    /// The object conforms to a trait if the following is true:
    ///
    /// - Object has values for all traits required attributes
    /// - All attributes from the trait that are present in the object
    ///   must be convertible to the type of the corresponding trait attribute.
    ///
    /// - Parameters:
    ///     - `trait`: Trait to be used for checking
    ///
    /// - Returns: A collection of detected issues.
    /// - SeeAlso: ``validate(_:conformsTo:)-(_,Trait)`` for failing fast on first error.
    ///
    public func diagnose(_ object: some ObjectProtocol, conformsTo trait: Trait) -> [ObjectTypeError] {
        var errors:[ObjectTypeError] = []
        
        for attr in trait.attributes {
            if let value = object[attr.name] {
                if !value.isRepresentable(as: attr.type) {
                    errors.append(.typeMismatch(attr, value.valueType))
                }
            }
            else if attr.optional {
                continue
            }
            else {
                errors.append(.missingTraitAttribute(attr, trait.name))
            }
        }
        return errors
    }

    /// Check a composite for constraints violations and object type conformance.
    ///
    /// The function first checks that:
    ///
    /// - All objects have a type from the metamodel.
    /// - Object conforms to traits of the object's type.
    /// - Objects must conform to all the constraints specified in the
    ///   metamodel.
    ///
    /// The method collects all the errors. To only make sure that the composite is valid, see
    /// ``validate(_:)``, which throws on first error validation detected.
    ///
    /// - Returns: ``CompositeValidationResult`` with collected validation diagnostic information.
    ///   Whether the composite is valid is indicated in the ``CompositeValidationResult/isValid`` flag.
    ///
    /// - SeeAlso: ``Design/accept(_:appendHistory:)``, ``validate(_:conformsTo:)-(_,ObjectType)``,
    ///   ``validate(edge:in:)``
    ///
    public func diagnose(_ composite: some CompositeContent) -> CompositeValidationResult {
        // IMPORTANT: Keep in sync with validate(...) version of this method
        var objectErrors: [ObjectID: [ObjectTypeError]] = [:]
        var edgeViolations: [ObjectID: [EdgeRuleViolation]] = [:]

        // 1. Check types
        for object in composite.objects {
            guard metamodel.hasType(object.type) else {
                objectErrors[object.objectID, default: []].append(.unknownType(object.type.name))
                continue // Nothing to validate, the object is not known to metamodel
            }
            let errors = diagnose(object, conformsTo: object.type)
            if !errors.isEmpty {
                objectErrors[object.objectID, default: []] += errors
            }
            
            if let edge = DesignObjectEdge(object, in: composite) {
                do {
                    try validate(edge: edge, in: composite)
                }
                catch {
                    edgeViolations[object.objectID, default: []].append(error)
                }
            }
        }

        // 2. Check constraints
        var violations: [ConstraintViolation] = []
        for constraint in metamodel.constraints {
            let violators = constraint.check(composite)
            if !violators.isEmpty {
                violations.append(ConstraintViolation(constraint: constraint,
                                                      objects: violators))
            }
        }

        return CompositeValidationResult(
            violations: violations,
            objectErrors: objectErrors,
            edgeRuleViolations: edgeViolations
        )
    }
    
    /// Check a composite for constraints violations and object type conformance.
    ///
    /// The function first checks that:
    ///
    /// - All objects have a type from the metamodel.
    /// - Object conforms to traits of the object's type.
    /// - Objects must conform to all the constraints specified in the
    ///   metamodel.
    ///
    /// The method throws at first error detected. To collect all the errors, see ``diagnose(_:)``.
    ///
    /// - Throws: ``CompositeValidationError`` if the composite violates constraints or does not satisfy
    ///   type requirements.
    ///
    /// - SeeAlso: ``Design/accept(_:appendHistory:)``, ``validate(_:conformsTo:)-(_,ObjectType)``,
    ///   ``validate(edge:in:)``
    ///
    public func validate(_ composite: some CompositeContent) throws (CompositeValidationError) {
        // IMPORTANT: Keep in sync with diagnose(...) version of this method

        for object in composite.objects {
            guard metamodel.hasType(object.type) else {
                throw .objectTypeError(object.objectID, .unknownType(object.type.name))
            }
            do {
                try validate(object, conformsTo: object.type)
            }
            catch {
                throw .objectTypeError(object.objectID, error)
            }
            
            if let edge = DesignObjectEdge(object, in: composite) {
                do {
                    try validate(edge: edge, in: composite)
                }
                catch {
                    throw .edgeRuleViolation(edge.id, error)
                }
            }
        }

        for constraint in metamodel.constraints {
            let violators = constraint.check(composite)
            guard violators.isEmpty else {
                throw .constraintViolation(ConstraintViolation(constraint: constraint,
                                                               objects: violators))
            }
        }
    }

    /// Validates the edge whether it matches the metamodel's edge rules.
    ///
    /// The validation process is as follows:
    ///
    /// 1. Find all rules for given edge type. There must be at least one for the edge to be valid.
    ///    If no rules are found, then throws ``EdgeRuleViolation/edgeNotAllowed``.
    /// 2. Find first rule that matches the edge with ``ConstraintChecker/validate(edge:in:)``.
    ///    If no rule matches, then throws ``EdgeRuleViolation/noRuleSatisfied``.
    /// 3. Validates cardinality of the object type.
    ///
    /// To check whether an edge can be created, for example, when user tries to drag a new
    /// connection in a graphical application, see ``canConnect(type:from:to:in:)``.
    ///
    /// - SeeAlso: ``Metamodel/edgeRules``, ``EdgeRule``
    /// - Throws: ``EdgeRuleViolation``
    
    public func validate(edgeType: ObjectType, origin: ObjectID, target: ObjectID, in composite: some CompositeContent) throws (EdgeRuleViolation) {
        // NOTE: Changes in this function should be synced with func canConnect(...)
        let originObject = composite[origin]!
        let targetObject = composite[target]!
        
        let typeRules = metamodel.edgeRules.filter { edgeType.matches($0.type) }
        if typeRules.count == 0 {
            throw .edgeNotAllowed
        }
        guard let matchingRule = typeRules.first(where: { rule in
            rule.match(edgeType, origin: originObject, target: targetObject, in: composite)
        })
        else {
            throw .noRuleSatisfied
        }

        let outgoingCount = composite.outgoing(origin).count { $0.object.type.matches(matchingRule.type) }
        switch matchingRule.outgoing {
        case .many: break
        case .one:
            if outgoingCount != 1 {
                throw .cardinalityViolation(matchingRule, .outgoing)
            }
        }
        
        let incomingCount = composite.incoming(target).count { $0.object.type.matches(matchingRule.type) }
        switch matchingRule.incoming {
        case .many: break
        case .one:
            if incomingCount != 1 {
                throw .cardinalityViolation(matchingRule, .incoming)
            }
        }
    }
    public func validate(edge: DesignObjectEdge, in composite: some CompositeContent) throws (EdgeRuleViolation) {
        // NOTE: Changes in this function should be synced with func canConnect(...)

        let typeRules = metamodel.edgeRules.filter { edge.object.type.matches($0.type) }
        if typeRules.count == 0 {
            throw .edgeNotAllowed
        }
        guard let matchingRule = typeRules.first(where: { rule in
            rule.match(edge.object.type, origin: edge.originObject, target: edge.targetObject, in: composite)
        }) else {
            throw .noRuleSatisfied
        }

        let outgoingCount = composite.outgoing(edge.origin).count { $0.object.type.matches(matchingRule.type) }
        switch matchingRule.outgoing {
        case .many: break
        case .one:
            if outgoingCount != 1 {
                throw .cardinalityViolation(matchingRule, .outgoing)
            }
        }
        
        let incomingCount = composite.incoming(edge.target).count { $0.object.type.matches(matchingRule.type) }
        switch matchingRule.incoming {
        case .many: break
        case .one:
            if incomingCount != 1 {
                throw .cardinalityViolation(matchingRule, .incoming)
            }
        }
    }
    
    /// Test whether a new edge of given type can be created.
    ///
    /// The function tries to find a first rule for given edge type. If the edge endpoints match
    /// the rule and when the cardinality including with the new edge is satisfied, then
    /// the function returns `true`. Otherwise it returns `false`.
    ///
    /// Typical use of this function is in a graphical application to test whether a new connection
    /// can be mate. It can be done during a connection-dragging session where the possibility
    /// is indicated by a change of the mouse cursor or by other means.
    ///
    /// - SeeAlso: ``EdgeRule/match(_:origin:target:in:)``, ``validate(edge:in:)``
    ///
    public func canConnect(type: ObjectType, from originID: ObjectID, to targetID: ObjectID, in composite: some CompositeContent) -> Bool {
        // NOTE: Changes in this function should be synced with func validate(...)
        
        let typeRules = metamodel.edgeRules.filter { type.matches($0.type) }
        guard typeRules.count > 0 else {
            return false
        }
        guard let origin = composite[originID],
              let target = composite[targetID] else {
            return false
        }
        guard let matchingRule = typeRules.first(where: { rule in
            rule.match(type, origin: origin, target: target, in: composite)
        }) else {
            return false
        }

        let outgoingCount = composite.outgoing(originID).count { $0.object.type.matches(matchingRule.type) }
        switch matchingRule.outgoing {
        case .many: break
        case .one:
            return outgoingCount == 0
        }
        
        let incomingCount = composite.incoming(targetID).count { $0.object.type.matches(matchingRule.type) }
        switch matchingRule.incoming {
        case .many: break
        case .one:
            return incomingCount == 0
        }
        return true
    }

}

// TODO: A sketch, not yet used
public struct MetamodelValidationMode: OptionSet, Sendable {
    public let rawValue: Int8
    public init(rawValue: RawValue) {
        self.rawValue = rawValue
    }
    public static let allowUnknownTypes = MetamodelValidationMode(rawValue: 1 << 0)
    public static let allowUnknownEdges = MetamodelValidationMode(rawValue: 1 << 1)
    public static let ignoreConstraints = MetamodelValidationMode(rawValue: 1 << 2)
                                                                                                                                                    
    public static let strict: MetamodelValidationMode = []
    public static let permissive: MetamodelValidationMode = [.allowUnknownTypes, .allowUnknownEdges, .ignoreConstraints]
}
