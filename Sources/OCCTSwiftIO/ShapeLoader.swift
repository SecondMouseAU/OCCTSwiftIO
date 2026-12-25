// ShapeLoader.swift
// OCCTSwiftIO
//
// Headless CAD file loader. Returns shapes + colors + AP242 metadata,
// no `ViewportBody`, no Viewport dep. The bridge layer (OCCTSwiftTools)
// wraps this with `ViewportBody` production for renderable consumers.

import Foundation
import OCCTSwift
import SwiftDXF
import simd

/// Result of loading a CAD file via `ShapeLoader`.
///
/// Pure shape + document data. Renderable bodies live in `OCCTSwiftTools.CADLoadResult`: this
/// type is what headless consumers (CLIs, batch tools, server-side pipelines) use when they don't
/// need a Metal-renderable representation.
public struct ShapeLoadResult: @unchecked Sendable {
    /// Source shapes paired with their per-shape color (nil when the format
    /// carries no color information, e.g. STL / OBJ / BREP / IGES).
    public var shapesWithColors: [(shape: Shape, color: SIMD4<Float>?)]

    /// AP242 GD&T dimensions extracted from the document.
    ///
    /// Empty for non-STEP formats and for STEP files without GD&T annotations.
    public var dimensions: [Document.Dimension]

    /// AP242 geometric tolerances.
    ///
    /// Empty for non-STEP formats.
    public var geomTolerances: [Document.GeomTolerance]

    /// AP242 datum references.
    ///
    /// Empty for non-STEP formats.
    public var datums: [Document.Datum]

    /// The decoded manifest, when this result came from `loadFromManifest`.
    public var manifest: ScriptManifest?

    /// What a drawing read left out or assumed, as ``DrawingLoader`` reports it.
    ///
    /// Filled for DXF, DWG and JWW: entities of a type with no entity form, entities and records a
    /// DWG could not read, block references that name no block or could not all be expanded, paper
    /// space, an undeclared length unit, an empty drawing, and for a JWW its scales and the
    /// dimension values that are not dimensions, and for each type and layer of entity that was
    /// read and has no edge (text, a dimension, a hatch), `.noEdges`, and for geometry that made
    /// none, `.degenerate` or `.notBuilt`, and for an ellipse or spline built as lines and arcs
    /// fitted to it, `.fitted`, and for a spline of fit points built without the end tangents it
    /// stores, `.tangentsNotUsed`. Empty for every other format, which have no such notion.
    public var warnings: [DrawingWarning]

    /// The drawing the edges were made from, with its block references expanded.
    ///
    /// Filled for DXF, DWG and JWW, and by ``DXFLoader/shapes(of:)``; `nil` for every other
    /// format. ``edgeSources`` indexes its `entities`.
    public var drawing: DXF.Drawing?

    /// The entity each edge of a drawing's compound came from, one for each edge, in the order of
    /// `shapes[0].subShapes(ofType: .edge)`.
    ///
    /// Empty where ``drawing`` is `nil` and where the drawing made no edge.
    public var edgeSources: [DrawingEdgeSource]

    public init(
        shapesWithColors: [(shape: Shape, color: SIMD4<Float>?)] = [],
        dimensions: [Document.Dimension] = [],
        geomTolerances: [Document.GeomTolerance] = [],
        datums: [Document.Datum] = [],
        manifest: ScriptManifest? = nil,
        warnings: [DrawingWarning] = [],
        drawing: DXF.Drawing? = nil,
        edgeSources: [DrawingEdgeSource] = []
    ) {
        self.shapesWithColors = shapesWithColors
        self.dimensions = dimensions
        self.geomTolerances = geomTolerances
        self.datums = datums
        self.manifest = manifest
        self.warnings = warnings
        self.drawing = drawing
        self.edgeSources = edgeSources
    }

    /// Convenience: just the shapes, dropping color info.
    public var shapes: [Shape] { shapesWithColors.map(\.shape) }
}

/// Loads CAD files via OCCTSwift, returning shapes + document metadata.
public enum ShapeLoader {

    /// Loads a CAD file.
    ///
    /// STEP and IGES honor the `progress` observer; STL / OBJ / BREP loaders are single-call
    /// upstream and don't surface progress. If `progress.shouldCancel()` returns `true`, throws
    /// `ImportError.cancelled`.
    public static func load(
        from url: URL,
        format: CADFileFormat,
        progress: ImportProgress? = nil
    ) async throws -> ShapeLoadResult {
        try await Task.detached {
            try loadSync(from: url, format: format, progress: progress, robust: false)
        }.value
    }

    /// Robust variant: uses the sewing/healing path for STL and IGES (which commonly ship with
    /// gaps OCCT's basic importer can't close).
    ///
    /// For STEP / OBJ / BREP this is identical to `load(from:format:progress:)`.
    public static func loadRobust(
        from url: URL,
        format: CADFileFormat,
        progress: ImportProgress? = nil
    ) async throws -> ShapeLoadResult {
        try await Task.detached {
            try loadSync(from: url, format: format, progress: progress, robust: true)
        }.value
    }

    /// Loads bodies from a script manifest (manifest.json + sibling BREP files).
    ///
    /// Resolves each `BodyDescriptor.file` relative to the manifest's directory. Skips entries
    /// whose file is missing.
    public static func loadFromManifest(at url: URL) throws -> ShapeLoadResult {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let manifest = try decoder.decode(ScriptManifest.self, from: data)
        let baseDir = url.deletingLastPathComponent()

        var shapesWithColors: [(shape: Shape, color: SIMD4<Float>?)] = []
        for descriptor in manifest.bodies {
            let fileURL = baseDir.appendingPathComponent(descriptor.file)
            guard FileManager.default.fileExists(atPath: fileURL.path) else { continue }
            let shape = try Shape.loadBREP(from: fileURL)
            shapesWithColors.append((shape: shape, color: descriptor.color))
        }
        return ShapeLoadResult(shapesWithColors: shapesWithColors, manifest: manifest)
    }

