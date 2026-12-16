//
//  RawDesignV0_2.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 12/08/2026.
//

// NOTE: This would be way much better with full control over parsed JSON - better diagnostics.
// NOTE: We are using Codable structs because Foundation bare JSON parsing is not flexible enough.
//       We also do not want to introduce additional library dependencies (yet).

// QUESTION: should we keep origin/target as edge topology top-level for convenience?

class RawDesignV0_2: Decodable, RawDesignConvertible {
    static let MainCompositeID = RawEntityID.string("%main")
    static let HistoryPointIDPrefix = "%history_point_"
    static let HistoryHeadID = RawEntityID.string("%history_head")

    let metamodelName: String?
    let metamodelVersion: SemanticVersion?
    let snapshots: [RawSnapshotV0_2]
    let planes: [RawPlaneV0_2]
    let userReferences: [RawNamedReferenceV0_2]
    let userLists: [RawNamedListV0_2]
    let systemReferences: [RawNamedReferenceV0_2]
    let systemLists: [RawNamedListV0_2]
    
    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case metamodelName = "metamodel"
        case metamodelVersion = "metamodel_version"
        case snapshots
        case planes
        case userReferences = "user_references"
        case systemReferences = "system_references"
        case userLists = "user_lists"
        case systemLists = "system_lists"
    }

    required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Self.CodingKeys.self)
        let versionString = try container.decode(String.self, forKey: .formatVersion)
        
        guard let version = SemanticVersion(versionString),
              version == SemanticVersion(0,2,0)
        else {
            throw RawDesignReaderError.unknownFormatVersion(versionString)
        }
        
        self.metamodelName = try container.decodeIfPresent(String.self, forKey: .metamodelName)
        let metamodelVersionString = try container.decodeIfPresent(String.self, forKey: .metamodelVersion)
        if let metamodelVersionString, let version = SemanticVersion(metamodelVersionString) {
            self.metamodelVersion = version
        }
        else {
            self.metamodelVersion = nil
        }
        
        if let snapshots = try container.decodeIfPresent([RawSnapshotV0_2].self, forKey: .snapshots) {
            self.snapshots = snapshots
        }
        else {
            self.snapshots = []
        }
        if let planes = try container.decodeIfPresent([RawPlaneV0_2].self, forKey: .planes) {
            self.planes = planes
        }
        else {
            self.planes = []
        }
        if let refs = try container.decodeIfPresent([RawNamedReferenceV0_2].self, forKey: .userReferences) {
            self.userReferences = refs
        }
        else {
            self.userReferences = []
        }
        if let refs = try container.decodeIfPresent([RawNamedReferenceV0_2].self, forKey: .systemReferences) {
            self.systemReferences = refs
        }
        else {
            self.systemReferences = []
        }
        if let lists = try container.decodeIfPresent([RawNamedListV0_2].self, forKey: .userLists) {
            self.userLists = lists
        }
        else {
            self.userLists = []
        }
        if let lists = try container.decodeIfPresent([RawNamedListV0_2].self, forKey: .systemLists) {
            self.systemLists = lists
        }
        else {
            self.systemLists = []
        }
    }
    
    // -- MARK: RawDesignConvertible
    
    func asRawDesign() -> RawDesign {
        let snapshots: [RawObject] = snapshots.map { $0.asRaw() }
        let planes: [RawComposite] = self.planes.map { $0.asRaw() }

        var roots: [String:RawEntityID] = [:]
        if !planes.isEmpty {
            roots["main"] = Self.MainCompositeID
        }
        
        let result = RawDesign(
            metamodelName: self.metamodelName,
            metamodelVersion: self.metamodelVersion,
            objects: snapshots,
            composites: planes,
            history: rawHistory(),
            roots: roots
        )
        return result
    }
    
    func rawHistory() -> RawHistory? {
        let ref = self.systemReferences.first {
            $0.name == "current_plane" && $0.type == "plane"
        }
        // History can not exist without current composite (ex-plane)
        guard let ref else { return nil }
        
        let currentID = ref.id

        let undoList = self.systemLists.first {
            $0.name == "undo" && $0.itemType == "plane"
        }?.ids ?? []
        
        let redoList = self.systemLists.first {
            $0.name == "redo" && $0.itemType == "plane"
        }?.ids ?? []

        let history = RawHistory(legacyComposite: Self.MainCompositeID,
                                 current: currentID,
                                 undo: undoList,
                                 redo: redoList)
        return history
    }
}

class RawPlaneV0_2: Codable {
    let id: RawEntityID?
    let snapshots: [RawEntityID]
    
    func asRaw() -> RawComposite {
        return RawComposite(versionID: id,
                            compositeID: RawDesignV0_2.MainCompositeID,
                            members: snapshots)
    }
}

class RawSnapshotV0_2: Decodable, CustomDebugStringConvertible {
    let typeName: String?
    let snapshotID: RawEntityID?
    let objectID: RawEntityID?
    let topology: RawTopologyV0_2
    let attributes: [String:Variant]
    
    enum CodingKeys: String, CodingKey {
        case typeName = "type"
        case topology
        case references // Topology references
        case objectID = "object_id"
        case snapshotID = "snapshot_id"
        case attributes
    }

    var debugDescription: String {
        let typeName = self.typeName ?? "(no type)"
        let snapshotID = self.snapshotID ?? .string("(no snapshot ID)")
        let objectID = self.snapshotID ?? .string("(no object ID)")
        return "RawSnapshot(typeName: \(typeName), snapshotID: \(snapshotID), objectID: \(objectID), topology: \(topology), attributes: \(attributes)"
    }
    
    required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Self.CodingKeys.self)
        
        self.typeName = try container.decodeIfPresent(String.self, forKey: .typeName)
        self.objectID = try container.decodeIfPresent(RawEntityID.self, forKey: .objectID)
        self.snapshotID = try container.decodeIfPresent(RawEntityID.self, forKey: .snapshotID)
        let topologyType = try container.decodeIfPresent(String.self, forKey: .topology)
        let topologyRefs = try container.decodeIfPresent([RawEntityID].self, forKey: .references)
        self.topology = RawTopologyV0_2(topologyType, references: topologyRefs ?? [])

        let attributes = try container.decodeIfPresent([String:Variant].self, forKey: .attributes)
        self.attributes = attributes ?? [:]
    }
    
    func asRaw() -> RawObject {
        return RawObject(
            typeName: typeName,
            versionID: snapshotID,
            objectID: objectID,
            topology: topology.asRaw(),
            attributes: attributes
        )
    }
}

struct RawTopologyV0_2: Equatable {
    let type: String?
    let references: [RawEntityID]
    
    init(_ type: String? = nil, references: [RawEntityID] = []) {
        self.type = type
        self.references = references
    }
    
    func asRaw() -> RawTopology {
        return RawTopology(self.type, references: references)
    }
}


struct RawNamedReferenceV0_2: Equatable, Decodable {
    let name: String
    let type: String
    let id: RawEntityID

    func asRaw() -> RawNamedReference {
        return RawNamedReference(name, type: type, id: id)
    }
}

struct RawNamedListV0_2: Equatable, Decodable {
    let name: String
    let itemType: String
    let ids: [RawEntityID]

    enum CodingKeys: String, CodingKey {
        case name
        case itemType = "item_type"
        case ids
    }

    init(fromRaw list: RawNamedList) {
        self.name = list.name
        self.itemType = list.itemType
        self.ids = list.ids
    }
    func asRaw() -> RawNamedList {
        return RawNamedList(name, itemType: itemType, ids: ids)
    }
}
