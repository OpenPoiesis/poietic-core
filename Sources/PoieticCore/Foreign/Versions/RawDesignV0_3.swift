//
//  RawDesignV0_3.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 14/12/2026.
//

// NOTE: This would be way much better with full control over parsed JSON - better diagnostics.
// NOTE: We are using Codable structs because Foundation bare JSON parsing is not flexible enough.
//       We also do not want to introduce additional library dependencies (yet).

// QUESTION: should we keep origin/target as edge topology top-level for convenience?

class RawDesignV0_3: Codable, RawDesignConvertible, RawDesignWriteable {
    let metamodelName: String?
    let metamodelVersion: SemanticVersion?
    
    let objects: [RawObjectV0_3]
    let composites: [RawCompositeV0_3]
    // let changesets: [RawChangesetV0_3]

    let history: RawHistoryV0_3?
    let roots: [String:RawEntityID]
    
    enum CodingKeys: String, CodingKey {
        case formatVersion = "format_version"
        case metamodelName = "metamodel"
        case metamodelVersion = "metamodel_version"
        case objects
        case composites
        case roots
        case history
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Self.CodingKeys.self)
        try container.encode(JSONDesignReader.CurrentFormatVersion.description, forKey: .formatVersion)
        try container.encodeIfPresent(metamodelName, forKey: .metamodelName)
        try container.encodeIfPresent(metamodelVersion?.description, forKey: .metamodelVersion)

        if !objects.isEmpty {
            try container.encode(objects, forKey: .objects)
        }
        if !composites.isEmpty {
            try container.encode(composites, forKey: .composites)
        }
        if !roots.isEmpty {
            try container.encode(roots, forKey: .roots)
        }

        // History
        if let history, !history.points.isEmpty {
            try container.encode(history, forKey: .history)
        }
    }
    
    required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Self.CodingKeys.self)
        let versionString = try container.decode(String.self, forKey: .formatVersion)
        
        guard let version = SemanticVersion(versionString),
              version == SemanticVersion(0,3,0)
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
        
        if let objects = try container.decodeIfPresent([RawObjectV0_3].self, forKey: .objects) {
            self.objects = objects
        }
        else {
            self.objects = []
        }
        if let composites = try container.decodeIfPresent([RawCompositeV0_3].self, forKey: .composites) {
            self.composites = composites
        }
        else {
            self.composites = []
        }
        if let roots = try container.decodeIfPresent([String:RawEntityID].self, forKey: .roots) {
            self.roots = roots
        }
        else {
            self.roots = [:]
        }
        self.history = try container.decodeIfPresent(RawHistoryV0_3.self, forKey: .history)
    }
    
    // -- MARK: RawDesignConvertible
    
    required init(rawDesign: RawDesign) {
        self.metamodelName = rawDesign.metamodelName
        self.metamodelVersion = rawDesign.metamodelVersion
        self.objects = rawDesign.objects.map { RawObjectV0_3(fromRaw: $0) }
        self.composites = rawDesign.composites.map { RawCompositeV0_3(fromRaw: $0) }
        self.history = rawDesign.history.map { RawHistoryV0_3(fromRaw: $0) }
        self.roots = rawDesign.roots
    }
    
    func asRawDesign() -> RawDesign {
        let objects: [RawObject] = objects.map { $0.asRaw() }
        let composites: [RawComposite] = self.composites.map { $0.asRaw() }
       
        let result = RawDesign(
            metamodelName: self.metamodelName,
            metamodelVersion: self.metamodelVersion,
            objects: objects,
            composites: composites,
            history: self.history?.asRaw(),
            roots: roots
        )
        return result
    }
}

class RawCompositeV0_3: Codable {
    let compositeID: RawEntityID?
    let versionID: RawEntityID?
    let members: [RawEntityID]

    enum CodingKeys: String, CodingKey {
        case compositeID = "composite_id"
        case versionID = "version_id"
        case members
    }

    init(fromRaw raw: RawComposite) {
        self.compositeID = raw.compositeID
        self.versionID = raw.versionID
        self.members = raw.members
    }
    
    func asRaw() -> RawComposite {
        return RawComposite(versionID: versionID,
                            compositeID: compositeID,
                            members: members)
    }
}

class RawObjectV0_3: Codable, CustomDebugStringConvertible {
    let versionID: RawEntityID?
    let objectID: RawEntityID?
    let typeName: String?
    let topology: RawTopologyV0_3
    let attributes: [String:Variant]
    
