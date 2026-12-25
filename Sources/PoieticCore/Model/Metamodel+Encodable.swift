//
//  Metamodel+Encodable.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 25/12/2026.
//
//  Interim foreign representation of the metamodel.
//

/// Interim JSON-compatible representation of a metamodel.
///
/// The metamodel is described for foreign consumers. This representation is
/// deliberately explicit instead of relying on Swift's synthesised encoding:
/// it omits internal indexes, uses semantic names for types and traits, and
/// encodes predicates and constraint requirements as tagged records.
///
/// This is expected to be replaced by a dedicated Raw/Foreign metamodel type
/// when the foreign contract is stabilised.
extension Metamodel: Encodable {
    private enum CodingKeys: String, CodingKey {
        case name
        case version
        case traits
        case types
        case constraints
        case edgeRules = "edge_rules"
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encodeIfPresent(name, forKey: .name)
        try container.encodeIfPresent(version?.description, forKey: .version)
        try container.encode(traits, forKey: .traits)
        try container.encode(types, forKey: .types)
        try container.encode(constraints, forKey: .constraints)
        try container.encode(edgeRules, forKey: .edgeRules)
    }
}

extension ObjectType: Encodable {
    private enum CodingKeys: String, CodingKey {
        case name
        case label
        case topology
        case abstract
        case traits
        case attributes
        case labelAttribute = "label_attribute"
        case secondaryLabelAttribute = "secondary_label_attribute"
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(name, forKey: .name)
        try container.encode(label, forKey: .label)
        try container.encode(topologyType.rawValue, forKey: .topology)
        try container.encodeIfPresent(abstract, forKey: .abstract)
        try container.encode(traits.map { $0.name }, forKey: .traits)
        try container.encode(attributes, forKey: .attributes)
        try container.encodeIfPresent(labelAttribute, forKey: .labelAttribute)
        try container.encodeIfPresent(secondaryLabelAttribute, forKey: .secondaryLabelAttribute)
    }
}

extension Trait: Encodable {
    private enum CodingKeys: String, CodingKey {
        case name
        case label
        case abstract
        case attributes
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(name, forKey: .name)
        try container.encode(label, forKey: .label)
        try container.encodeIfPresent(abstract, forKey: .abstract)
        try container.encode(attributes, forKey: .attributes)
    }
}

extension Attribute: Encodable {
    private enum CodingKeys: String, CodingKey {
        case name
        case label
        case type
        case optional
        case defaultValue = "default"
        case abstract
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(name, forKey: .name)
        try container.encode(label, forKey: .label)
        try container.encode(type.description, forKey: .type)
        try container.encode(optional, forKey: .optional)
        try container.encodeIfPresent(defaultValue, forKey: .defaultValue)
        try container.encodeIfPresent(abstract, forKey: .abstract)
    }
}

extension Constraint: Encodable {
    private enum CodingKeys: String, CodingKey {
        case name
        case abstract
        case match
        case requirement
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(abstract, forKey: .abstract)
        try container.encode(match, forKey: .match)
        try container.encode(requirement, forKey: .requirement)
    }
}

extension EdgeRule: Encodable {
    private enum CodingKeys: String, CodingKey {
        case type
        case origin
        case target
        case outgoing
        case incoming
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(type.name, forKey: .type)
        try container.encodeIfPresent(originPredicate, forKey: .origin)
        try container.encodeIfPresent(targetPredicate, forKey: .target)
        try container.encode(outgoing.description, forKey: .outgoing)
        try container.encode(incoming.description, forKey: .incoming)
    }
}

extension Predicate: Encodable {
    private enum CodingKeys: String, CodingKey {
        case kind
        case name
        case predicates
        case predicate
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        switch self {
        case .any:
            try container.encode("any", forKey: .kind)
        case .isType(let name):
            try container.encode("is_type", forKey: .kind)
            try container.encode(name, forKey: .name)
        case .hasTrait(let name):
            try container.encode("has_trait", forKey: .kind)
            try container.encode(name, forKey: .name)
        case .and(let predicates):
            try container.encode("and", forKey: .kind)
            try container.encode(predicates, forKey: .predicates)
        case .or(let predicates):
            try container.encode("or", forKey: .kind)
            try container.encode(predicates, forKey: .predicates)
        case .not(let predicate):
            try container.encode("not", forKey: .kind)
            try container.encode(predicate, forKey: .predicate)
        }
    }
}


extension AllSatisfy {
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.kind, forKey: .kind)
        try container.encode(predicate, forKey: .predicate)
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case predicate
    }
}

extension RejectAll {
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.kind, forKey: .kind)
    }

    private enum CodingKeys: String, CodingKey {
        case kind
    }
}

extension AcceptAll {
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.kind, forKey: .kind)
    }

    private enum CodingKeys: String, CodingKey {
        case kind
    }
}

extension UniqueProperty {
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.kind, forKey: .kind)
        try container.encode(name, forKey: .name)
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case name
    }
}