    // MARK: - Sync per-format dispatch

    private static func loadSync(
        from url: URL,
        format: CADFileFormat,
        progress: ImportProgress?,
        robust: Bool
    ) throws -> ShapeLoadResult {
        switch format {
        case .step:
            return try loadSTEP(from: url, progress: progress)
        case .stl:
            return try loadSTL(from: url, robust: robust)
        case .obj:
            return try loadOBJ(from: url)
        case .brep:
            return try loadBREP(from: url)
        case .iges:
            return try loadIGES(from: url, progress: progress, robust: robust)
        case .jww:
            return try JWWLoader.load(from: url)
        case .dxf:
            return try DXFLoader.load(from: url)
        case .dwg:
            return try DWGLoader.load(from: url)
        }
    }

    private static func loadSTEP(from url: URL, progress: ImportProgress?) throws -> ShapeLoadResult
    {
        let doc = try Document.load(from: url, progress: progress)
        let pairs = leafShapesWithColors(of: doc)
        let shapesWithColors: [(shape: Shape, color: SIMD4<Float>?)] = pairs.map { pair in
            let rgba: SIMD4<Float>?
            if let c = pair.color {
                rgba = SIMD4<Float>(Float(c.red), Float(c.green), Float(c.blue), Float(c.alpha))
            } else {
                rgba = nil
            }
            return (shape: pair.shape, color: rgba)
        }
        return ShapeLoadResult(
            shapesWithColors: shapesWithColors,
            dimensions: doc.dimensions,
            geomTolerances: doc.geomTolerances,
            datums: doc.datums
        )
    }

    /// The shapes of a document that are geometry: one per leaf, with its colour.
    ///
    /// `Document.shapesWithColors()` returns every node that has a shape, so an assembly's root,
    /// which holds the compound of everything below it, comes back beside the children that make
    /// it up, and every triangle in the file is drawn twice (#41). An assembly that merely groups
    /// is structure, not geometry, so it is left out when its children give shapes of their own.
    /// One whose children give none, and a compound that is the only thing in the file, is the
    /// model and is kept.
    ///
    /// A component that is itself an assembly reports no children of its own (the XCAF reference
    /// has none), only the compound of its parts placed in the parent. That compound is split into
    /// its solids, which keeps the placement, and takes the component's colour.
    private static func leafShapesWithColors(of doc: Document) -> [(shape: Shape, color: Color?)] {
        var results: [(shape: Shape, color: Color?)] = []
        func collect(_ nodes: [AssemblyNode]) {
            for node in nodes {
                let before = results.count
                let children = node.children
                collect(children)
                guard results.count == before, let shape = node.shape else { continue }
                if children.isEmpty, node.referredNode?.isAssembly == true {
                    let solids = shape.subShapes(ofType: .solid)
                    for solid in solids.isEmpty ? [shape] : solids {
                        results.append((shape: solid, color: node.color))
                    }
                } else {
                    results.append((shape: shape, color: node.color))
                }
            }
        }
        collect(doc.rootNodes)
        return results
    }

    private static func loadSTL(from url: URL, robust: Bool) throws -> ShapeLoadResult {
        let shape = try (robust ? Shape.loadSTLRobust(from: url) : Shape.loadSTL(from: url))
        return ShapeLoadResult(shapesWithColors: bodyEntries(from: shape))
    }

    private static func loadOBJ(from url: URL) throws -> ShapeLoadResult {
        let shape = try Shape.loadOBJ(from: url)
        return ShapeLoadResult(shapesWithColors: bodyEntries(from: shape))
    }

    private static func loadBREP(from url: URL) throws -> ShapeLoadResult {
        let shape = try Shape.loadBREP(from: url)
        return ShapeLoadResult(shapesWithColors: bodyEntries(from: shape))
    }

    private static func loadIGES(from url: URL, progress: ImportProgress?, robust: Bool) throws
        -> ShapeLoadResult
    {
        let shape =
            try
            (robust
            ? Shape.loadIGESRobust(from: url, progress: progress)
            : Shape.loadIGES(from: url, progress: progress))
        return ShapeLoadResult(shapesWithColors: bodyEntries(from: shape))
    }

    /// One `shapesWithColors` entry per body, so the colorless formats match the
    /// per-body granularity the STEP path already gives via `Document.shapesWithColors()`.
    ///
    /// Since OCCTSwift v1.11.3 the robust importers return a `Compound` of solids
    /// for a multibody file (before then they silently dropped all but the first,
    /// SecondMouseAU/OCCTSwift#302). A plain `Solid`, or a compound that carries no
    /// solids (e.g. a raw-mesh STL that came back as loose faces), stays a single
    /// entry: the caller still gets the whole shape, just not split. These formats
    /// carry no color, so every entry is `nil`.
    private static func bodyEntries(from shape: Shape) -> [(shape: Shape, color: SIMD4<Float>?)] {
        let bodies = shape.shapeType == .solid ? [shape] : shape.subShapes(ofType: .solid)
        return (bodies.isEmpty ? [shape] : bodies).map { (shape: $0, color: nil) }
    }
}
