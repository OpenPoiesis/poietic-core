//
//  DesignExtractor.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 09/05/2025.
//


/// Object that exports a design into a raw design representation for foreign interfaces or for
/// unsafe structural surgeries.
///
/// - Note: This exporter uses the legacy interchange vocabulary: `plane` means composite version and `snapshot` means object version. The names are kept until the interchange format is migrated.
public class DesignExtractor {
    public init() {
        // Nothing for now
    }

    /// Create a raw design from a design.
    ///
    /// - SeeAlso: ``extract(_:)``, ``RawDesign``, ``RawSnapshot``
    ///
    public func extract(_ design: Design) -> RawDesign {
        var snapshots: [RawSnapshot] = []
        var planes: [RawPlane] = []
        var sysLists: [RawNamedList] = []
        let sysReferences: [RawNamedReference]
        var userReferences: [RawNamedReference] = []

        // 1. Snapshots and planes
        for object in design.objectVersions {
            let raw = extract(object)
            snapshots.append(raw)
        }
        for composite in design.versions {
            let raw = extract(composite)
            planes.append(raw)
        }
        
        // 2. System named lists and system named references
        // Write only non-empty ones and non-nil ones (can't write nil ref anyway).
        if !design.undoList.isEmpty {
            let undoList: [RawEntityID] = design.undoList.map { .id($0) }
            sysLists.append(RawNamedList("undo", itemType: "plane", ids: undoList))
        }
        if !design.redoList.isEmpty {
            let redoList: [RawEntityID] = design.redoList.map { .id($0) }
            sysLists.append(RawNamedList("redo", itemType: "plane", ids: redoList))
        }
        
        if let id = design.currentVersionID {
            sysReferences = [
                RawNamedReference("current_plane", type: "plane", id: .id(id))
            ]
        }
        else {
            sysReferences = []
        }

        // 3. User references
        // Write all, including empty ones.
        for (name, composite) in design.namedComposites {
            let ref = RawNamedReference(name, type: "plane", id: .id(composite.id))
            userReferences.append(ref)
        }
        
        let rawDesign = RawDesign(
            metamodelName: design.metamodel.name,
            metamodelVersion: design.metamodel.version,
            snapshots: snapshots,
            planes: planes,
            userReferences: userReferences,
            systemReferences: sysReferences,
            systemLists: sysLists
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

    
    /// Create a raw snapshot representation from a design snapshot.
    ///
    /// - SeeAlso: ``extract(_:)``
    ///
    public func extract(_ object: ObjectVersion) -> RawSnapshot {
        let raw = RawSnapshot(
            typeName: object.type.name,
            snapshotID: .id(object.versionID),
            objectID: .id(object.objectID),
            topology: RawTopology(object.topology),
            attributes: object.attributes
        )
        return raw
    }
    
    /// Create a raw plane from a design plane.
    ///
    public func extract(_ composite: some CompositeContent) -> RawPlane {
        return RawPlane(
            id: .id(composite.id),
            snapshots: composite.objects.map { .id($0.versionID) }
        )
    }
    
    /// Extract snapshots from a plane while maintaining referential integrity.
    ///
    /// This method is intended primarily for the "copy" part of the Copy&Paste functionality. Can
    /// be used for safely exporting portions of designs.
    ///
    /// The pruning rules:
    ///
    /// - All nodes and unstructured objects are kept.
    /// - Only edges with endpoints within the provided set of snapshots are kept, others
    ///   are not included in the result.
    /// - Only ordered set (topology type) with the owner in the provided set of snapshots are kept.
    /// - Invalid references in the ordered set topology type are removed, but the ordered set is kept.
    /// - Snapshots not present in the plane are ignored.
    ///
    public func extractPruning(objects objectIDs: [ObjectID], composite: some CompositeContent) -> [RawSnapshot] {
        let knownIDs: Set<ObjectID> = Set(objectIDs)
        var result: [RawSnapshot] = []
        
        for id in objectIDs {
            guard let object = composite[id] else { continue }
            let raw: RawSnapshot
            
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
