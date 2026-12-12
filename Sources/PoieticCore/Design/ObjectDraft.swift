//
//  ObjectDraft.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 10/11/2024.
//

@usableFromInline
class _ObjectDraftBox: RCTableElement {
    var isOriginal: Bool

    enum Content {
        case version(ObjectVersion)
        case draft(ObjectDraft)
    }
    
    var content: Content
    
    public var storageKey: ObjectID {
        switch content {
        case .version(let obj): obj.objectID
        case .draft(let obj): obj.objectID
        }
    }

    init(_ object: ObjectVersion, isOriginal: Bool) {
        self.isOriginal = isOriginal
        self.content = .version(object)
    }
    init(_ draft: ObjectDraft, isOriginal: Bool) {
        self.isOriginal = isOriginal
        self.content = .draft(draft)
    }
    
    var isDraft: Bool {
        switch content {
        case .version(_): false
        case .draft(_): true
        }
    }
    var hasChanges: Bool {
        guard isOriginal else { return true }
        switch content {
        case .draft(let object): return object.hasChanges
        case .version(_): return false
        }
    }
    
    var objectID: ObjectID {
        switch content {
        case let .version(object): object.objectID
        case let .draft(object): object.objectID
        }
    }

    var versionID: ObjectVersionID {
        switch content {
        case let .version(object): object.versionID
        case let .draft(object): object.versionID
        }
    }
    
    var topology: Topology {
        switch content {
        case let .version(object): object.topology
        case let .draft(object): object.topology
        }
    }
    // TODO: Verify usage and usefulness of this
    func asVersion() -> ObjectVersion {
        switch content {
        case let .version(object): object
        case let .draft(draft):
            ObjectVersion(versionID: draft.versionID, body: draft._body)
        }
    }
}

/// An object that can be modified before being inserted into a composite version.
///
/// Drafts have short life time and should exist only for the purpose of constructing
/// a transaction for a change. New objects are created within a ``TransientPlane`` using
/// ``TransientPlane/create(_:objectID:versionID:topology:attributes:)``.
/// Drafts of existing object versions are created with ``TransientPlane/mutate(_:)``.
///
/// Drafts are converted to object versions in ``Design/accept(_:appendHistory:)``.
///
/// - SeeAlso: ``TransientPlane``, ``Design/accept(_:appendHistory:)``
///
public class ObjectDraft: ObjectProtocol {
    // TODO: Allow object type change. Precondition: same topology
    
    @usableFromInline
    package var versionID: ObjectVersionID
    @usableFromInline
    package var _body: ObjectBody
    
    /// Set of changed attributes.
    ///
    /// Any attempt to set an attribute is considered a change, despite the new value might be the
    /// same as the original value.
    ///
    public private(set) var changedAttributes: Set<String>

    var hasChanges: Bool { !changedAttributes.isEmpty }
    
    public init(type: ObjectType,
                versionID: ObjectVersionID,
                objectID: ObjectID,
                topology: Topology = .unstructured,
                attributes: [String:Variant] = [:])
    {
        self.versionID = versionID
        self._body = ObjectBody(id: objectID,
                                type: type,
                                topology: topology,
                                attributes: attributes)
        self.changedAttributes = Set()
    }

    init(original: ObjectVersion, versionID: ObjectVersionID) {
        self.versionID = versionID
        self._body = original._body
        self.changedAttributes = Set()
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
        changedAttributes.insert(key)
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
