---
type: component
title: Components index
resource: https://github.com/SecondMouseAU/OCCTSwiftIO
tags: [index]
description: Public modules / API surfaces exposed by OCCTSwiftIO.
timestamp: 2026-12-26
---

# Components

Public products/targets from `Package.swift` (there are two), plus the key API surfaces from the README.

- **`MeshIO`** (library product / target): pure Swift, no OCCT. `MeshIO.load(contentsOf:weldEpsilon:)`
  reads STL, OBJ, PLY, glTF, GLB, 3MF, PMX and DirectX `.x` into a neutral `Mesh`;
  `MeshIO.write(_:to:format:asciiSTL:)` writes all but PMX and `.x`. The two products do not depend
  on each other. Everything each one reads and writes is in
  [Formats](https://github.com/SecondMouseAU/OCCTSwiftIO/blob/main/docs/formats.md).
- **`OCCTSwiftIO`** (library product / target): the OCCT-backed product. Headless, no Viewport.
  - `ShapeLoader.load(from:format:)`: async loader returning shapes, per-shape colors, and AP242
    dimensions/datums. Supported input formats (`CADFileFormat`): STEP, IGES, STL, OBJ, BREP, and
    the 2D vector formats DXF, DWG and JWW, which load as one compound of edges with block
    references expanded and what was left out in `warnings`. For those three the result also holds
    the `drawing` the compound was made from and `edgeSources`, one `DrawingEdgeSource` (entity
    index, piece and layer) for each edge in the order of the compound's edges, so a caller reaches an
    edge's layer, identity and line type (#143); `DXFLoader.shapes(of:)` is that step for a
    `DXF.Drawing` already read. A STEP assembly loads as one entry per
    leaf, not as its root compound too. `ShapeLoader.loadFromManifest(at:)` reads a `ScriptManifest`.
  - `ExportManager.export(shapes:format:to:)`: async exporter. Supported output formats: glTF,
    GLB, OBJ, PLY, STEP, BREP.
  - `DrawingLoader.read(from:options:)`: one call and one `DrawingResult` for DXF, DWG, JWW and
    vector PDF:
    the SwiftDXF `DXF.Drawing`, a `DrawingSource` (file name, SHA-256, format, version, and in
    `readerVersion` SwiftDWG's `DWG.readerVersion` for a DWG; `nil` for the others, whose readers
    have no version constant, #54) and
    `DrawingWarning`s (skipped entities by type and layer, entities and records a DWG could not
    read, paper space, missing blocks, undeclared units). The format is sniffed from the bytes
    (`DrawingFormat.sniff`). DWG is read by SwiftDWG, JWW by SwiftJWW and passed through its DXF
    writer at full size, with the dimensions it rebuilds from loose pieces listed in
    `rebuiltDimensions`, each with the pieces it was built from and the role SwiftJWW gave each
    (#77, #90), the values it cannot explain in `unexplainedDimensionValues`, and each layer group's
    scale in `layerGroupScales` (#67). A JWW declares millimetres (SwiftJWW's DXF text has
    `$INSUNITS` 4), so it has no `unitsNotDeclared` warning. Block references are expanded by
    default. With `Options(recoversDimensions: true)` (off by default; `dimensionNumbers` says how a
    comma is written) a DXF or DWG's loose dimension pieces are recovered by SwiftDXF's
    `rebuildingDimensions`, added as `.dimension`s, listed in `rebuiltDimensions` with
    `pieceIdentities` and the kind of each in `pieceKinds` (SwiftDXF's `Rebuilt.roles`, mapped one
    to one, #111; named as a JWW's are but not chosen by SwiftJWW's rules), and the scale they
    imply, with how many values support it and how many do not, is offered in `inferredScales`
    and `inferredScale` and not applied (#72); a JWW ignores it.
    Needs SwiftDXF 0.8.0 or later, SwiftJWW 2.3.0 or later and SwiftDWG 0.4.0 or later, with no
    minor cap on purpose (v2.5.0; each stays below its next major): a SwiftDXF or SwiftDWG minor
    that adds an enum case stops this package compiling on a fresh resolve until the case is
    placed, because the switches have no default.
    A PDF (#83) is read by [OCCTSwiftPDF](https://github.com/SecondMouseAU/OCCTSwiftPDF) (0.22.0 or
    later), one page at a time (`Options.pdfPage`, else the first page that is not empty; `source.page`
    and `source.pageCount`), in millimetres on the sheet and not at full size (a `scaleNotStated`
    warning, and `recoversDimensions` does nothing to it). A scanned page throws
    `LoadError.scannedPDF`; a page with images beside its drawing has a `mixedPage` warning, a file
    with more pages a `pagesNotRead` one. A file that cannot be opened throws `PDF.Error`, and
    `import OCCTSwiftIO` re-exports the `PDF` namespace. Each stroked entity has a line type in
    `drawing.entityLineTypes` (`Continuous`, or `PDF_` and the dash pattern in micrometres) with a
    record in `drawing.lineTypes`; no BRep edge carries one, and `edgeSources` names the entity
    of each (#143). A dashed line, circle, arc or whole ellipse drawn dash by dash, as short
    solid strokes, has the `PDF_` name of its measured pattern on every stroke
    (`Options.recoversPDFDashedLines`, on by default, the one switch for all four; OCCTSwiftPDF's
    `.marked`, so no entity is added, removed or moved; a stroke of no length that follows the
    row is part of it, OCCTSwiftPDF 0.8.0). `DrawingResult.recoveredDashedLines` lists each line,
    `DrawingResult.recoveredDashedArcs` each circle or arc (#153) and
    `DrawingResult.recoveredDashedEllipses` each whole ellipse (OCCTSwiftPDF 0.9.0) and
    `DrawingResult.recoveredDashedStrokes` each run that is marked and given no shape (dashes
    that pass for an arc of a circle and fit an ellipse better; OCCTSwiftPDF 0.11.0), which
    together say which line types were inferred: every entity whose line type the option
    changes is in exactly one of the four. The strokes of a dashed
    ellipse stay strokes, so no ellipse edge is built of one. A point a path repeats is no
    entity and cuts no spline or ellipse in two (0.9.0). Seven chords that fit a circle are an
    `.arc` (0.10.0; eight until then; from 0.10.1 a run of seven takes no chord a longer arc
    needs), and a run of lines that meets a curve at a repeated
    point has that vertex once. A circle drawn as one closed stroke of 15 chords or more on a
    coarse grid (0.04 to 0.09 mm) is one `.circle` where OCCTSwiftPDF's test of the whole turn
    passes it (0.12.0; until then such a stroke could be two or three arcs, one arc with a
    chord or two left over, or nothing but its chords, and a stroke the test refuses still
    is). A circle drawn as two strokes of chords on a coarse grid, each a half of it, is one
    `.circle` where the halves meet end to end on one circle and are stroked in one style
    (0.13.0; two arcs until then, and still so for halves that do not meet or differ in layer,
    colour or dash pattern). A whole turn of chords is a `.circle` where each vertex is within
    half a grid step of its place on a circle stepped round by one angle (0.14.0) and, from
    0.18.0, its chords are 3 grid steps or under (in longer chords it is a polygon and a
    `.polyline`, below): a true circle of one closed stroke, cut in equal steps of 3 grid
    steps or under, is no longer refused for a centre on a
    grid point or half a step from one, and fewer small ovals and rounded squares in coarse
    chords are read as a `.circle` (upstream's oval of 8 by 7.6 grid steps in 25 chords at 7
    of 40 placements where it was at 33); the others are their chords or the arcs of their
    pieces. A small circle in such chords that was not cut in equal steps, under ten grid
    steps of radius, is refused with them, so one that was a `.circle` can stop being one (OCCTSwiftPDF#105).
    Under 1.41 grid steps of circumference to a chord the question is not asked of such a
    shape, and it reads as before. A small circle drawn as one closed stroke of 7 to 14
    chords on a coarse grid is one `.circle` where it carries two marks of a printer driver's
    cut, its first vertex written twice and its chord on the fitted circle 1.5 to 3 grid
    steps, and each vertex is within half a grid step of its place on a circle stepped round
    by one angle, as above (0.15.0; a `.polyline` until then, and still one where the first vertex is written
    once), so entity counts and identities change on a drawing with such circles. Upstream
    read the first mark off one application, one driver and one family of sheets, which do
    not test it independently; another driver may not write it, a polygon, an oval or a
    rounded square in such chords that carries it can be read as a `.circle` (upstream's
    oval of 4.5 by 4.0 grid steps at 22 of 40 placements), and a regular polygon of 15 sides or more
    on a coarse grid is one with or without it where its sides are 3 grid steps or under
    (OCCTSwiftPDF#108). A circle drawn as one
    closed stroke of Bezier curves that the tolerances cut into arcs and a spline is one
    `.circle` and one closed circular edge where it passes upstream's test of the whole
    stroke: within the tolerance, or 3.5 times the noise of the coordinates where that is
    more, of one circle, once round it, and no second to sixth harmonic (0.17.0, upstream's
    `closedCurveCircles`, on by default; no option here). That is most often a small circle
    rounded to a coarse grid, and also a larger one whose stroke starts on a short curve, and
    a stroke in a file of finer numbers, where the tolerance alone decides. Entity kinds,
    counts and identities change on a drawing with such circles. The test leaves 6 to 66 per
    cent of upstream's hand-built true circles of 6 to 32 curves as arcs. A closed shape of
    curves close to a circle (a rounded square, a rounded hexagon or an obround, most of all
    under 3 grid steps of half-width, 6 across, on a coarse grid; on finer numbers one within
    the tolerance of a circle) can be read as a `.circle` too (OCCTSwiftPDF#125, open), and
    upstream's evidence is one writer and, for 406 of 422 circles, one symbol. A whole circle that a printer driver
    starts half a device unit from where its last curve ends is one `.circle` and one closed
    circular edge, where it was an `.arc` of 341 to 359.7 degrees and an open edge, on a page
    that shows a device grid (0.19.0, upstream's `gridGapCircles`, on by default; no option
    here): the kind and the counts by kind change, the index, identity, centre and radius
    stay. Upstream's evidence is one driver and one family of sheets, a real ring open by half
    a grid step or less and 20 degrees or less on such a page reads as a `.circle`, and one
    stray position off the grid turns the rule off for the page. The same driver's circle
    in a box of one device unit, whose start is a whole radius off it, is one `.circle` of
    half a unit (0.042 or 0.021 mm, under upstream's `minimumRadius` of 0.05 mm) and one
    closed circular edge, where it was an `.arc` and a `.spline`, or one `.spline`, and
    open edges (0.20.0, OCCTSwiftPDF#139, under the same option): at 300 to the inch two
    entities become one, so counts and later indices move. The shapes path has no least
    radius, and OCCT builds a closed, valid edge of it. A circle drawn as two half
    strokes that meet exactly, one with a `c` piece of one grid step at each end, is one
    `.circle` and one closed circular edge on such a page, where it was a `.spline` of
    0.021 mm and an `.arc` a step short of the turn, and two open edges (0.22.0,
    OCCTSwiftPDF#148, upstream's `bridgedCircles`, on by default; no option here): two
    entities become one, so counts, later indices and piece numbers move. From 0.22.0 the
    grid of a page whose y the file's three decimals split into two remainders a
    thousandth apart is found too (OCCTSwiftPDF#147, no option). A whole turn of chords on a
    coarse grid in chords of over 3 grid steps is a polygon, a `.polyline` and straight edges,
    where it was a `.circle` (0.18.0, OCCTSwiftPDF#108); a polygon in sides of 3 steps or
    under is still a `.circle`, and a true circle cut into longer chords is now a
    `.polyline`. `ShapeLoader` does not read PDF. The
    rules inside the loader are in [pdf-drawings](pdf-drawings.md).
  - `DXFLoader.loadContours(from:options:)`: planar faces with holes from a DXF drawing, as a
    `DXFContourResult` (faces, wires, SwiftDXF warnings and open chains). Needs SwiftDXF 0.3.0 or
    later, which owns chaining, nesting, units and curve fitting; this repo only builds OCCT
    geometry from its segments. An ellipse or a spline whose fit is found on a loop is an edge of
    the face as the curve it is, or the stretch of it the loop has (`DXFContourFace.trueCurves`), and one left as its fit is listed
    with a reason (`fittedCurves`); the rules are in
    [the ShapeLoader reference](../../docs/reference/ShapeLoader.md#faces-bounded-by-an-ellipse-or-a-spline).
    `DXFLoader.load(from:)` is the older compound-of-edges path.
  - `DWGLoader.readEntities(from:options:)`: DWG into the SwiftDXF entity model, read in process by
    [SwiftDWG](https://github.com/SecondMouseAU/SwiftDWG) (MIT; a Swift port of ACadSharp's DWG
    reader with the ODA specification). Each read records the source hash, DWG version and
    SwiftDWG's release (`Conversion.readerVersion`). No tool to install, any platform. Versions
    read, what throws `DWG.Error`, and SwiftDWG's limits are in
    [the DWGLoader reference](https://github.com/SecondMouseAU/OCCTSwiftIO/blob/main/docs/reference/DWGLoader.md).
    `import OCCTSwiftIO` re-exports SwiftDWG's `DWG` namespace, as it does SwiftDXF's `DXF`.
    `ShapeLoader` also loads a DWG (`CADFileFormat.dwg`) as one compound of edges, as it does a DXF.
    Block references are expanded on both, and `ShapeLoadResult.warnings` carries the same
    `DrawingWarning`s `DrawingLoader` gives, and a `.noEdges` warning for each type and layer of
    entity it read and made no edge of (text, dimensions, hatches, leaders, tolerance frames, solid
    fills, wipeouts, 3D faces), and `.degenerate` and `.notBuilt` warnings for geometry that made
    none (no size; OCCT would not build it), and a `.fitted` warning for geometry that is in the
    compound only as fitted lines and arcs (an ellipse or spline OCCT would not build as its own
    curve), and a `.tangentsNotUsed` warning for a spline of fit points whose stored end tangents
    were not used (#137; the rules are in `docs/reference/ShapeLoader.md`). An ellipse is an ellipse
    edge and a spline a B-spline edge; use `DrawingLoader` for the entities.
  - `DirectoryWatcher`: kqueue-backed file/directory create/modify notifications, on macOS and iOS
    (`#if canImport(Darwin)`, #98; compiled for iOS, not run there; see
    [platforms](../references/platforms.md)). Ignores dotfile writes; starts cleanly on a
    not-yet-existing path.

> For body-producing loaders (CPU mesh + interleaved vertex buffer + face/edge/vertex pick data),
> downstream consumers use [OCCTSwiftTools](https://github.com/SecondMouseAU/OCCTSwiftTools), which
> wraps this package with the bridge layer.
