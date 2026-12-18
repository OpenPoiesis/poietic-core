# Metamodel and Types

Metamodel defines types of the design objects and constraints that the design
must satisfy to be considered valid within a modelled problem domain.

## Overview

Metamodel represents a problem domain, methodology or a combination of both.
The metamodel defines which types of objects the domain considers and
what are the constraints or structural rules. The design objects must conform
to the defined types and satisfy the constraints for the design to be valid
within the problem domain.

Example: A domain for modelling systems dynamics using stock and flows might
consider node types _Stock_, _Flow_ and and _Drains_, _Fills_ edge types.

First we define traits – groups of attributes:

```swift
extension Trait {
    static let Stock = Trait(
        name: "Stock",
        attributes: [
            Attribute("allows_negative", type: .bool),
            Attribute("delayed_inflow", type: .bool),
        ]
    )
    static let FlowRate = Trait(
        name: "FlowRate",
        attributes: [
            Attribute("priority", type: .int)
        ]
    )
}
```

Secondly we define object types which also specify topology type – whether
it is an edge or a node type. Some common traits are provided, such as
``BasicDomain/Traits/Name`` for objects that are named or ``DiagramDomain/Traits/DiagramBlock`` for objects
that can be represented diagrammatically.

```swift
extension ObjectType {
    // Node types
    static let Stock = ObjectType(
        name: "Stock",
        topologyType: .node,
        traits: [.Name, .Formula, .Stock, .DiagramNode],
    )
    static let FlowRate = ObjectType(
        name: "FlowRate",
        topologyType: .node,
        traits: [.Name, .Formula, .FlowRate, .DiagramNode]
    )
    // Edge types
    static let Flow = ObjectType(
        name: "Flow",
        topologyType: .edge
    )
    static let Parameter = ObjectType(
        name: "Parameter",
        topologyType: .edge,
    )
}
```

Once we have object types defined, we can assemble the metamodel:


```swift
public static let StockFlow = Metamodel(
    name: "StockFlow",
    traits: [ .Stock, .FlowRate ],
    types: [
        .Stock, .FlowRate,  // Nodes
        .Flow, .Parameter   // Edges
    ]
)
```

Metamodels typically contain constraints. For more information and some
examples see ``Constraint``.


## Topics

### Metamodel and Object Types

- ``Metamodel``
- ``ObjectType``
- ``Trait``
- ``Attribute``

### Edge Rules

- ``EdgeRule``
- ``EdgeCardinality``
- ``EdgeRuleViolation``

### Constraints

- ``ConstraintChecker``
- ``Constraint``
- ``Issue``
- ``IssueConvertible``
- ``ObjectTypeError``
- ``RejectAll``
- ``AcceptAll``
- ``ConstraintViolation``
- ``UniqueProperty``
- ``ConstraintRequirement``
- ``AllSatisfy``

### Common Components and Types

- ``BasicDomain/Traits/Name``
- ``BasicDomain/Traits/Documentation``
- ``BasicDomain/Traits/Keywords``
- ``BasicDomain/Traits/Note``
- ``BasicDomain/Traits/DesignInfo``
- ``BasicDomain/Types/DesignInfo``
- ``BasicDomain/Traits/AudienceLevel``

### Other

- ``Variable``

