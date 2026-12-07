//
//  DiagramDomain.swift
//
//
//  Created by Stefan Urbanek on 06/06/2023.
//

public struct ConnectorGlyphRule: Sendable {
    public let type: ObjectType
    public let originPredicate: Predicate?
    public let targetPredicate: Predicate?
    public let glyphName: String
    
    public init(type: ObjectType, origin: Predicate? = nil, target: Predicate? = nil, glyphName: String) {
        self.type = type
        self.originPredicate = origin
        self.targetPredicate = target
        self.glyphName = glyphName
    }
    
    public func match(_ type: ObjectType, origin: ObjectVersion, target: ObjectVersion, in composite: some CompositeContent) -> Bool {
        guard type.matches(self.type) else {
            return false
        }
        if let predicate = originPredicate {
            if !predicate.match(origin, in: composite) {
                return false
            }
        }
        
        if let predicate = targetPredicate {
            if !predicate.match(target, in: composite) {
                return false
            }
        }

        return true
    }
}

public struct PictogramRule: Sendable {
    public let type: ObjectType
    public let predicate: Predicate?
    public let pictogramName: String
    
    public init(type: ObjectType, predicate: Predicate? = nil, pictogramName: String) {
        self.type = type
        self.predicate = predicate
        self.pictogramName = pictogramName
    }
    
    public func match(_ object: ObjectVersion, in composite: some CompositeContent) -> Bool {
        guard object.type.matches(self.type) else {
            return false
        }
        if let predicate  {
            if !predicate.match(object, in: composite) {
                return false
            }
        }
        
        return true
    }
}

public enum DiagramDomain {
    public enum Traits {
        /// Trait for objects that can be presented diagrammatically:
        ///
        /// Attributes:
        /// - `position` (``Point``): position of the object on a canvas, typically
        ///   a centre of the object's shape. Please refer to the particular
        ///   domain metamodel for more details.
        /// - `z_index` (`Int`): Order of layering of objects on top of each other.
        ///   Higher number means top – might obscure others,
        ///   lower means bottom - might be obscured.
        ///
        public static let DiagramBlock = Trait(
            name: "DiagramBlock",
            attributes: [
                Attribute("position", type: .point, default: Variant(Point(0,0))),
                Attribute("z_index", type: .int, default: Variant(0)),
            ]
        )
        
        /// Trait for edges that have visual representation in a diagram.
        ///
        public static let DiagramConnector = Trait(
            name: "DiagramConnector",
            attributes: [
                // types: default(for type), line, orthogonal, curve
                 Attribute("connection_type", type: .string, optional: true),
                 Attribute("midpoints", type: .points, optional: true),
                 Attribute("z_index", type: .int, default: Variant(0), optional: true),
            ]
        )
        /// Trait with view settings of a diagram.
        ///
        /// The trait can be used for objects as view bookmarks or as application view settings.
        ///
        public static let DiagramView = Trait(
            name: "DiagramView",
            attributes: [
                Attribute("view_position", type: .double, optional: true),
                Attribute("view_zoom", type: .double, optional: true),
            ]
        )
        
        /// Trait for objects that have colour.
        ///
        /// The colour name should be one of the adaptable colour names, unless specified otherwise.
        ///
        /// Adaptable colour names names are:
        /// `purple`, `red`, `pink`, `brown`, `orange`, `yellow`,
        /// `lime`, `green`, `cyan`, `teal`, `blue` and `indigo`.
        ///
        /// User interface should adapt the colour to fit media the object is displayed at.
        ///
        public static let AccentColor = Trait (
            // TODO: Rename to "AccentColor" once we have a clean metamodel change migration path
            name: "Color",
            label: "Accent Colour",
            attributes: [
                Attribute("color",
                          type: .string,
                          optional: true,
                          abstract: "Name of object's accent colour: purple, red, pink, brown, orange, yellow, lime, green, cyan, teal, blue, indigo"),
            ]
        )
    }
    
    public enum Types {
        public static let DiagramSettings = ObjectType(
            name: "DiagramSettings",
            topologyType: .unstructured,
            traits: [
                Traits.DiagramView,
            ]
        )
    }
}

extension ObjectProtocol {
    /// Get position of an object.
    ///
    /// The position is retrieved from the `position` attribute, if it is
    /// present. If the object has no `position` attribute or the attribute
    /// is not convertible to a valid point, then `nil` is returned.
    ///
    public var position: Point? {
        get {
            if let value = self["position"] {
                return try? value.pointValue()
            }
            else {
                return nil
            }
        }
    }
}

extension ObjectDraft {
    /// Get or set position of an object.
    ///
    /// The position is retrieved from the `position` attribute, if it is
    /// present. If the object has no `position` attribute or the attribute
    /// is not convertible to a valid point, then `nil` is returned.
    ///
    public var position: Point? {
        get {
            if let value = self["position"] {
                return try? value.pointValue()
            }
            else {
                return nil
            }
        }
        set(point) {
            if let point {
                self["position"] = .atom(.point(point))
            }
            else {
                self["position"] = nil
            }
        }
    }
}

