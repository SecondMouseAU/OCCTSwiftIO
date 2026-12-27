# OCCTSwiftIO

[![Swift](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2FSecondMouseAU%2FOCCTSwiftIO%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/SecondMouseAU/OCCTSwiftIO)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2FSecondMouseAU%2FOCCTSwiftIO%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/SecondMouseAU/OCCTSwiftIO)
[![License](https://img.shields.io/badge/license-LGPL--2.1-blue)](LICENSE)
[![Docs](https://img.shields.io/badge/docs-page-2ea44f)](https://secondmouseau.github.io/OCCTSwiftIO/)

📖 **Documentation:** <https://secondmouseau.github.io/OCCTSwiftIO/>

Headless file I/O for the [OCCTSwift](https://github.com/SecondMouseAU/OCCTSwift) ecosystem. **No
Viewport dependency**: safe for CLIs, batch pipelines, and server-side workflows. The package ships
**two products** so consumers take only what they need:

| Product | Depends on OCCT? | What it's for |
|---|---|---|
| **`MeshIO`** | **No** (pure Swift) | 3D **mesh** formats → a neutral `Mesh` (positions + indices). |
| **`OCCTSwiftIO`** | Yes | **CAD B-Rep** load/export as OCCT `Shape`s, plus **2D vector drawings** (JWW, DXF, DWG) as edges or as entities, and **vector PDF** as entities. |

The split lets OCCT-free consumers (e.g. a raw-mesh pipeline) read meshes without pulling in the 1.3 GB
kernel. The two products are independent: `OCCTSwiftIO` does not depend on `MeshIO`, so taking it does
not build the mesh-format stack (ThreeMF and its C++ interop, SwiftGLTF, SwiftPMX, SwiftX).

## Format coverage

`MeshIO` reads STL, OBJ, PLY, glTF / GLB, 3MF, PMX and DirectX `.x`, and writes all but PMX and `.x`.
`OCCTSwiftIO` reads STEP, IGES, BREP, STL and OBJ as OCCT shapes, the 2D vector formats JWW, DXF
and DWG, and vector PDF drawings (through `DrawingLoader` only), and writes STEP, BREP, OBJ, PLY,
glTF and GLB. [Formats](docs/formats.md) has the full
table, the backend for each format and the per-format notes.

## Install

```swift
dependencies: [
    .package(url: "https://github.com/SecondMouseAU/OCCTSwiftIO.git", from: "2.0.0"),
],
// then add the product(s) you need:
.target(name: "YourTarget", dependencies: [
    .product(name: "MeshIO", package: "OCCTSwiftIO"),        // mesh, no OCCT
    .product(name: "OCCTSwiftIO", package: "OCCTSwiftIO"),   // CAD + 2D drawings (pulls OCCT)
]),
```

`from: "2.0.0"` takes the stable 2.x line, whose releases declare OCCTSwift 4.0.0 or later: 4.0.1 from 2.5.1 and 4.0.2 from 2.7.1. A lockfile on
an OCCTSwift before 4.0.1 no longer resolves, because the kernel downloads of earlier releases were deleted (SecondMouseAU/OCCTSwift#3577). The
[Releases](https://github.com/SecondMouseAU/OCCTSwiftIO/releases) page has the current one. The 1.x line, last released at 1.8.0,
requires OCCTSwift 3, whose kernel download was deleted too, so it no longer resolves from a clean cache. It also does not have most of the 2D drawing work described below: `DrawingLoader`, DWG, `DXFLoader.loadContours`, block
expansion and `ShapeLoadResult.warnings` for a DXF, a JWW at full size, or `OCCTSwiftIO` building without `MeshIO`.

## MeshIO: pure-Swift mesh I/O

```swift
import MeshIO

let mesh = try MeshIO.load(contentsOf: url)        // .stl/.obj/.ply/.gltf/.glb/.3mf/.pmx/.x
print(mesh.vertexCount, mesh.triangleCount, mesh.bounds as Any)

try MeshIO.write(mesh, to: outURL)                 // format inferred from extension
try MeshIO.write(mesh, to: stlURL, format: .stl, asciiSTL: true)
```

`Mesh` is a value type (`positions: [SIMD3<Float>]`, `indices: [UInt32]`, `submeshes: [Submesh]`). PMX
carries its material sections through as `submeshes` (empty for every other format, including `.x`):
isolate one part of a whole-model PMX with `sub.indexOffset ..< sub.indexOffset + sub.indexCount`. PMX/`.x`
are read via the standalone [SwiftPMX](https://github.com/SecondMouseAU/SwiftPMX) /
[SwiftX](https://github.com/SecondMouseAU/SwiftX) packages; 3MF via
[ThreeMF](https://github.com/tomasf/ThreeMF); glTF read via
[SwiftGLTF](https://github.com/schwa/SwiftGLTF) (write is native).

## OCCTSwiftIO: CAD + JWW + DXF + DWG + PDF

```swift
import OCCTSwift
import OCCTSwiftIO

// STEP / IGES / BREP → shapes + colors + AP242 metadata.
let result = try await ShapeLoader.load(from: stepURL, format: .step)

// JWW (Jw_cad 2D drawing) → a compound of OCCT edges (lines, arcs/circles, points), at full size.
let drawing = try await ShapeLoader.load(from: jwwURL, format: .jww)

// DXF → the same: one compound of curve edges (lines, arcs, circles, ellipse edges, B-spline edges).
let dxf = try await ShapeLoader.load(from: dxfURL, format: .dxf)

// DWG → the same compound of edges, read in process (no tool to install).
let dwg = try await ShapeLoader.load(from: dwgURL, format: .dwg)
dwg.warnings   // what was not read, as DrawingLoader reports it; block references are expanded

// Export shapes to STEP / BREP / OBJ / PLY / glTF / GLB.
try await ExportManager.export(shapes: result.shapes, format: .glb, to: outURL)
```

### One call for 2D drawings

`DrawingLoader.read(from:)` reads a DXF, a DWG, a JWW or a page of a vector PDF and returns one
`DrawingResult`, so a consumer neither picks a reader nor branches on the extension. The format
comes from the file's bytes.

```swift
let result = try DrawingLoader.read(from: url)
result.drawing   // DXF.Drawing: entities (including hatches and leaders), layers, units, extents, block references
result.source    // file name, SHA-256, format, the format's own version, and for a DWG SwiftDWG's release
result.warnings  // what was skipped by type and layer, could not be read, or assumed, as data
result.drawing.identities[i]   // a stable identity for entity i: its DXF handle, else its position
result.rebuiltDimensions       // JWW: the dimensions rebuilt from loose pieces, by identity, with their pieces
result.unexplainedDimensionValues   // JWW: dimension values that are not dimensions, at full size
result.layerGroupScales        // JWW: each layer group's scale, multiplied out (80 for 1:80)

// A DXF or DWG keeps its dimensions as loose pieces and is at the size it was drawn at. Ask, and the
// dimensions are recovered and the scale they imply is offered, not applied:
let recovered = try DrawingLoader.read(from: url, options: .init(recoversDimensions: true))
recovered.rebuiltDimensions    // the recovered dimensions, by identity, with the pieces they were built from (pieceIdentities)
                               // and what each is to its dimension (pieceKinds, SwiftDXF's roles)
recovered.inferredScales       // each layer group's scale, with how many values support it and how many do not
recovered.inferredScale        // 80 for a drawing at 1:80, when the groups agree; the lengths are still as drawn
```

DWG is read by [SwiftDWG](https://github.com/SecondMouseAU/SwiftDWG) in process, with no tool to
install, JWW through SwiftJWW at full size with the dimensions it rebuilds from loose pieces, vector
PDF by [OCCTSwiftPDF](https://github.com/SecondMouseAU/OCCTSwiftPDF), DXF directly.
Block references are expanded by default, each expanded entity's identity listing the references
it came through, so a title block can be kept or dropped by name; pass
`.init(expandBlocks: false)` to leave them. `.hatch` and `.leader` are entity cases (boundary loops,
and vertices with the annotation handle), `layers` and `lineTypes` are the file's tables, and a
spline or ellipse can be turned into lines and arcs within a tolerance with
`entity.fitted(tolerance:)`. A `DIMENSION` carries `rotation`, a `computedMeasurement`
(`measurement` is `nil` when the file stored none), its style's precision, and its text split into
parts. These come from [SwiftDXF](https://github.com/SecondMouseAU/SwiftDXF) 0.4.0 or later.

### Vector PDF

```swift
let result = try DrawingLoader.read(from: pdfURL)                              // the first page that is not empty
let third = try DrawingLoader.read(from: pdfURL, options: .init(pdfPage: 3))   // a chosen page
result.source.page, result.source.pageCount
```

A PDF drawing comes in **at the size of the sheet**, in millimetres on the paper: no scale is read
or inferred, and a `scaleNotStated` warning says so. A PDF has no circle, ellipse or spline: each
is Bezier curves or chords, which OCCTSwiftPDF's recovery (0.22.0 or later) gives back as a
`.circle`, an `.arc`, an `.ellipse` or one `.spline` for a smooth run, tagged `FITTED` in its
identity, where it recognises one; any other curve is a `.spline` for each Bezier curve, and
chords stay lines. A point a path repeats (a line to where the pen already is, in a path that
draws more) is no entity, and does not cut a spline or an ellipse in two (OCCTSwiftPDF 0.9.0).
Seven chords or more that fit a circle are an `.arc` (OCCTSwiftPDF 0.10.0; eight until then; from
0.10.1 a run of seven takes no chord that a longer arc needs), and
where lines meet a curve at a point the path writes twice, their polyline has that vertex once.
A circle drawn as one closed stroke of 15 chords or more on a coarse grid (0.04 to 0.09 mm) is
one `.circle` where OCCTSwiftPDF's test of the whole turn passes it (0.12.0; until then such a
stroke could be two or three arcs, one arc with a chord or two left over, or nothing but its
chords, and a stroke the test refuses still is); a closed circle of 7 to 14 chords was not read as
a circle until 0.15.0, and is one now only where it carries a driver's marks (below).
A circle drawn as two strokes of chords on a coarse grid, each a half of it, is one `.circle`
where the halves meet end to end on one circle and are stroked in one style, the same layer,
colour and dash pattern (OCCTSwiftPDF 0.13.0; two `.arc`s until then, and still so for halves
that do not meet or differ in style; the reference has every condition of the join).
A whole turn of chords is a `.circle` where each vertex is within half a grid step of its place
on a circle stepped round by one angle, which is what a driver's rounding leaves (OCCTSwiftPDF
0.14.0), and, from 0.18.0, its chords are 3 grid steps or under: in longer chords it is a
polygon and a `.polyline` (below). So a true circle of one closed stroke, cut in equal steps
of 3 grid steps or under, is no longer refused because
its centre is on a grid point or half a step from one (up to 4 times in 10 until then), and fewer
small ovals and rounded squares in coarse chords are read as a `.circle`: upstream's oval of 8 by
7.6 grid steps in 25 chords at 7 of 40 placements on the grid where it was at 33. The others stay
their chords, or the arcs of their pieces. A small circle in such chords that was not cut in
equal steps (under ten grid steps of radius) is refused with them, so one that was a `.circle`
can stop being one ([OCCTSwiftPDF#105](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/105)). The limit is upstream's: under 1.41 grid steps of circumference to a chord
that question is not asked of such a shape, which reads as before.
A small circle drawn as one closed stroke of 7 to 14 chords on a coarse grid is one `.circle`
where it is a turn a printer driver cut (OCCTSwiftPDF 0.15.0; a `.polyline` until then): its
first vertex is written twice (`m P`, then `l P` to the same point) and its chord on the fitted
circle is 1.5 to 3 grid steps, and each vertex is within half a grid step of its place on a
circle stepped round by one angle, as above. Entity counts and identities change on a drawing with such
circles. The same chords with the first vertex written once stay a `.polyline`, as does a
polygon of 7 to 14 sides as a CAD draws it. The limits are upstream's. It found the doubled
first vertex by looking for what set 360 circles of its paired sheets apart from 15 strokes of
one symbol, so those sheets do not test it independently: one application, one driver, one
family of sheets, and another driver may not write it, its small circles then staying chords.
A polygon, an oval or a rounded square in chords of that length that carries the mark can be
read as a `.circle` (upstream's octagon of 2.6 grid steps of radius at 40 of 40 placements, its
oval of 4.5 by 4.0 grid steps at 22 of 40), and a regular polygon
of 15 sides or more on a coarse grid is one with or without it where its sides are 3 grid
steps or under (in longer sides it is a `.polyline` from 0.18.0, below;
[OCCTSwiftPDF#108](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/108)).
A circle drawn as one closed stroke of Bezier curves that the tolerances of the fitting cut
into arcs is one `.circle` where it passes OCCTSwiftPDF's test of the whole stroke (0.17.0): a
path of curves only that ends on its start point, within the tolerance, or 3.5 times the noise
of the file's coordinates where that is more, of one circle, that goes once round it and (where
the noise is the wider) whose distance from it shows no second to sixth harmonic. Most often
that is a small circle a writer rounded to a coarse grid, but not only: a circle of any size
whose stroke starts on a curve too short to be an arc is read so too (upstream's is 1.38 mm in
radius), and so is a stroke in a file of finer numbers, where the tolerance alone decides.
Until 0.17.0 such a stroke was arcs and a spline: the symbol of the tests here, a circle of
four grid steps, was two `.arc`s and a `.spline` (three edges), and a stroke that starts on a
short curve one `.arc` of 355 to 360 degrees and a `.spline` (two edges). Entity kinds, counts
and identities change on a drawing with such circles, and on the shapes path one closed
circular edge stands where two or three edges did. Not every true circle passes: the test
leaves 6 to 66 per cent of upstream's hand-built circles of 6 to 32 curves the arcs they were.
The rule is OCCTSwiftPDF's `PDF.ArcFitting.closedCurveCircles`, on by default, and
`DrawingLoader` has no option for it: a caller that needs the earlier read calls OCCTSwiftPDF
with `closedCurveCircles: false`. The limits are upstream's. A closed shape of curves close to
a circle (a rounded square, a rounded hexagon or an obround) can be read as a `.circle`, most
of all under 3 grid steps of half-width (6 across) on a coarse grid
([OCCTSwiftPDF#125](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/125), open: of 960
hand-built strokes of each shape on a grid of 0.085 mm, upstream reads 280 rounded squares,
285 rounded hexagons and 237 obrounds as circles, where 0.16.0 read 1, 0 and 25), and on a
file of finer numbers a rounded square that is within the tolerance of a circle all the way
round is one; its paired drawings hold no such shape, and its evidence for the rule is one
writer and, for 406 of 422 circles, one symbol. The radius read of that symbol is 9.6 per
cent under its reference's, as the arcs before it were
([OCCTSwiftPDF#118](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/118), open).
A whole circle that a printer driver starts half a device unit from where its last curve ends
is one `.circle` and one closed circular edge (OCCTSwiftPDF 0.19.0). Acrobat PDFWriter writes
the start of a stroke as a whole number of device units and draws a circle as four Bezier
curves that end on a half unit, so the stroke ends 0.042 mm (300 to the inch) or 0.021 mm (600)
from its start, and until 0.19.0 that was an `.arc` of 341 to 359.7 degrees and an open edge
with that gap. It is a `.circle` where the page shows a device grid (the start of every
stroked path and the end of every straight segment a whole number of one step, at least 32
such positions), the arc is the whole of its path of curves, its ends are within 0.51 of a
step of each other, and the sweep it lacks is no more than 1.1 times what the gap subtends,
nor than 20 degrees. The circle has the arc's index, identity, centre and radius: the kind
changes, the counts of `.arc` and `.circle` move, and the edge is closed. The rule is
OCCTSwiftPDF's `PDF.ArcFitting.gridGapCircles`, on by default, and `DrawingLoader` has no
option for it: a caller that needs the earlier read calls OCCTSwiftPDF with
`gridGapCircles: false`. The limits are upstream's, and its figures: one driver and one
family of sheets (on its paired drawings 18,394 arcs on 82 of 326 sheets become circles, and
17,573 of the 17,575 that are matched are on a circle of the reference); a real ring open by
half a grid step or less and by 20 degrees or less on such a page reads as a `.circle`; one
stray position off the grid turns the rule off for the page; and the radius drawn on these
sheets is 0.5 to 1.5 device units under the reference's, because the driver dropped the
fraction, so the file holds the smaller circle
([OCCTSwiftPDF#140](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/140)).
The same driver's smallest circle, in a box of one device unit, is one `.circle` of half a
unit in radius, 0.042 mm (300 to the inch) or 0.021 mm (600), and one closed circular edge
(OCCTSwiftPDF 0.20.0, [OCCTSwiftPDF#139](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/139)). The start of
its stroke, rounded to a whole unit, is a whole radius off the circle, and until 0.20.0 the
stroke was an `.arc` and a `.spline` at 300 to the inch, or one `.spline` at 600, and open
edges. On a page that shows a device grid a stroked subpath of four curves and nothing else
whose start is within 0.51 of a step of its end is read from where it ends. At 300 to the
inch two entities become one, so the counts fall and later indices move down. **The radius
is under OCCTSwiftPDF's `minimumRadius` of 0.05 mm**, which that rule sets aside at its
default: a `FITTED` circle on such a page can be that small. OCCT builds a closed, valid
edge of it, and the shapes path has no least radius: nothing is dropped, fitted or warned
of. It runs under the same `gridGapCircles`. Upstream's figures: 6,204 strokes on 41 of its
326 paired drawings become circles, 6,128 of them on a circle of the paired drawing; one
driver and one family of sheets; and a stroke with anything else in its subpath, in more or
fewer than four curves, in a box of no whole number of steps, or on a page that shows no
grid is left as it was.
A circle that Acrobat Distiller draws as two half strokes that meet exactly, one of them
with a `c` piece of one grid step (0.06 point, 0.021 mm) at each end, is one `.circle` and
one closed circular edge on a page that shows a device grid (OCCTSwiftPDF 0.22.0,
[OCCTSwiftPDF#148](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/148)). Until 0.22.0 it was a `.spline` of the one piece and an `.arc` of 357.8 to 359.1
degrees, and on the shapes path an edge of one step and an open circular edge whose ends
are 0.021 mm apart. Two entities become one closed edge, so the counts fall, later
indices move down by one for each such ring, and the circle has the piece number the
spline had (`p1:op<n>:0:FITTED`). The rule is upstream's `bridgedCircles`, on by default;
there is no option here. From 0.22.0 the grid of a Distiller page is found too, where the
file's three decimals leave y two remainders of the step a thousandth apart
([OCCTSwiftPDF#147](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/147)): upstream reports no entity changed by that alone on any page it measured, and on
a page it did not measure the two grid rules above can now read a `.circle` where they
read an `.arc` or a spline. Upstream's figures: 19 fits on 7 of its 326 paired drawings
become circles, each on a circle the paired drawing has in two halves; one family of
sheets; a real flat of one grid step drawn as a curve between the arc's ends is read as
part of the circle; and a ring with a longer, bent or straight piece, a notch, strokes that
do not meet in the file, or on a page that shows no grid is not taken by this rule.
A whole turn of chords on a coarse grid in chords of over 3 grid steps is a polygon and stays
its chords, a `.polyline` and straight edges, where until OCCTSwiftPDF 0.18.0 it was a
`.circle` ([OCCTSwiftPDF#108](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/108)): a driver cuts a circle of any size into chords of about two steps, and
those read as before. `PDF.ArcFitting(gridMaximumChord: .infinity)`, through OCCTSwiftPDF,
gives the earlier read. A polygon with sides of 3 grid steps or under is still a `.circle`,
and a true circle cut into chords of over 3 grid steps is now a `.polyline`.
The recovery is partial (see the reference). Each stroked entity has a line
type in `drawing.entityLineTypes`, index for index with `entities`: `Continuous` for a solid
stroke and, for a dashed one, a name made of its pattern (`PDF_1058_706` draws 1.058 mm and skips
0.706 mm), with a record of that name in `drawing.lineTypes`; a text has none. **A dashed line,
circle, arc or whole ellipse drawn dash by dash is marked dashed**: some writers (the Acrobat
printer drivers most of all) draw each dash of a hidden line as a short solid stroke of its own,
and a row of them that OCCTSwiftPDF takes for one dashed line, circle, arc or ellipse keeps
every stroke as its own entity and has the `PDF_` name of the measured pattern on each, and so
has a stroke of no length that follows the row, which such a writer draws where the dashed
entity ends. `result.recoveredDashedLines` lists each such line, `result.recoveredDashedArcs`
each such circle or arc (with its centre and radius) and `result.recoveredDashedEllipses` each
such whole ellipse (with its centre and axes; OCCTSwiftPDF 0.9.0), and
`result.recoveredDashedStrokes` each run of dashes that is marked and given no shape
(OCCTSwiftPDF 0.11.0): read all four to see which line types were inferred. The strokes of a dashed ellipse stay strokes, so no ellipse edge is
built of one, and the list is what says which strokes are one ellipse.
`Options(recoversPDFDashedLines: false)` gives the line types as the file has them, for all of
them alike. It is an inference: a row of separate short lines can be marked, short strokes round
a circle can be, the dashes of an arc of an ellipse or of a spline are not taken as one curve,
and dashes that pass for an arc of a circle but fit an ellipse better are marked and are listed
in `recoveredDashedStrokes` with no curve. The ellipse rules come from one family of sheets through one writer (the figures are in
the reference). The
line type is on the entities only: a BRep edge does not carry one, and `edgeSources` names the
entity of each edge of `DXFLoader.shapes(of:)`
([#143](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/143)). A **scanned page is refused**
(`DrawingLoader.LoadError.scannedPDF`), not read as an empty drawing. The page rule, what is not
drawn and the errors are in the [DrawingLoader reference](docs/reference/DrawingLoader.md#pdf).

### DWG

[SwiftDWG](https://github.com/SecondMouseAU/SwiftDWG) (MIT) reads a DWG in process: there is no tool
to build or install, and nothing to find at run time. `import OCCTSwiftIO` brings its `DWG`
namespace into scope, so a `DWG.Error` can be caught by name. It reads R2000 to R2018 and, for simple
entities, R14; R12 and earlier throw `DWG.Error.unsupportedVersion`. It does not read every
entity, and a corrupt file is not proved safe for every byte: what it cannot read is counted and
reported as a `DrawingWarning`. The limits, what throws, and how corrupt files are checked are in
the [DWGLoader reference](docs/reference/DWGLoader.md#limits-that-matter-to-a-caller).

SwiftDWG is a Swift port of the DWG reader in [ACadSharp](https://github.com/DomCR/ACadSharp) (MIT),
together with the Open Design Alliance's published specification of the format. It is not a
clean-room implementation, and says so in its README and `NOTICE.md`.

### DXF closed regions as faces

`DXFLoader.loadContours(from:options:)` builds one planar face per closed region, with islands and
holes nested and subtracted, in millimetres. Chaining, nesting, unit conversion and the fitting of
ellipses and splines are done by [SwiftDXF](https://github.com/SecondMouseAU/SwiftDXF) (0.3.0 or
later, OCCT-free); this package turns the result into OCCT edges, wires and faces. Arcs stay true
circular arcs and lines stay lines, and an ellipse or a spline that bounds a face is an ellipse or
B-spline edge of it.

```swift
let result = try DXFLoader.loadContours(from: dxfURL, options: .init(layers: ["CUT"]))
for item in result.faces {
    item.face        // Shape: planar face in Z=0, holes subtracted
    item.outerWire   // Wire, counter-clockwise
    item.holeWires   // [Wire]
    item.area        // analytic area of the fitted contour, mm^2
    item.trueCurves  // the ellipses and splines that are edges as the curves they are
    item.fittedCurves // the ones kept as fitted lines and arcs, each with a reason
}
result.openChains    // segments that never closed (data, not an error)
result.warnings      // SwiftDXF warnings: units assumed, curves fitted, text ignored, ...
result.unbuilt       // contour shapes OCCT could not build (normally empty)
```

`load(from:)` and `ShapeLoader` keep returning a single compound of edges, with block references
expanded and what was left out in `ShapeLoadResult.warnings`. `ShapeLoadResult.edgeSources` names,
for each edge of the compound, the entity of `ShapeLoadResult.drawing` it came from, so a caller
can ask for the edge's layer, identity and line type and, for one, tell a hidden line from a
visible one ([reference](docs/reference/ShapeLoader.md#edge-sources)). Within the compound, an `ELLIPSE` (and an
elliptical arc, which a JWW writes as one) is an ellipse edge and a `SPLINE` is a B-spline edge of
its own control points, knots, degree and weights (or a cubic through the points, with the end tangents the file stores, for a spline of fit
points alone), and a spline that is really a line or a circle comes back as that one edge. Where
OCCT will not build the curve, it is lines and circular arcs fitted within one ten-thousandth of the
drawing diagonal in the drawing's own units, and a `.fitted` warning counts it. `loadContours`
gives the same curve as the edge of a face, where the entity is found on the face's boundary,
and lists in `fittedCurves` each one it left as lines and arcs fitted within a tolerance
in millimetres ([how it finds them](docs/reference/ShapeLoader.md#faces-bounded-by-an-ellipse-or-a-spline)).

For body-producing loaders (CPU mesh + pick data for AIS), use
[OCCTSwiftTools](https://github.com/SecondMouseAU/OCCTSwiftTools), which wraps this package.

## Architecture position

```
OCCTSwiftTools     (bridge: Shape ↔ ViewportBody)
       ↑
OCCTSwiftIO        ← this repo (headless file I/O)        MeshIO  ← pure-Swift mesh (no OCCT)
       ↑                                                     ↑
OCCTSwift          (B-Rep kernel)              SwiftPMX / SwiftX / ThreeMF / SwiftGLTF / SwiftJWW / SwiftDXF / SwiftDWG / OCCTSwiftPDF
```

**Hard rule: no Viewport dependency in this package.** Produce `ViewportBody`s in OCCTSwiftTools.

## License

LGPL-2.1 (inherited from OCCTSwift / OCCT). The mesh-format reader packages carry their own permissive
licenses (MIT / BSD-3). OCCTSwiftPDF is LGPL-2.1.
