//
//  DesignLoaderRootsTests.swift
//  poietic-core
//

import Testing
@testable import PoieticCore

@Suite struct DesignLoaderRootsTests {
    let loader: DesignLoader

    init() {
        self.loader = DesignLoader(metamodel: TestDomain.TestMetamodel)
    }

    @Test func loadsNamedRoots() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(100), compositeID: .id(1)),
                RawComposite(versionID: .id(200), compositeID: .id(2))
            ],
            roots: [
                "main": .id(1),
                "library": .id(2)
            ]
        )
        let design = try loader.load(raw)

        #expect(design.roots.count == 2)
        #expect(design.roots["main"]?.compositeID == 1)
        #expect(design.roots["library"]?.compositeID == 2)
        #expect(design.mainCompositeID == 1)
    }

    @Test func loadsMainRoot() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(100), compositeID: .id(1))
            ],
            roots: [
                "main": .id(1)
            ]
        )
        let design = try loader.load(raw)

        #expect(design.mainCompositeID == 1)
        #expect(design.roots["main"]?.compositeID == 1)
    }

    @Test func allowsNoRoots() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(100), compositeID: .id(1))
            ]
        )
        let design = try loader.load(raw)

        #expect(design.roots.isEmpty)
        #expect(design.mainCompositeID == nil)
    }

    @Test func rejectsUnknownRootComposite() throws {
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(100), compositeID: .id(1))
            ],
            roots: [
                "main": .id(999)
            ]
        )

        #expect(throws: DesignLoaderError.design(.unknownRoot("main", .id(999)))) {
            _ = try loader.load(raw)
        }
    }

    @Test func rejectsRootThatIsNotAComposite() throws {
        // Root values must resolve to composite identities.
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(100), compositeID: .id(1))
            ],
            roots: [
                "main": .id(100)
            ]
        )

        #expect(throws: DesignLoaderError.design(.unknownRoot("main", .id(100)))) {
            _ = try loader.load(raw)
        }
    }

    @Test func allowsRootsWithoutHistory() throws {
        // Roots are document names and do not require history points.
        let raw = RawDesign(
            composites: [
                RawComposite(versionID: .id(100), compositeID: .id(1))
            ],
            roots: [
                "main": .id(1)
            ]
        )
        let design = try loader.load(raw)

        #expect(design.mainCompositeID == 1)
        #expect(design.roots["main"]?.compositeID == 1)
    }
}
