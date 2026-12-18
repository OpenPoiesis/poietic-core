//
//  JSONDesignWriter.swift
//  PoieticCore
//
//  Created by Stefan Urbanek on 22/10/2024.
//

import Foundation

public enum RawDesignWriterError: Error {
    case unableToWrite(URL)
}

/// Utility class.
///
/// - Note: The writer uses the legacy interchange vocabulary: `plane` means composite version and `snapshot` means object version. The names are kept until the interchange format is migrated.
///
/// - Note: This is just a prototype of a functionality.
///
public class JSONDesignWriter {
    /// Create a frame reader.
    ///
    public init() {
        // Nothing here for now
    }
    
    public func write(_ design: RawDesign, toURL url: URL) throws (RawDesignWriterError) {
        let data: Data = write(design)
        do {
            try data.write(to: url)
        }
        catch {
            throw .unableToWrite(url)
        }
    }

    public func write(_ design: RawDesign) -> Data {
        let currentFormat: RawDesignV0_3 = RawDesignV0_3(rawDesign: design)
        let encoder = JSONEncoder()
        let data: Data

        do {
            data = try encoder.encode(currentFormat)
        }
        catch {
            // Not user's fault, it is ours.
            fatalError("Unable to encode raw design. Underlying error: \(error)")
        }
        return data
    }

    public func write(_ design: RawDesign) -> String? {
        let data: Data = write(design)
        let text = String(data: data, encoding: .utf8)
        return text
    }
}
