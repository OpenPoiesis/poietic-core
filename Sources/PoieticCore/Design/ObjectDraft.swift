//
//  ObjectDraft.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 10/11/2024.
//

@usableFromInline
enum _ObjectDraftBox: RCTableElement {
    case version(ObjectVersion)
    case draft(ObjectDraft)
    
    public var storageKey: ObjectID {
        switch self {
        case .version(let obj): obj.objectID
        case .draft(let obj): obj.objectID
        }
    }

    var isDraft: Bool {
        switch self {
        case .version(_): false
        case .draft(_): true
        }
    }

    var objectID: ObjectID {
        switch self {
        case let .version(object): object.objectID
        case let .draft(object): object.objectID
        }
    }

    var versionID: ObjectVersionID {
        switch self {
        case let .version(object): object.versionID
        case let .draft(object): object.versionID
        }
    }
    
    var topology: Topology {
        switch self {
        case let .version(object): object.topology
        case let .draft(object): object.topology
        }
    }
    // TODO: Verify usage and usefulness of this
    func asVersion() -> ObjectVersion {
        switch self {
        case let .version(object): object
        case let .draft(draft):
            ObjectVersion(versionID: draft.versionID, body: draft._body)
        }
    }
    
    public func isContentEqual(to other: some ObjectProtocol) -> Bool {
        switch self {
        case let .version(object): object.isContentEqual(to: other)
        case let .draft(draft): draft.isContentEqual(to: other)
        }
    }
}

/// An object that can be modified before being inserted into a composite version.
///
/// Drafts have short life time and should exist only for the purpose of constructing
/// a transaction for a change. New objects are created within a ``CompositeDraft`` using
/// ``CompositeDraft/create(_:objectID:versionID:topology:attributes:)``.
/// Drafts of existing object versions are created with ``CompositeDraft/mutate(_:)``.
///
/// Drafts are converted to object versions in ``Design/commit(_:appendHistory:)``.
///
/// - SeeAlso: ``CompositeDraft``, ``Design/commit(_:appendHistory:)``
///
public class ObjectDraft: ObjectProtocol {
    // TODO: Allow object type change. Precondition: same topology
    
    /// Version this object draft was derived from.
    /// `nil` when the object is created in a composite draft.
    let original: ObjectVersion?

    @usableFromInline
    package var versionID: ObjectVersionID
    
    
    @usableFromInline
    package var _body: ObjectBody
    
    /// Set of changed attributes.
    ///
    /// Attribute that is not in the original, removed attribute or attribute with a different
    /// value than in the original is a changed attribute.
    ///
    public var changedAttributes: Set<String> {
        // No need for set operations here, we are usually dealing with small lists of attributes
        guard let original else {
            return Set(self._body.attributes.keys)
        }
        
        var changed = Set(_body.attributes.keys)
        changed.formSymmetricDifference(original.attributes.keys)

        for (key, value) in self._body.attributes {
            guard let other = original.attributes[key] else {
                continue
            }
            if value != other {
                changed.insert(key)
            }
        }
        return changed
    }

    var hasChanges: Bool {
        guard let original else { return true }
        return _body.topology != original.topology
            || _body.attributes != original.attributes
    }

    public init(type: ObjectType,
                versionID: ObjectVersionID,
                objectID: ObjectID,
                topology: Topology = .unstructured,
                attributes: [String:Variant] = [:])
    {
        self.versionID = versionID
        self.original = nil
        self._body = ObjectBody(id: objectID,
                                type: type,
                                topology: topology,
                                attributes: attributes)
    }

    init(original: ObjectVersion, versionID: ObjectVersionID) {
        self.versionID = versionID
        self.original = original
        self._body = original._body
    }
   
    @inlinable public var objectID: ObjectID { _body.id }
    @inlinable public var type: ObjectType { _body.type }
    @inlinable public var topology: Topology {
        get { _body.topology }
        set(topology) { _body.topology = topology }
        
    }
    
    @inlinable public var attributes: [String:Variant] { _body.attributes }

    /// Get a value for an attribute.
    ///
    @inlinable
    public func attribute(forKey key: String) -> Variant? {
        attributes[key]
    }
    
    public var attributeKeys: [AttributeKey] {
        return Array(attributes.keys)
    }

    public func isContentEqual(to other: some ObjectProtocol) -> Bool {
        return self._body.type.matches(other.type)
                && self._body.topology == other.topology
                && self._body.attributes == other.attributes
    }

    public subscript(key: String) -> Variant? {
        get {
            attribute(forKey: key)
        }
        set(value) {
            if let value {
                setAttribute(value: value, forKey: key)
            }
            else {
                removeAttribute(forKey: key)
            }
            
        }
    }
    
    /// Set an attribute value for given key.
    ///
    public func setAttribute(value: Variant, forKey key: String) {
        _body.attributes[key] = value
    }
    
    /// Try to set an attribute that is defined by object's type as numeric (int or float) from
    /// a string value.
    ///
    /// This method is typically used to set numeric attributes in user interface from text fields.
    ///
    /// - Returns: `true` if the attribute was successfully converted to a number and set, otherwise
    ///   false. Also returns `false` when the attribute is not numeric or does not exist.
    ///
    public func setNumericAttribute(_ attribute: String, fromString string: String) -> Bool {
        guard let valueType = type.attribute(attribute)?.type else { return false }
        let variant: Variant
        switch valueType {
        case .int:
            guard let number = Int(string) else { return false }
            variant = PoieticCore.Variant(number)
        case .double:
            guard let number = Double(string) else { return false }
            variant = PoieticCore.Variant(number)
        default:
            return false
        }
        self[attribute] = variant
        return true
    }
    
    public func removeAttribute(forKey key: String) {
        _body.attributes[key] = nil
    }
}