    enum CodingKeys: String, CodingKey {
        case versionID = "version_id"
        case objectID = "object_id"
        case typeName = "type"
        case topology
        case references // Topology references
        case attributes
    }

    var debugDescription: String {
        let typeName = self.typeName ?? "(no type)"
        let versionID = self.versionID ?? .string("(no version ID)")
        let objectID = self.objectID ?? .string("(no object ID)")
        return "RawSnapshot(typeName: \(typeName), versionID: \(versionID), objectID: \(objectID), topology: \(topology), attributes: \(attributes)"
    }
    
    init(fromRaw snapshot: RawObject) {
        self.typeName = snapshot.typeName
        self.versionID = snapshot.versionID
        self.objectID = snapshot.objectID
        self.attributes = snapshot.attributes
        self.topology = RawTopologyV0_3(fromRaw: snapshot.topology)
    }

    required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Self.CodingKeys.self)
        
        self.typeName = try container.decodeIfPresent(String.self, forKey: .typeName)
        self.objectID = try container.decodeIfPresent(RawEntityID.self, forKey: .objectID)
        self.versionID = try container.decodeIfPresent(RawEntityID.self, forKey: .versionID)
        let topologyType = try container.decodeIfPresent(String.self, forKey: .topology)
        let topologyRefs = try container.decodeIfPresent([RawEntityID].self, forKey: .references)
        self.topology = RawTopologyV0_3(topologyType, references: topologyRefs ?? [])

        let attributes = try container.decodeIfPresent([String:Variant].self, forKey: .attributes)
        self.attributes = attributes ?? [:]
    }
    
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Self.CodingKeys.self)
        try container.encodeIfPresent(typeName, forKey: .typeName)
        try container.encodeIfPresent(objectID, forKey: .objectID)
        try container.encodeIfPresent(versionID, forKey: .versionID)
        try container.encodeIfPresent(attributes, forKey: .attributes)
        try container.encodeIfPresent(topology.type, forKey: .topology)
        if !topology.references.isEmpty {
            try container.encode(topology.references, forKey: .references)
        }
    }

    func asRaw() -> RawObject {
        return RawObject(
            typeName: typeName,
            versionID: versionID,
            objectID: objectID,
            topology: topology.asRaw(),
            attributes: attributes
        )
    }
}

struct RawTopologyV0_3: Equatable {
    let type: String?
    let references: [RawEntityID]
    
    init(_ type: String? = nil, references: [RawEntityID] = []) {
        self.type = type
        self.references = references
    }
    
    init(fromRaw raw: RawTopology) {
        self.type = raw.type
        self.references = raw.references
    }
    
    func asRaw() -> RawTopology {
        return RawTopology(self.type, references: references)
    }
}

class RawHistoryV0_3: Codable {
    let head: RawEntityID?
    let points: [RawHistoryPointV0_3]
    let redoList: [RawEntityID]

    enum CodingKeys: String, CodingKey {
        case head
        case points
        case redoList = "redo"
    }
    
    init(fromRaw raw: RawHistory) {
        self.head = raw.head
        self.points = raw.points.map { RawHistoryPointV0_3(fromRaw: $0) }
        self.redoList = raw.redo
    }

    init(head: RawEntityID, points: [RawHistoryPointV0_3], redoList: [RawEntityID]) {
        self.head = head
        self.points = points
        self.redoList = redoList
    }
    
    func asRaw() -> RawHistory {
        return RawHistory(
            points: self.points.map { $0.asRaw() },
            head: head,
            redo: redoList
        )
    }
}

struct RawHistoryPointV0_3: Codable {
    let id: RawEntityID?
    let sequence: Int?
    let base: RawEntityID?
    let state: [RawEntityID:RawEntityID]

    init(fromRaw raw: RawHistoryPoint) {
        self.id = raw.id
        self.sequence = raw.sequence
        self.base = raw.base
        self.state = raw.state
    }
    init(id: RawEntityID? = nil,
         sequence: Int? = nil,
         base: RawEntityID? = nil,
         state: [RawEntityID : RawEntityID] = [:])
    {
        self.id = id
        self.sequence = sequence
        self.base = base
        self.state = state
    }
    
    func asRaw() -> RawHistoryPoint {
        return RawHistoryPoint(
            id: id, sequence: sequence, base: base, state: state
        )
    }
}
