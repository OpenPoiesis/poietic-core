//
//  DesignExtractor.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 09/05/2025.
//


/// Object that exports a design into a raw design representation for foreign interfaces or for
/// unsafe structural surgeries.
public class DesignExtractor {
    public init() {
        // Nothing for now
    }

    /// Create a raw design from a design.
    ///
    /// - SeeAlso: ``extract(_:)``, ``RawDesign``, ``RawObject``
    ///
    public func extract(_ design: Design) -> RawDesign {
        var objects: [RawObject] = []
        var composites: [RawComposite] = []
        var roots: [String:RawEntityID] = [:]

        for object in design.objectVersions {
            let raw = extract(object)
            objects.append(raw)
        }
        for composite in design.compositeVersions {
            let raw = extract(composite)
            composites.append(raw)
        }
        
        for (name, composite) in design.roots {
            roots[name] = .id(composite.compositeID)
        }
        
        let rawDesign = RawDesign(
            metamodelName: design.metamodel.name,
            metamodelVersion: design.metamodel.version,
            objects: objects,
            composites: composites,
            history: RawHistory(design._history),
            roots: roots
        )
        
        return rawDesign
    }
    
    /// Extract basic raw design attributes without any actual content.
    ///
    /// Use this method to manually populate the raw design.
    ///
    public func extractStub(_ design: Design) -> RawDesign {
        let rawDesign = RawDesign(
            metamodelName: design.metamodel.name,
            metamodelVersion: design.metamodel.version,
        )
        
        return rawDesign
    }

    
    /// Create a raw object from a design object version.
    ///
    /// - SeeAlso: ``extract(_:)``
    ///
    public func extract(_ object: ObjectVersion) -> RawObject {
        let raw = RawObject(
            typeName: object.type.name,
            versionID: .id(object.versionID),
            objectID: .id(object.objectID),
            topology: RawTopology(object.topology),
            attributes: object.attributes
        )
        return raw
    }
    
    /// Create a raw composite from a design composite version.
    ///
    public func extract(_ composite: CompositeVersion) -> RawComposite {
        return RawComposite(
            versionID: .id(composite.id),
            compositeID: .id(composite.compositeID),
            members: composite.objects.map { .id($0.versionID) }
        )
    }
    
    /// Extract objects from a composite while maintaining referential integrity.
    ///
    /// This method is intended primarily for the "copy" part of the Copy&Paste functionality. It
    /// can be used for safely exporting portions of designs.
    ///
    /// The pruning rules:
    ///
    /// - All nodes and unstructured objects are kept.
    /// - Only edges with endpoints within the provided set of objects are kept; others
    ///   are not included in the result.
    /// - Only ordered set (topology type) with the owner in the provided set of objects are kept.
    /// - Invalid references in the ordered set topology type are removed, but the ordered set is kept.
    /// - Objects not present in the composite are ignored.
    ///
    public func extractPruning(objects objectIDs: [ObjectID], composite: some CompositeContent) -> [RawObject] {
        let knownIDs: Set<ObjectID> = Set(objectIDs)
        var result: [RawObject] = []
        
        for id in objectIDs {
            guard let object = composite[id] else { continue }
            let raw: RawObject
            
            switch object.topology {
            case .unstructured, .node:
                raw = extract(object)
            case let .edge(origin, target):
                guard knownIDs.contains(origin) && knownIDs.contains(target) else {
                    continue
                }
                raw = extract(object)
            }
            
            result.append(raw)
        }

        return result
    }
}
