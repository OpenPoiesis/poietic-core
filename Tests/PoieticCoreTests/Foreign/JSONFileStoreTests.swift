//
//  File.swift
//  
//
//  Created by Stefan Urbanek on 19/06/2023.
//

import XCTest
@testable import PoieticCore

final class JSONFileStoreTests: XCTestCase {
    /**
    Creates a URL for a temporary file on disk. Registers a teardown block to
    delete a file at that URL (if one exists) during test teardown.
    */
    func temporaryFileURL() -> URL {
        let fm = FileManager()
        // Create a URL for a unique file in the system's temporary directory.
        let directory = fm.temporaryDirectory.path
        let filename = UUID().uuidString
        let fileURL = URL(fileURLWithPath: directory).appendingPathComponent(filename)
        
        // Add a teardown block to delete any file at `fileURL`.
        addTeardownBlock {
            do {
                let fileManager = FileManager.default
                // Check that the file exists before trying to delete it.
                if fileManager.fileExists(atPath: fileURL.path) {
                    // Perform the deletion.
                    try fileManager.removeItem(at: fileURL)
                    // Verify that the file no longer exists after the deletion.
                    XCTAssertFalse(fileManager.fileExists(atPath: fileURL.path))
                }
            } catch {
                // Treat any errors during file deletion as a test failure.
                XCTFail("Error while deleting temporary file: \(error)")
            }
        }
        
        // Return the temporary file URL for use in a test method.
        return fileURL
    }
    var db: Design!
    
    override func setUp() {
        db = Design(metamodel: TestDomain.TestMetamodel)
        let transaction = db.beginTransaction()
        let draft = transaction.createComposite()

        let flow = draft.create(TestDomain.TestMetamodel["FlowRate"]!,
                                topology: .node,
                                attributes: [:])
        let source = draft.create(TestDomain.TestMetamodel["Stock"]!,
                                  topology: .node,
                                  attributes: [:])
        let sink = draft.create(TestDomain.TestMetamodel["Stock"]!,
                                topology: .node,
                                attributes: [:])
        
        draft.createEdge(TestDomain.TestMetamodel["Arrow"]!, origin: source.objectID, target: flow.objectID)
        draft.createEdge(TestDomain.TestMetamodel["Arrow"]!, origin: flow.objectID, target: sink.objectID)
        do {
            try db.commit(transaction)
        }
        catch {
            fatalError("Failed to commit draft: \(error)")
        }
    }
    
    func testEmpty(){
        XCTAssertEqual(1, 1)
    }

    func testRestore() throws {
//        let tmpURL = temporaryFileURL()
       
//        let writer = try JSONFilePackageWriter(url: tmpURL)
//        db.write(writer)

//        let reader = JSONFilePackageReader(tmpURL)
//        let restored = Design(metamodel=Metamodel,
//                                store=load_store)
//        self.assertEqual(len(list(self.db.snapshots)),
//                         len(list(restored.snapshots)))
//
//        other_frame = restored.plane(self.plane.version)
//
//        for snapshot in self.plane.snapshots:
//            other = other_draft.object(snapshot.id)
//            if snapshot != other:
//                # import pdb; pdb.set_trace()
//                pass
//
//            self.assertEqual(snapshot, other)
//
//        tmpdir.cleanup()

    }
    
}
