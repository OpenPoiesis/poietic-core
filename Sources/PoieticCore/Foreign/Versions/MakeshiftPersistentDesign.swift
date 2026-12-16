//
//  MakeshiftPersistentDesign.swift
//
//
//  Created by Stefan Urbanek on 21/10/2023.
//

// TODO: [IMPORTANT] Remove this legacy code once everything is converted as needed.

import Foundation

/// Structure for makeshift persistent store.
///
struct _MakeshiftPersistentSnapshot: Codable {
    let id: ObjectID
    let snapshotID: ObjectVersionID
    let type: String
    let structuralType: String
    let origin: ObjectID?
    let target: ObjectID?
    let attributes: [String:Variant]

    enum CodingKeys: String, CodingKey {
        case id
        case snapshotID = "snapshot_id"
        case type
        case structuralType = "structural_type"
        case origin
        case target
        case attributes
    }
    
    func asRawSnapshot() -> RawObject {
        var structure: RawTopology
        switch structuralType {
        case "unstructured": structure = RawTopology("unstructured")
        case "node": structure = RawTopology("node")
        case "edge":
            guard let origin = self.origin else {
                structure = RawTopology("edge-missing-origin")
                break
            }
            guard let target = self.target else {
                structure = RawTopology("edge-missing-target")
                break
            }
            structure = RawTopology("edge", references: [.id(origin), .id(target)])
        default: structure = RawTopology(structuralType)
        }
        let snapshot = RawObject(
            typeName: type,
            versionID: .id(snapshotID),
            objectID: .id(id),
            topology: structure,
            attributes: attributes
        )
        return snapshot
    }
}

/// Structure for makeshift persistent store.
///
struct _MakeshiftPersistentFrame: Codable {
    let id: ObjectID
    let snapshots: [ObjectID]
    
    func asRawFrame() -> RawComposite {
        return RawComposite(
            versionID: .id(id),
            members: snapshots.map { .id($0) }
        )
    }
}

/// Structure for makeshift persistent store.
///
struct _MakeshiftPersistentDesignState: Codable {
    let currentFrame: ObjectID?
    let undoableFrames: [ObjectID]
    let redoableFrames: [ObjectID]
    enum CodingKeys: String, CodingKey {
        case currentFrame = "current_frame"
        case undoableFrames = "undoable_frames"
        case redoableFrames = "redoable_frames"
    }
}

/// Root structure for makeshift persistent store.
///
struct _MakeshiftPersistentDesign: Codable, RawDesignConvertible {
    static let MainCompositeID = RawEntityID.string("%main")

    let storeFormatVersion: String?
    let metamodel: String
    let snapshots: [_MakeshiftPersistentSnapshot]
    let frames: [_MakeshiftPersistentFrame]
    let state: _MakeshiftPersistentDesignState
    let namedFrames: [String:ObjectID]?
    enum CodingKeys: String, CodingKey {
        case storeFormatVersion = "store_format_version"
        case metamodel
        case snapshots
        case frames
        case state
        case namedFrames = "named_frames"
    }

    init(rawDesign: RawDesign) {
        fatalError("Trying to create makeshift (legacy) design structure from RawDesign")
    }
    
    func asRawDesign() -> RawDesign {
        let snapshots = self.snapshots.map { $0.asRawSnapshot() }
        let planes = self.frames.map { $0.asRawFrame() }

        var roots: [String:RawEntityID] = [:]
        if !planes.isEmpty {
            roots["main"] = Self.MainCompositeID
        }

        let result = RawDesign(
            metamodelName: self.metamodel,
            metamodelVersion: nil,
            objects: snapshots,
            composites: planes,
            history: rawHistory(),
            roots: roots
        )

        return result
    }

    func rawHistory() -> RawHistory? {
        let ref = self.state.currentFrame
        // History can not exist without current composite (ex-plane)
        guard let ref else { return nil }
        
        let currentID = RawEntityID.id(ref)

        let undoList = self.state.undoableFrames.map { RawEntityID.id($0) }
        let redoList = self.state.redoableFrames.map { RawEntityID.id($0) }

        let history = RawHistory(legacyComposite: Self.MainCompositeID,
                                 current: currentID,
                                 undo: undoList,
                                 redo: redoList)
        return history
    }
}
