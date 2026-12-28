//
//  ObjectVersion.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 11/11/2024.
//

public final class LogicalObject: CustomStringConvertible, RCTableElement {
    // TODO: Consider renaming to Object (clash with Swift, but it is ok)
    public let objectID: ObjectID
    public var storageKey: ObjectID { objectID }

    public init(id: ObjectID) {
        self.objectID = id
    }
    
    public var description: String { "object(\(objectID)" }
}

/// Version snapshot of a design object.
///
/// Immutable, point-in-time capture of an object's state.
///
/// This is the primary design entity. Object versions can be shared between
/// multiple composite versions.
///
/// Once created, an object version's design properties (attributes and topology)
/// can not be changed. Only changes that can be made to an object is to
/// add or remove runtime components.
///
/// ## Creation
///
/// To create an object and to include it in the design, the object's identity
/// needs to be assured. It can be either provided by the design, taken
/// from an external source or created in a custom way.
///
/// To create a new object, use the
/// ``CompositeDraft/create(_:objectID:versionID:topology:attributes:)`` method:
///
/// ```swift
/// let design: Design // Let's assume we have this
/// let transaction = design.beginTransaction()
/// let draft = transaction.createComposite()
/// let object = draft.create(MyObjectType)
/// // ... Modify the object here ...
/// // ... Add more objects...
/// try design.commit(transaction)
/// ```
/// - SeeAlso: ``CompositeVersion``, ``CompositeDraft``, ``Design/commit(_:appendHistory:)``, ``Design/identityManager``
///
public final class ObjectVersion: CustomStringConvertible, ObjectProtocol, RCTableElement {
    /// Unique identifier of the object version within the design.
    ///
    /// The ``versionID`` represents a concrete version of an object. An
    /// object can have multiple versions, which all share the same identity
    /// of object ``objectID``.
    ///
    /// Typically when working with the design and composite versions, one does not
    /// need to use the ``versionID``. It is used only when considering
    /// different versions of objects.
    ///
    /// When an object is mutated with ``CompositeDraft/mutate(_:)``, the object
    /// ``objectID`` is preserved, but a new ``versionID`` is generated.
    ///
    /// - SeeAlso: ``objectID``,
    ///    ``CompositeDraft/mutate(_:)``
    ///
    public let versionID: ObjectVersionID

    public var storageKey: ObjectVersionID { versionID }
    
    @usableFromInline
    let _body: ObjectBody

    @inlinable public var objectID: ObjectID { _body.id }
    @inlinable public var type: ObjectType { _body.type }
    @inlinable public var topology: Topology { _body.topology }
    @inlinable public var attributes: [String:Variant] { _body.attributes }

    /// Create an object version.
    ///
    /// - Parameters:
    ///     - objectID: Object identity - typical object reference, unique in the design
    ///     - versionID: ID of this object version – unique in design
    ///     - type: Type of the object. Will be used to initialise components, see below.
    ///     - topology: Topological property of the object which might refer to other objects.
    ///     - attributes: Initial attributes of the newly created object.
    ///
    /// - SeeAlso: ``ObjectDraft``
    /// - Precondition: Attributes must not contain any reserved attribute
    ///   (_name_, _id_, _type_, _snapshot_id_, _topology_, )
    ///
    public init(type: ObjectType,
                versionID: ObjectVersionID,
                objectID: ObjectID,
                topology: Topology = .unstructured,
                attributes: [String:Variant] = [:]) {

        self.versionID = versionID
        self._body = ObjectBody(id: objectID,
                                type: type,
                                topology: topology,
                                attributes: attributes)
    }
    
    init(versionID: ObjectVersionID, body: ObjectBody) {
        self.versionID = versionID
        self._body = body
    }
    
    /// Textual description of the object.
    ///
    public var description: String {
        let topologyName: String = self.topology.type.rawValue
        let attrs = self.attributes.map { (name, value) in
            "\(name)=\(value)"
        }.joined(separator: ",")
        return "\(topologyName)(oid:\(_body.id), sid:\(self.versionID), type:\(type.name), attrs:\(attrs))"
    }
    
    /// Prettier description of the object.
    ///
    public var prettyDescription: String {
        let name: String = name ?? "(unnamed)"
        return "\(_body.id) {\(type.name), \(topology.description), \(name))}"
    }
    
    @inlinable
    public subscript(attributeName: String) -> (Variant)? {
        _body.attributes[attributeName]
    }
    
    public func isContentEqual(to other: some ObjectProtocol) -> Bool {
        return self.type.matches(other.type)
               && self.topology == other.topology
               && self.attributes == other.attributes
    }
}
