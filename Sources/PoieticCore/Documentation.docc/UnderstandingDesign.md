# Understanding Design Objects and Versions

Containment and management of design objects, changes and their history.

## Overview

Design represents modeller's idea or a model and its historical evolution with multiple versions. Design is a composite – a collection of objects, their attributes and relationships.


### Objects

Every object ``ObjectVersion`` has a single identity – its object ID. The object ID is assigned
during object's creation and stays the same for the object's entire life, until the object is
removed from the design. Each change to the object produces a new version, a frozen state of the
object at that moment,  with its own version ID. The object ID (``ObjectVersion/objectID``)
tells us "which object is this?"; the version ID  (``ObjectVersion/versionID``) tells us
"which version of it is this?".

An object can be a node, an edge or unstructured (stand-alone).
– that is its ``Topology``.

Object is the main component of a model. Simulation is created from objects and their attributes.
Some of the objects might have a visual representation, for example a block with a pictogram for a
node or a connector arrow for an edge in a diagram.

See:

- Object creation: ``CompositeDraft/create(_:objectID:versionID:topology:attributes:)``
- Change object: ``CompositeDraft/mutate(_:)`` then ``ObjectDraft``
- Remove object: ``CompositeDraft/removeCascading(_:)``

### Editing and Transactions

``CompositeVersion`` represents a version of a design – an immutable design state at a point in the
model's history. To make changes, begin a transaction with ``Design/beginTransaction()``, create or
derive a ``CompositeDraft`` with ``Transaction/createComposite(requiredCompositeID:requiredVersionID:)``
or ``Transaction/create(deriving:requiredID:)``, change the draft and its objects, and then commit
the transaction with ``Design/commit(_:appendHistory:)``. When the transaction is committed, the
draft is validated for structural integrity as required by the ``Design/metamodel``.

Users can edit a model which contains errors, and is therefore in a semantically broken state. 
Models with errors can not be simulated, but the user should be aware of the errors.
Just as you can write syntactically invalid code – you can not run it, but you can keep editing.
In your domain model implementation you translate and store user errors with
``RuntimeEntity/appendIssue(_:)`` and retrieve them from ``RuntimeEntity/issues``, so that
they can be shown to the user through the interface.

- Important: User errors should never result in structural integrity errors.

Example (assumes existence of `Stock` and `Flow` object types):

```swift
    let design: Design // Assume this exists
    let transaction = design.beginTransaction()
    let draft = transaction.createComposite()
    
    // Create nodes
    
    let kettle = draft.create(ObjectType.Stock,
                              topology: .node,
                              attributes: ["name": "kettle", "formula": "100"])
    let glass = draft.create(ObjectType.Stock,
                             topology: .node,
                             attributes: ["name": "glass", "formula": "0"])
    let pour = draft.create(ObjectType.FlowRate,
                            topology: .node,
                            attributes: ["name": "pour", "formula": "10"])
    
    // Connect nodes: Stock --(Flow)--> FlowRate --(Flow)--> Stock
    
    draft.create(ObjectType.Flow, topology: .edge(kettle.objectID, pour.objectID))
    draft.create(ObjectType.Flow, topology: .edge(pour.objectID, glass.objectID))
    
    // Commit the transaction and make a composite version
    
    try design.commit(transaction)
    
    // Now the design.currentVersion is the newly created composite version
    
```

To make changes to existing objects:

```swift
    let selectedObject: ObjectID // Assuming this exists, for example object ID of kettle from above
    
    guard let original = design.currentVersion else { /* fail */ }
    let transaction = design.beginTransaction()
    let draft = transaction.create(deriving: original.id)
    let object = draft.mutate(selectedObject)
    object["formula"] = "200"
    try design.commit(transaction)
```

### Experimentation with History and Alternatives

One of the core principles of the library is to allow experimentation without risks. Each change
results in a new ``CompositeVersion``, while keeping previous composite versions to which the user can come
back. A composite version can be derived (branched) from an existing version or a new empty version can
be created. The design stores all the composite versions indefinitely, until requested to be
removed (``Design/prune(_:versions:)``).

There is one out-of-the-box mechanism for chronological ordering of the composite versions:
the undo/redo stack in the design. Composite versions can be appended to the stack using
``Design/commit(_:appendHistory:)`` with `appendHistory` being `true` (default).
Then your application can move through the history with ``Design/undo(to:)``
and ``Design/redo(to:)``. Versions can be added to the design out-of-history, with application
or user specific sequence or a timeline.

![Design-Frame-Object composition](design-frame-object)

Your application does not have to follow the built-in timeline. The application can instantiate any
composite version in the world with ``World/setVersion(_:)``, so the users can experiment with it.
A user (modeller) can compare composite versions either by switching between them or running multiple worlds in
parallel.

- Note: The library does not yet provide provenance of composite versions: which version is derived from
  which.

### Metamodel

Each design follows rules specified by a ``Metamodel``. The metamodel specifies which types of
objects (``ObjectType``) are valid within given problem domain, and how the model is validated.


## Topics

### Design and Composite Versions

- ``Design``
- ``CompositeVersion``
- ``CompositeContent``
- ``CompositeVersionID``
- ``CompositeValidationError``
- ``StructuralIntegrityError``

### Changes and Versions

- ``CompositeDraft``
- ``ObjectDraft``

### Object

- ``ObjectVersion``
- ``ObjectProtocol``
- ``ObjectID``
- ``ObjectVersionID``
- ``Topology``
- ``TopologyType``
- ``Selection``

### Value and Variant

- ``Variant``
- ``VariantAtom``
- ``VariantArray``
- ``ValueType``
- ``ValueError``
- ``AtomType``
- ``Point``

### Internal Representations

- ``IdentityManager``
- ``PersistentID``
- ``IdentityKind``
- ``ObjectBody``
