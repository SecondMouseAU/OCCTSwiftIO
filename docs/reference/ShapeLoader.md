---
title: ShapeLoader
parent: API Reference
---

# ShapeLoader

`ShapeLoader` is a headless CAD file loader. Its static methods load STEP / IGES / BREP / STL / OBJ /
JWW into OCCT `Shape`s plus document metadata, returning a `ShapeLoadResult`. There is no Viewport
dependency; renderable bodies live in OCCTSwiftTools, which wraps this package.

## Topics

- [`ShapeLoadResult`](#shapeloadresult) · [Edge sources](#edge-sources) · [`ShapeLoader.load(from:format:progress:)`](#shapeloaderloadfromformatprogress) · [`ShapeLoader.loadRobust(from:format:progress:)`](#shapeloaderloadrobustfromformatprogress) · [`ShapeLoader.loadFromManifest(at:)`](#shapeloaderloadfrommanifestat)

---

## `ShapeLoadResult`

The value returned by every `ShapeLoader` entry point: pure shape + document data.

```swift
public struct ShapeLoadResult: @unchecked Sendable {
    public var shapesWithColors: [(shape: Shape, color: SIMD4<Float>?)]
    public var dimensions: [Document.Dimension]
    public var geomTolerances: [Document.GeomTolerance]
    public var datums: [Document.Datum]
    public var manifest: ScriptManifest?
    public var warnings: [DrawingWarning]
    public var drawing: DXF.Drawing?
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
    )

    /// Convenience: just the shapes, dropping color info.
    public var shapes: [Shape] { get }
}
```

- `shapesWithColors`: source shapes paired with a per-shape color, `nil` when the format carries no
  color (STL / OBJ / BREP / IGES). **One entry per body:** a multibody file yields one entry per solid,
  matching what the STEP path produces via `Document.shapesWithColors()`. A single-body file, or one
  whose result carries no solids (e.g. a raw-mesh STL that loads as loose faces), yields a single entry.
  This requires OCCTSwift ≥ 1.11.3, where the robust importers return a compound of solids for
  multibody files instead of dropping all but the first ([OCCTSwift#302](https://github.com/SecondMouseAU/OCCTSwift/issues/302)).
- `dimensions` / `geomTolerances` / `datums`: AP242 GD&T extracted from the document (STEP only;
  empty otherwise). The element types (`Document.Dimension`, `Document.GeomTolerance`, `Document.Datum`) come from
  OCCTSwift.
- `manifest`: the decoded manifest, populated only by `loadFromManifest`.
- `warnings`: what a drawing read left out or assumed, as the same `DrawingWarning`s `DrawingLoader`
  gives (skipped entities by type and layer, entities and records a DWG could not read, a block that
  is missing, cyclic or too deeply nested, paper space, an undeclared unit, an empty drawing). Filled
  for **DXF, DWG and JWW**, whose block references are expanded so the geometry in a block is in the
  compound ([#70](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/70)); empty for every other
  format. It also carries one `.noEdges` warning for each type and layer of entity that was read and
  gives no edge, so is not in the compound: text, dimensions, hatches, leaders, tolerance frames,
  solid fills, wipeouts and 3D faces. Drawable geometry that makes none is `.degenerate` (no size:
  a zero-length line, a zero-radius circle, a polyline with no vertices, an ellipse with no axis or
  sweep, a spline of one point) or `.notBuilt` (OCCT would not build it), and is not in the
  compound. An ellipse or a spline whose own curve OCCT would not build is in the compound as lines
  and arcs fitted to it, and is `.fitted` (see [Ellipses and splines](#ellipses-and-splines);
  it was `.notBuilt` until [#135](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/135)).
  `DrawingLoader` gives none of the four; it returns the entities themselves. A JWW is read as `DrawingLoader` reads it, at full size, so it also carries
  the JWW warnings (a layer group with no scale, groups at different scales, dimension values no
  rebuilt dimension explains, strings that are not all CP932; see [DrawingLoader](DrawingLoader.md#jww),
  [#67](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/67)).
- `drawing` and `edgeSources`: for **DXF, DWG and JWW**, the drawing the compound was made from
  and, for each edge of the compound, the entity it came from (see [Edge sources](#edge-sources)).
  `nil` and empty for every other format.
- `shapes`: convenience accessor returning just the shapes.

---

### Edge sources

The compound of a DXF, DWG or JWW is edges with no colour and no name, so an edge alone does not
say which entity it was: its layer, its identity and its line type (a hidden line against a
visible one) are the entity's. `edgeSources` carries that
([#143](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/143)).

```swift
public struct DrawingEdgeSource: Hashable, Sendable {
    public var entityIndex: Int
    public var piece: Int
    public var layer: String
    public init(entityIndex: Int, piece: Int = 0, layer: String = "0")
}
```

- **One source for each edge, in the order of the compound's edges**: `edgeSources[k]` is the
  source of `shapes[0].subShapes(ofType: .edge)[k]`, and the two arrays have the same count.
  The sources are in the order of the entities.
- **`entityIndex` indexes `drawing.entities`**, and `drawing` is the drawing as the shapes path
  read it, with block references expanded and attributes as `TEXT`. It is not always index for
  index the drawing `DrawingLoader.read(from:)` returns for the same file (that read leaves an
  attribute on its reference), so use the result's own `drawing`. An entity that came out of a
  block has the references it came through in `drawing.identities[i].via`.
- **`piece` says which of the entity's edges this is.** A line, an arc, a circle, an ellipse and
  a spline make one edge, piece 0. A polyline makes one for each segment, and `piece` is the index
  of the segment, which starts at the vertex of that index (a segment of no length makes no edge,
  so the pieces of a polyline can skip a number; the segment that closes a closed polyline
  starts at its last vertex). A spline flagged closed whose curve does not
  close is two edges, and piece 1 is the line that closes it. An ellipse or a spline that is in
  the compound as fitted lines and arcs ([below](#ellipses-and-splines)) has one source for each
  fitted piece, numbered along the curve from 0.
- **`layer` is the entity's layer**, as the drawing has it. It is on the source because
  SwiftDXF's `DXF.Entity` has no public `layer` of its own: without it a caller would match the
  entity's case to read one.
- **An entity that makes no edge is in no source**: text, a dimension, a hatch, geometry with no
  size. The vertex of a `POINT` is in the compound and is not an edge, so it has no source
  either.
- `drawing` is set and `edgeSources` is empty where the drawing made no edge at all.

From an edge to what the drawing says of it:

```swift
let result = try await ShapeLoader.load(from: dxfURL, format: .dxf)
guard let drawing = result.drawing, let compound = result.shapes.first else { return }
var hidden: [Shape] = []
for (edge, source) in zip(compound.subShapes(ofType: .edge), result.edgeSources) {
    let i = source.entityIndex
    source.layer                                      // the entity's layer
    drawing.entities[i]                               // the entity itself
    drawing.identities[i]                             // its handle and where it was in the file
    let name = drawing.effectiveLineType(ofEntityAt: i)   // BYLAYER resolved
    if drawing.lineType(named: name)?.isContinuous == false { hidden.append(edge) }
}
```

`effectiveLineType(ofEntityAt:)`, `lineType(named:)` and `LineType.isContinuous` are SwiftDXF's.
A name with no record in the drawing's `LTYPE` table gives `nil` from `lineType(named:)`; the
example counts such an entity as not dashed. No edge is left out by line type or by layer here:
the sources are there so that a caller can make any such choice.

`DXFLoader.shapes(of:)` is the same step for a `DXF.Drawing` already in hand, such as the one
`DrawingLoader.read(from:)` returns, and its result has that drawing and its edge sources:

```swift
public static func shapes(of drawing: DXF.Drawing) -> ShapeLoadResult
```

**For a PDF, which `ShapeLoader` does not read, a caller passes `result.drawing` to
`DXFLoader.shapes(of:)` to get edges with sources**:

```swift
let page = try DrawingLoader.read(from: pdfURL)
let result = DXFLoader.shapes(of: page.drawing)
// result.edgeSources and result.drawing, as above; a dashed stroke's line type is `PDF_...`
```

A PDF's line types are in the [DrawingLoader reference](DrawingLoader.md#what-comes-out).

The drawing is expected to have its block references expanded, which is `DrawingLoader`'s
default. For one read with `expandBlocks: false`, a block left on its reference makes no edge,
and the warnings are still worked out as for an expanded read, so what could not be read inside
a block definition is not warned of: take those from the `DrawingResult` of the read. The
warnings are otherwise those `DrawingLoader` gives for the drawing itself (not a JWW's or a
PDF's own, which are on the `DrawingResult` only), and then the shapes path's own.

`DXFLoader.loadContours` has no such record and no line type filter: it chains every entity
SwiftDXF's contour layer takes, and `DXF.Contour.Options` chooses by layer only, so a dashed
line can close or split a region. That choice would be SwiftDXF's to add.

---

### Ellipses and splines

A DXF, DWG or JWW ellipse or spline is the curve it is in the compound, not lines and arcs
fitted to it. The edges lie in the `Z = 0` plane, as every edge of this path does (z is not used).

- **An `ELLIPSE`**, and the elliptical arc a JWW writes as one, is an ellipse edge with the major
  axis it has: `center + major cos t + minor sin t`, counter-clockwise from the start parameter to
  the end, through parameter 0 when the end is the smaller, and the whole ellipse when they are
  equal or a turn apart. A ratio of 1 is a circle edge; a ratio above 1, which some writers emit,
  is read with its axes turned, as SwiftDXF's reader does.
- **A `SPLINE` with control points** is one B-spline edge of its control points, knots, degree and
  weights (rational where the weights differ), over the parameter range `knots[degree]` to
  `knots[n]`, which is the whole curve of a clamped knot vector and the middle of an unclamped one
  such as AutoCAD writes a periodic spline with. Its data is repaired as `DXF.Spline.point(at:)`
  repairs it (degree held to `1...n - 1`, an invalid knot vector or weights replaced), and the
  edge is checked against `point(at:)` at the ends and in the middle of its knot spans, to a
  billionth of the control polygon's extent. A closed periodic spline whose control points wrap is
  one closed edge. A spline flagged closed whose curve does not end where it began gets a line
  that closes it, as SwiftDXF closes it when it fits or flattens it.
- **A `SPLINE` of fit points alone** is a B-spline through all of them (OCCT's interpolation: a
  cubic through the points, closed on itself when the spline is closed). The file's end tangents
  are not read, so a curve between the points can differ from the one a CAD program draws; two
  fit points are a line. SwiftDXF flattens such a spline as a Catmull-Rom curve, which this does
  not follow.
- **A spline that is exactly a line or one circle** (SwiftDXF's `CurveFit.isExact`) is that edge,
  as before: a line, a circular arc, or a whole circle (not the two half-turn arcs the fit
  gives).
- **Where OCCT will not build the curve** (or builds one that is not what SwiftDXF evaluates), the
  entity is lines and circular arcs fitted within one ten-thousandth of the drawing's diagonal, in
  the drawing's own units, as it was from #75 to this change, and a `.fitted` warning counts it:
  `N SPLINE entities on layer L could not be built by OCCT as the curve itself, so they are in the
  compound as lines and arcs fitted to them`. The count is of entities; nothing is approximated
  without one. An ellipse or a spline with no size is `.degenerate`, as before.

`loadContours` is unchanged: a face is bounded by lines and circular arcs, so its ellipses and
splines are still fitted to them.

**What it costs** ([#138](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/138)). Building the
curve where v2.7.1 fitted lines and arcs does not change how long a DXF takes to load by an amount
that can be told from the spread of the timing. `ShapeLoader.load(from:format: .dxf)` over 37 DXFs
that hold splines (1,800 splines and 1,732 ellipses between them) took 9.94 s of processor time on
v2.7.1 (9.83 to 10.07 over seven passes) and 10.03 s on v2.8.0's sources (9.92 to 10.07), in a
release build: 1.01 times.

- **Nearly all of a DXF load is SwiftDXF reading the text.** The parse alone
  (`DXFLoader.readEntities` with the options the shapes path reads with) is 9.6 s of the 10 s on
  both, 96 to 97 %. What is left, the edges and the warnings, is 285 ms on v2.7.1 (268 to 372) and
  317 ms now (297 to 392): 1.11 times, 32 ms more over the 37 files. It is a difference of two
  timed reads of each file, so it carries the spread of both.
- **The drawing with most splines**, McMaster's 7021N13 (465 splines, 974 entities, 4.3 MB; 4,767
  edges on v2.7.1 and 4,376 now), loads in 1.77 s and 1.78 s; what is left after the parse is 59 ms
  and 85 ms, 1.4 times: 25 ms more, 1.4 % of the load. v2.8.0's notes gave 0.62 s and 0.76 s for it
  in a debug build; those cannot be the whole load, which takes longer than that in a release
  build. What they timed is not recorded; the building alone is the likely answer.
- **Small drawings are no slower.** The 30 drawings of the set that are made-up parts (47 to 962
  entities each) load in 196 ms together on v2.7.1 and 183 ms now, and what is left after the parse
  is 93 ms and 82 ms.
- **Which files.** The 7 DXFs of 11 McMaster part drawings that hold a spline, and 30 DXFs of
  made-up parts drawn for comparing a PDF with its DXF, each the one DXF of its view; all are in
  a local folder and not in this repository. They are not the 26 DXF and DWG files or the 211 JWW
  and DXF files v2.8.0's notes counted edges over, which were not found as a set.
- **What was timed, and where.** One load of each file in one process, the processor time of each
  (`getrusage`), a pass of each version in turn with the order swapped every round, seven rounds;
  a scratch executable against a copy of each version, both on OCCTSwift 4.1.0, SwiftDXF 0.7.1
  and OCCTSwiftPDF 0.5.0, which is not in this repository. 2026-12-24, Apple M4 (10 cores),
  macOS 27.3.1, Swift 6.4.4, `swift build -c release`, on a machine busy with other builds (a
  1-minute load average of 40 to 78), so the seconds are an upper estimate and the comparison is
  the result. DWG and JWW files were not timed.

---

## `ShapeLoader.load(from:format:progress:)`

Loads a CAD file. STEP and IGES honour the `progress` observer; STL / OBJ / BREP loaders are
single-call upstream and don't surface progress.

```swift
public static func load(
    from url: URL,
    format: CADFileFormat,
    progress: ImportProgress? = nil
) async throws -> ShapeLoadResult
```

- **Parameters:** `url`: the file to load; `format`: the `CADFileFormat` selecting the code path;
  `progress`: optional `ImportProgress` observer (see [ImportProgressClosure](ImportProgressClosure.md)).
- **Returns:** a `ShapeLoadResult` with shapes, colors, and (for STEP) AP242 metadata.
- **Throws:** rethrows OCCTSwift import errors; `ImportError.cancelled` if `progress.shouldCancel()`
  returns `true`.
- **Example:**
  ```swift
  let result = try await ShapeLoader.load(from: stepURL, format: .step)
  for (shape, color) in result.shapesWithColors { print(shape, color as Any) }
  ```

---

## `ShapeLoader.loadRobust(from:format:progress:)`

Robust variant: routes STL and IGES through the sewing/healing path (which closes gaps the basic
importer can't). For STEP / OBJ / BREP this is identical to `load(from:format:progress:)`.

```swift
public static func loadRobust(
    from url: URL,
    format: CADFileFormat,
    progress: ImportProgress? = nil
) async throws -> ShapeLoadResult
```

- **Parameters:** as `load(from:format:progress:)`.
- **Returns:** a `ShapeLoadResult`.
- **Throws:** rethrows OCCTSwift import / healing errors; `ImportError.cancelled` on cancellation.
- **Example:**
  ```swift
  let healed = try await ShapeLoader.loadRobust(from: igesURL, format: .iges)
  ```

---

## `ShapeLoader.loadFromManifest(at:)`

Loads bodies from a script manifest (`manifest.json` + sibling BREP files). Resolves each
`BodyDescriptor.file` relative to the manifest's directory and skips entries whose file is missing.
This entry point is synchronous `throws`, not `async`.

```swift
public static func loadFromManifest(at url: URL) throws -> ShapeLoadResult
```

- **Parameters:** `url`: the URL of the `manifest.json` document.
- **Returns:** a `ShapeLoadResult` whose `manifest` property holds the decoded `ScriptManifest` and
  whose `shapesWithColors` pairs each loaded BREP body with its `BodyDescriptor.color`.
- **Throws:** if the manifest can't be read or decoded, or if a referenced BREP fails to load.
- **Example:**
  ```swift
  let result = try ShapeLoader.loadFromManifest(at: manifestURL)
  print(result.manifest?.bodies.count ?? 0, "bodies")
  ```
