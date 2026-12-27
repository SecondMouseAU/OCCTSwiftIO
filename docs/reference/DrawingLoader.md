---
title: DrawingLoader
parent: API Reference
---

# DrawingLoader

One entry point for 2D drawing import. It reads a DXF, a DWG, a JWW or a page of a vector PDF and
returns one `DrawingResult`, so a consumer neither picks a reader nor branches on the file
extension.

## `DrawingLoader.read(from:options:)`

```swift
public static func read(from url: URL, options: Options = .init()) throws -> DrawingResult
```

- **Parameters:** `url`, the file. `options`, see below.
- **Returns:** a `DrawingResult`.
- **Throws:** `DrawingLoader.LoadError`: `.unrecognizedFormat` when the file is none of the four,
  `.scannedPDF` for a PDF page that is a scanned or bitmap image and `.pageNotFound` for a PDF page
  that is not there (see [PDF](#pdf)); `DWG.Error` for a DWG that cannot be read
  (`.unsupportedVersion`, `.truncated`, `.invalid`, and `.notADWG` for a file named `.dwg` whose
  bytes are not one); `PDF.Error.cannotOpen` for a PDF that cannot be opened; the reader's own error
  for a DXF or a JWW. A case is added to `LoadError` in a minor release, so switch over it with a
  `default`. SwiftDWG runs in this process; a corrupt DWG is meant to end in `DWG.Error` and not to
  trap or hang, which is checked by sampling and not proved (see [DWGLoader](DWGLoader.md)).

The format is told from the file's bytes (`DrawingFormat.sniff`): JWW, then a DWG (`AC` and four
digits, whatever the release), then a PDF (`%PDF-` and a version digit at the start), then a DXF.
The file extension is consulted when the bytes say nothing, so a DXF named `.dwg` is read as a DXF.
A PDF header further into the first 1024 bytes, which PDF readers accept, is a PDF too, unless the
file passes for a DXF and is not named `.pdf`. DXF is read by
SwiftDXF, DWG by [SwiftDWG](https://github.com/SecondMouseAU/SwiftDWG) (see
[DWGLoader](DWGLoader.md)), JWW by SwiftJWW and passed through its DXF writer, at full size and with
the dimensions it rebuilds (see [JWW](#jww) below), and PDF by
[OCCTSwiftPDF](https://github.com/SecondMouseAU/OCCTSwiftPDF), one page at the size of the sheet
(see [PDF](#pdf) below). A DXF and a DWG are read as they are stored, at the size they were drawn
at; with `recoversDimensions` the dimensions they keep as loose pieces are recovered too (see
[Dimensions recovered from a DXF or a DWG](#dimensions-recovered-from-a-dxf-or-a-dwg)).

## `DrawingLoader.Options`

| Option | Default | Meaning |
|---|---|---|
| `expandBlocks` | `true` | Flatten block references into the entities, hatches and leaders. Each expanded entity's identity records the references it came through. A PDF has no blocks: its Form XObjects are always flattened, and recorded in `via` too. |
| `skipPaperSpace` | `false` | Leave paper-space entities out, as a model-space read does. A PDF has no paper space and ignores it. |
| `recoversDimensions` | `false` | Recover the dimensions a DXF or a DWG keeps as loose pieces, and the scale they imply ([#72](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/72)). Off by default because it is an inference. It also adds time: 1.02 to 2.01 times the read on 14 real DWGs where it recovered nothing (at most 62 ms more), 2.13 times on a DXF that SwiftJWW wrote from the 2120 (not Jw_cad's export) where it recovered 29 dimensions, and more on hand-made drawings of thousands (see [What it costs](#what-it-costs)). A JWW and a PDF ignore it. See [Dimensions recovered from a DXF or a DWG](#dimensions-recovered-from-a-dxf-or-a-dwg). |
| `dimensionNumbers` | `nil` | How the drawing writes numbers, which the recovery needs to read a comma in a value: `.commaSeparatesThousands` (Jw_cad: `10,439` is 10439), `.commaIsDecimalMark` (`0,125` is 0.125) or `.plain`. `nil` lets the geometry choose. Used only with `recoversDimensions`. |
| `pdfPage` | `nil` | The page of a PDF to read, from 1. `nil` reads the first page that is not empty ([which page](#which-page)). The other formats ignore it. |
| `recoversPDFDashedLines` | `true` | Give a dashed line, circle, arc or whole ellipse that a PDF draws dash by dash, as short solid strokes, the line type of its pattern on every stroke, and list it in `recoveredDashedLines` (a line), `recoveredDashedArcs` (a circle or an arc) or `recoveredDashedEllipses` (a whole ellipse). A run of dashes that is marked and given no shape is listed in `recoveredDashedStrokes`. No entity is added, removed or moved. It is an inference with measured false positives; `false` gives the line types as the file has them ([Dashed lines drawn as strokes](#dashed-lines-drawn-as-strokes)). The other formats ignore it. |

## `DrawingResult`

```swift
public struct DrawingResult: Sendable {
    public var drawing: DXF.Drawing       // identities[i] identifies entities[i]
    public var source: DrawingSource
    public var warnings: [DrawingWarning]
    public var rebuiltDimensions: [RebuiltDimension]                    // a JWW's, or a DXF/DWG's recovered
    public var unexplainedDimensionValues: [UnexplainedDimensionValue]  // likewise
    public var layerGroupScales: [LayerGroupScale]                      // JWW only
    public var inferredScales: [DXF.DimensionRebuild.ScaleEstimate]    // DXF/DWG with recoversDimensions only
    public var inferredScale: Double?                                  // the one scale, when the groups agree
    public var recoveredDashedLines: [PDF.DashedLine]                  // PDF only: dashed lines drawn as strokes
    public var recoveredDashedArcs: [PDF.DashedArc]                    // PDF only: dashed circles and arcs, likewise
    public var recoveredDashedEllipses: [PDF.DashedEllipse]            // PDF only: whole dashed ellipses, likewise
    public var recoveredDashedStrokes: [PDF.DashedStrokes]             // PDF only: runs of dashes with a line type and no shape
}
```

For a DXF and a DWG read with the default options, and for a PDF, the five before the last four
are empty (`inferredScale` is `nil`), and `layerGroupScales` is empty for all three: only a JWW
states its scales. `recoveredDashedLines`, `recoveredDashedArcs`, `recoveredDashedEllipses` and
`recoveredDashedStrokes` are a PDF's alone
([Dashed lines drawn as strokes](#dashed-lines-drawn-as-strokes)). The initialiser takes the
last nine as defaulted parameters.

```swift
extension DrawingResult {
    public struct RebuiltDimension: Sendable, Equatable {
        public var identity: DXF.Identity     // of the .dimension entity in drawing
        public var pieces: [Piece]            // a JWW's: the loose elements it was built from, in file order
        public var pieceIdentities: [DXF.Identity]  // a DXF's or DWG's: the entities it was built from
        public var pieceKinds: [Piece.Kind]   // a DXF's or DWG's: what each of pieceIdentities is, index aligned (v2.4.0)
        public init(
            identity: DXF.Identity, pieces: [Piece] = [], pieceIdentities: [DXF.Identity] = [],
            pieceKinds: [Piece.Kind] = [])

        public struct Piece: Sendable, Equatable {
            // A case is added in a minor release: switch over it with a `default`.
            public enum Kind: String, Sendable, Equatable {
                case valueText, valueTextCopy, arrowPoint, dimensionLine, extensionLine
                case circle                   // v2.4.0; a DXF's or DWG's only: the circle or arc of a diameter or radius
            }
            public var kind: Kind
            public var points: [DXF.Point]    // at full size: a line's two ends, else one point
            public var layer: String          // "0-E"
            public var elementIndex: Int      // into the JWW file's top-level elements
            public init(kind: Kind, points: [DXF.Point], layer: String, elementIndex: Int)
        }
    }
    public struct UnexplainedDimensionValue: Sendable, Equatable {
        public var text: String               // as written: "1,930", "R5"
        public var position: DXF.Point        // at full size for a JWW, as drawn for a DXF or DWG
        public var layer: String              // "0-E"
        public init(text: String, position: DXF.Point, layer: String)
    }
    public struct LayerGroupScale: Sendable, Equatable {
        public var group: Int                 // 0 to 15
        public var scale: Double              // the factor applied: 80 for 1:80, 1 when none is stated
        public var layerNamePrefix: String    // "0-" for group 0
        public init(group: Int, scale: Double)
    }
}
```

`DrawingSource` records the file's `fileName`, its `sha256` (empty where CryptoKit is unavailable),
its `format` (`.dxf`, `.dwg`, `.jww`, `.pdf`) and the format's own `version`: `$ACADVER` for a DXF
and the version code for a DWG (both like `AC1032`), the file version for a JWW (`700`), the
header's version for a PDF (`1.7`). For a JWW that is the JWW's own version, not the `$ACADVER` of
the DXF text it is read through: `drawing.version` is the release SwiftJWW declares there (`AC1021`),
and `source.version` is the one to record. For a PDF
`drawing.version` is only the word `PDF`. A PDF also has `page`, the page that was read, and
`pageCount`; both are `nil` for the other formats. A case is added to `DrawingFormat` in a minor
release, so switch over it with a `default`.

`readerVersion` is the release of the library that read the file, where that library states one
([#54](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/54)). Two releases of a reader can read
one file differently, so keep it with anything made from the drawing.

| Format | Read by | `source.readerVersion` |
|---|---|---|
| DWG | SwiftDWG, whose output SwiftDXF parses | SwiftDWG's `DWG.readerVersion`, such as `0.3.0` |
| DXF | SwiftDXF | `nil`: SwiftDXF has no version constant |
| JWW | SwiftJWW, whose DXF text SwiftDXF parses | `nil`: neither has one |
| PDF | OCCTSwiftPDF | `nil`: it has none |

It is the format that was read, told from the bytes, that counts and not the file's name: a DXF
named `.dwg` has `nil`. It records one library, not everything that shapes a result: the release of
SwiftDXF behind a DWG or a JWW is not recorded, nor is this package's. `DrawingSource` is
`Equatable` and compares it, and its `init` takes `page`, `pageCount` and `readerVersion` as
defaulted parameters. `DWGLoader.Conversion` says the same of a DWG
([DWGLoader](DWGLoader.md#dwgloaderconversion)).

## JWW

A JWW is drawn on a sheet: each of its 16 layer groups has a scale, such as 1:80, and its lengths
are drawn at that scale. SwiftJWW's DXF writer is asked for full size and for the dimensions it can
rebuild (`DXFWriter.Options(fullSize: true, recoversDimensions: true)`), so:

- **The drawing is at full size.** Each element is multiplied by the scale of its own layer group.
  `layerGroupScales` lists each group that holds a top-level element, with the scale applied (80
  for 1:80). A group that states no usable scale is read at drawn size: its scale is listed as 1
  and it has a `scaleNotStated` warning. When the groups in use have different scales, each is at
  its own full size, so they no longer sit relative to each other as on the sheet; that is a
  `mixedScales` warning.
- **Layers are named `<group>-<layer>`** in hexadecimal, as Jw_cad names them in its own DXF and DWG
  export: layer 14 of group 0 is `0-E`. `LayerGroupScale.layerNamePrefix` gives a group's prefix
  (`0-`).
- **Dimensions kept as loose pieces are rebuilt.** Many Jw_cad drawings keep a dimension as a
  dimension line, extension lines, two arrow points and a value text, marked with Jw_cad's dimension
  flags, not as one dimension record. SwiftJWW pairs each value with the two arrow points whose
  distance, at the group's scale, gives it, and the pair comes back as one rotated linear
  `.dimension`, its pieces in the block it names. That is an inference, so `rebuiltDimensions`
  lists the identity of each such entity: a `.dimension` not listed there was stored in the file.
- **Each rebuilt dimension lists its pieces**
  ([#77](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/77); a DXF's or a DWG's are in
  `pieceIdentities` and `pieceKinds`, [below](#dimensions-recovered-from-a-dxf-or-a-dwg)), so a
  consumer can check what was paired without the `JWW.Drawing`. A piece has a `kind`: the `valueText`, a `valueTextCopy` (the
  same value stored again at the same place), the two `arrowPoint`s it measures between, a
  `dimensionLine` (a line parallel to the dimension, which can run past the arrow points) or an
  `extensionLine` (a line at an angle to the dimension, which ends on an arrow point). Each has its
  `points` at full size (both ends of a line, the one point of an arrow point, the insertion point
  of a text), the `layer` the writer names (`0-E`) and its `elementIndex` among the JWW file's
  top-level elements. The elements and the role of each, which is its `kind`, come from SwiftJWW's
  writer report (`recoveredDimensionPieces`,
  [SwiftJWW#22](https://github.com/SecondMouseAU/SwiftJWW/issues/22) and
  [#35](https://github.com/SecondMouseAU/SwiftJWW/issues/35)), so a line is a dimension line or an
  extension line as SwiftJWW's recovery decided it, and this package works out no role itself. A
  piece can belong to more than one dimension, and is listed under each: a chain of dimensions
  shares one dimension line, and neighbours share an arrow point and an extension line. The
  points are worked out from the JWW, not read back from the DXF text, so they can differ from the
  drawing's coordinates in the seventh decimal place. The `.dimension`'s measured points
  (`defPoint2` and `defPoint3`) can be the far ends of its extension lines rather than its arrow
  points, so compare arrow points with the `arrowPoint` pieces, not with those. On the JNR 2120 the
  29 rebuilt dimensions list 174 pieces (29 value texts, one copy, 58 arrow points, 30 dimension
  lines and 56 extension lines), which are the 125 elements on layer `0-E`.
- **Values that are not dimensions stay text.** A radius, diameter or angle value, a value in another
  unit, or a value with no arrow points at the stated distance is kept as a loose text and listed in
  `unexplainedDimensionValues` (the text as written, its position at full size and its layer), with
  an `unexplainedDimensionValue` warning for each value. A JWW's warnings are not folded as a DXF's
  or a DWG's recovered ones are ([below](#dimensions-recovered-from-a-dxf-or-a-dwg)).
- **Stored dimension records.** A drawing made with Jw_cad's dimension command stores each
  dimension as one record. In a file of version 4.20 or later the record has its measured points
  and comes back as a `.dimension`, not listed as rebuilt, with no edges on the shapes path. In an
  older file it has none, so SwiftJWW writes its line and value as a loose line and text; its value
  is listed in `unexplainedDimensionValues` with a warning, as above.

Limits: SwiftJWW rebuilds dimensions from top-level elements only, so loose dimension pieces inside
a block stay pieces, with no warning, and an older dimension record inside a block is not listed.
A solid fill is skipped by SwiftJWW and reported as `skippedEntities` of type `SOLID`, with no
layer ([#81](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/81)). A fill inside a block is
counted as `unreadable` counts: once for each reference that places the block when blocks are
expanded (SwiftJWW's `BlockExpansion.solidCount`), and once in its block definition when they are
not (`Drawing.skippedSolidCount`,
[SwiftJWW#24](https://github.com/SecondMouseAU/SwiftJWW/issues/24)), when the message says how
many are in block definitions. The members of an expanded
block keep their own layer names but are scaled by the layer group of the reference that places
them, so `layerNamePrefix` gives a member's scale only when both are in the same group. A JWW
is read in millimetres, which Jw_cad draws in: SwiftJWW's DXF text declares `$INSUNITS` 4
([SwiftJWW#34](https://github.com/SecondMouseAU/SwiftJWW/issues/34)), so `drawing.insUnits` is 4
and there is no `unitsNotDeclared` warning, and SwiftDXF's contour step takes the unit from the
drawing and does not assume it. The coordinates are millimetres at full size for a layer group
that states a scale; for a group with a `scaleNotStated` warning they are millimetres on the sheet,
at drawn size.
Before SwiftJWW 2.0.0 the DXF text declared none.

## PDF

A vector PDF is read by [OCCTSwiftPDF](https://github.com/SecondMouseAU/OCCTSwiftPDF), on Apple's
CoreGraphics and PDFKit ([#83](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/83)). A read
gives **one page**.

```swift
let result = try DrawingLoader.read(from: url)                              // the first page with content
let third = try DrawingLoader.read(from: url, options: .init(pdfPage: 3))   // a chosen page
result.source.page          // 1
result.source.pageCount     // how many the file has
```

### Which page

`Options.pdfPage` when it is set. Otherwise the first page that OCCTSwiftPDF does not call empty
(`PDF.Page.kind`: nothing drawn, and images over under a quarter of it), else the first page with an
image, else page 1. A page with only a small picture is empty by that rule, so a cover with a logo
and no linework is passed over. When the file has more than one page there is a `pagesNotRead`
warning, `count` the pages not read. A number that is no page of the file throws
`LoadError.pageNotFound`.

Asking for page N reads that page alone: one read of the file gives the page and the page count,
and no other page is interpreted. Without `pdfPage` the search reads the first 1 page, then 2, 4
and so on until one is not empty.

### The size is the sheet's

The drawing is in **millimetres on the upright sheet** (`drawing.insUnits` is 4): the lower left
corner of the crop box is the origin and the page's `/Rotate` is applied. It is **not at full
size**: a part drawn at 1:50 comes in at one fiftieth. No scale is read from a PDF or inferred, and
`recoversDimensions` does nothing to one, so every PDF read has a `scaleNotStated` warning.

### What comes out

- A stroked path is `.line` and `.polyline` entities for its straight runs and a degree-3 `.spline`
  for each Bezier curve, except where a run of curves, or of short lines, is recognised as one
  curve. **A PDF has no circle, ellipse or spline**: a circle is drawn as four Bezier curves (or
  as chords), and `DrawingLoader` reads the page with OCCTSwiftPDF's `fittedDrawing()` and its
  default fitting (0.22.0 or later), which puts in place of the run it fits to within its
  tolerances a `.circle` or an `.arc`, an `.ellipse` for an ellipse or an elliptical arc, one
  `.spline` for a chain of smooth Bezier curves, and one `.spline` for a flattened curve that no
  conic fits. That entity's identity locator ends in `:FITTED`, so a caller can tell a curve the
  page drew from one recovered; a `.spline` with no such tag is one Bezier curve of the page. The
  fitting is OCCTSwiftPDF's to change (its options are not exposed here, but for
  `recoversPDFDashedLines`). `ShapeLoader` has no
  PDF, so a PDF's curves reach OCCT only through the entities, which `DXFLoader`'s shapes path
  builds as circle, ellipse and B-spline edges.
- **A point a path repeats is no entity (OCCTSwiftPDF 0.9.0).** A `lineto` to where the pen
  already is, in a subpath that draws more, was a `.line` of no length on 0.8.0, and one
  between two curves cut their spline or ellipse in two. It is now no entity, takes no piece
  number in the identities (later pieces of that path are numbered one lower than on 0.8.0), is
  one sample of a fit and not two, and a chain of curves or an ellipse runs through it. A
  stroke of no length that is a path of its own (a move and a line to one point, and nothing
  more) is still a `.line` of no length
  ([below](#dashed-lines-drawn-as-strokes)). This is so with `recoversPDFDashedLines` on and
  off.
- **An arc drawn as chords has seven or more (OCCTSwiftPDF 0.10.0).** A run of seven chords
  that fits a circle is an `.arc`, and one arc edge on the shapes path; on 0.9.0 the least was
  eight, and seven chords were a `.polyline` and seven straight edges. Six chords are still a
  polyline. The number is OCCTSwiftPDF's `PDF.ArcFitting.minimumLineSegments`, which is not
  set or exposed here: a caller who needs the search of 0.9.0 reads the page with OCCTSwiftPDF
  and `minimumLineSegments: 8`. **A run of seven takes no chord that a longer arc needs
  (OCCTSwiftPDF 0.10.1).** On 0.10.0, on three of the 326 sheets upstream compares
  with a DXF, 27 arcs of 8 to 17 chords that 0.9.0 fitted whole were a shorter arc of another
  radius with the chords it left as a polyline beside it (15 of them), or one to three arcs
  on other circles (12)
  ([OCCTSwiftPDF#78](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/78)). From 0.10.1
  the arcs of eight chords or more are found first, and a run of seven only in the chords none
  of them took, so those 27 are the longer arc again (`DrawingLoaderPDFLongerArcTests` holds
  two such strokes, and fails on 0.10.0). Upstream measured about 16% more processor time for
  a sheet of the one writer affected and no change for other sheets; it was not timed here.
  **It has limits, which are open upstream and were not measured here.** (The circle
  of about 30 chords that those arcs are pieces of, which 0.10.1 and 0.11.0 read as two or
  three arcs, is the next point.) A quarter
  circle of seven chords cut at equal angles and rounded to a grid can be read as the wrong
  circle (68 degrees at 0.77 mm for 90 degrees at 0.59 mm in upstream's case,
  [#76](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/76)); and the search for arcs
  of eight chords or more can rule out a longer run from a first eight that do not fit
  ([#74](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/74)). The 4,005 arcs of seven
  chords that 0.10.0 added over all 326 sheets are all from one writer, and 0.10.1 has
  3,983 (23 gone, one new).
- **A circle drawn as one closed stroke of chords is one circle (OCCTSwiftPDF 0.12.0).**
  A stroke of chords alone that ends where it starts, on a grid of 0.04 to 0.09 mm (a 300 dpi
  driver rounds to 0.085 mm), is put whole to OCCTSwiftPDF's calibrated test. It is one
  `.circle`, tagged `FITTED`, and one closed circular edge on the shapes path, where it has 15
  chords or more and the whole turn is asked what a circle's would answer. On 0.12.0 and
  0.13.0 that was three statistics: harmonics 2 to 4 of the radial residual, the residual
  sum, and how evenly the turn is cut. From 0.14.0 it is one question, whether each vertex is
  where a circle cut in equal steps would be rounded to (the 0.14.0 point below). Up to
  0.11.0 such a stroke was
  two or three `.arc`s, one with a chord or two left over, or nothing but its chords (a
  `.polyline`), because the search cut the stroke before the test saw the whole of it
  ([OCCTSwiftPDF#80](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/80)): under ten
  grid steps of radius the search could not read it whole at all, and above that it could
  start at the wrong chord. So it is not small circles alone that change. A stroke the
  rule refuses is read exactly as before. No option is set or exposed for it here, and a
  caller who reads the page with OCCTSwiftPDF and `minimumLineSegments: 8` gets these circles
  too. `DrawingLoaderPDFClosedChordCircleTests` holds two such circles of thirty chords and a
  small square with rounded corners that must not be one, and its circle tests fail on 0.11.0.
  **Measured by OCCTSwiftPDF, not here:** of the 326 sheets it compares with a DXF three
  change, all of one writer (Acrobat PDFWriter) and one family of drawings, with 64 new
  circles of 15 to 224 chords and 4.5 to 71 grid steps of radius (0.38 to 6.0 mm). 39 of
  them replace 69 arcs and 25 had no arc at all; 63 of the 64 match a circle of the DXF, with
  a median radius error of 0.003 mm against 0.026 mm for the arcs they replace. Of rounded
  squares, a sharp square and rounded triangles of 15 chords or more, at 40 placements each
  on the grid, the new rule takes none. The test's older search, which 0.12.0 did not
  change, read the larger rounded squares as circles on 0.12.0, as 0.11.0 did: half-side 8
  grid steps at 31 of 40 placements and half-side 10 at 30 of 40 (#89, below). Those two
  figures are upstream's for 0.12.0. For 0.14.0 it gives a square of half-side 8 in 36
  chords at 0 placements of 40 and in 41 to 44 chords at 30; it does not give half-side 10
  again, and none of these was measured here. **Its limits are upstream's and open there, but for the first.** On 0.12.0 and 0.13.0 a true circle
  centred on a grid point, or half a step from one, was refused up to 4 times in 10 and read
  as before, and for a centre anywhere 1 to 3 times in 100
  ([#94](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/94), closed in 0.14.0: the
  point for it below). A closed circle of 7 to
  14 chords stayed unread up to 0.14.0
  ([#90](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/90), closed in 0.15.0 for a stroke
  that carries a driver's marks: the point for it below). A hexagon rounded to
  within 0.13 of a grid step of a circle passed for one on 0.12.0: the grid cannot tell them
  apart (upstream's notes for 0.14.0 do not say whether it still does, and it was not tried
  here). (A
  circle drawn as two half-circle strokes, which 0.12.0 did not join, is the next point.)
  The older search of
  the test still reads some larger rounded shapes as circles
  ([#89](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/89); fewer from 0.14.0, the
  point for it below), and the search over open runs is unchanged (#74, above).
- **A circle drawn as two half-circle strokes of chords is one circle (OCCTSwiftPDF 0.13.0).**
  A driver's circle drawn as two strokes of line chords on a coarse grid, each a half of it,
  is one `.circle`, tagged `FITTED`, and one closed circular edge on the shapes path. Up to
  0.12.1 it was two `.arc`s and two open arc edges: the search finds each half a chord short,
  takes the long chord at its end back in without asking the step ratio again, and the join
  of the two then asked the ratio of every chord and refused
  ([OCCTSwiftPDF#88](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/88), closed). From
  0.13.0 the join asks first what it asked before, and where that fails asks the ratio of the
  chords the halves were asked it of. So a run that 0.12.1 joined is still joined, and the
  change can only let through a join that was refused. **Entity counts change on such a
  drawing**: `drawing.entities` holds one circle where it held two arcs, every later index
  moves down by one, and the `:FITTED` identities on those strokes change, so an index or an
  identity kept from a read on 0.12.1 does not name the same entity. **The join's other
  conditions are as they were, and all of them must hold** (upstream's `ArcJoining`). The
  strokes have one style: the same layer, colour and dash pattern, so a red half and a black
  half stay two arcs. One arc ends where the other starts and their circles agree in centre
  and radius, each within twice the fitting tolerance. Each arc has one such neighbour at
  that end and no more; with two, neither is followed. One circle fits every point of the
  run within the tolerance, the run goes one way and no further than once round, and no
  chord turns more than the greatest step allowed. Only then is the step ratio asked, and
  that question is what 0.13.0 changed: where the ratio of all the chords is over its limit
  and at least one of the arcs took a chord in at an end, the ratio of the other chords must
  be within the limit of those. It is not for half circles alone: two shorter arcs of chords
  that pass all of this are one longer `.arc` where they were two. Arcs that took no chord
  in and arcs with Bezier curves are joined or left exactly as before. No option is set or
  exposed for it here, and upstream adds none.
  `DrawingLoaderPDFHalfCircleTests` holds the two strokes of such a circle, 29 chords each on
  the grid of a 600 dpi driver, in five orders and directions, and its circle tests fail on
  0.12.1. Two negatives pass on both versions: the same two strokes moved ten grid steps
  apart (refused as no neighbours, before the step ratio is asked) and the same two where
  they are with one stroked in red (never put to the join together) each stay two arcs.
  **Measured by OCCTSwiftPDF, not here:** of the 326 sheets it compares with a DXF 16 change,
  with 23 circles in place of 46 arcs, and all 23 pair with a circle of the DXF (22 within
  0.05 mm of its radius); on one of those sheets two arcs of 89 degrees of one circle become
  one arc of 180 degrees. The other 310 sheets read the same. **Its limits are upstream's.**
  The join rests on one writer (Acrobat PDFWriter) and one family of sheets, and 21 of the
  23 circles are the same symbol of 58 chords. The limit on the step ratio is fragile near
  a chord of 2.4 grid steps
  ([#97](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/97)). An arc or circle joined
  this way can in turn be what a short run of chords is joined to, which upstream did not
  see on its sheets.
- **A whole turn of chords is a circle where its vertices are those of a circle a driver cut
  (OCCTSwiftPDF 0.14.0), and from 0.18.0 only in chords of 3 grid steps or under.** A turn
  in longer chords passes the question below and is a polygon all the same, a `.polyline`
  (the item of 0.18.0 further down). The closed stroke of the 0.12.0 point above is asked one
  question in place of the three statistics: whether some circle, stepped round by one angle
  from some first angle, has a place within half a grid step, in x and in y, of each vertex
  in turn. That is what a driver's rounding leaves of a circle it stepped round. It is a
  bound and not a statistic, so it holds wherever the centre is on the grid, and upstream
  tunes no threshold for it. Two things change in what is read.
  **A true circle cut in equal steps is no longer refused for where its centre falls** (from 0.18.0 one in chords of over 3 grid steps is refused for their length). The three statistics
  take the errors of rounding as independent; round a circle centred on a grid point, or
  half a step from one, they repeat with the grid's symmetry, and 0.12.0 and 0.13.0 refused
  such a circle up to 4 times in 10
  ([OCCTSwiftPDF#94](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/94), closed). It
  was then two or three `.arc`s, arcs with polylines between them, or one polyline of its
  chords; it is one `.circle`, tagged `FITTED`, and one closed circular edge on the shapes
  path. So is a circle stepped by an angle that does not divide the turn, whose last chord
  is shorter than the others.
  **Fewer small ovals and rounded squares are read as circles.** A run of chords that
  upstream's older search finds going all the way round is asked the same question where
  its circle has 1.41 grid steps or more of circumference to a chord
  ([OCCTSwiftPDF#89](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/89), open). A
  closed oval, or a square or hexagon with rounded corners, that lies within the rounding
  of a circle and that 0.13.0 read as one `.circle` is then, at most placements on the grid
  and not at all, its chords (a `.polyline`), or the arcs the read finds of its pieces with
  polylines between them, and on the shapes path straight edges and open arc edges.
  Upstream's oval of 8 by 7.6 grid steps in 25 chords was a `CIRCLE` at 33 of 40 placements
  and is one at 7. **The change is not one way**: in a probe here that was not kept, one
  placement of that oval of 40 tried was a polyline on 0.13.0 and is a `.circle` on 0.14.0.
  **A small circle that was not cut in equal steps can stop being a `.circle`.** The
  question asks for one angle of step, so it cannot tell such a circle from an oval.
  Upstream's README says a circle in chords of 1.41 grid steps or more that was not cut in
  equal steps, where its radius is under ten grid steps, is no longer a `CIRCLE`: where
  0.13.0 read it as one `.circle`, 0.14.0 gives its chords or the arcs of its pieces. In a
  probe here that was not kept, of 480 hand-built true circles of 7 to 9 grid steps of radius
  in 22 to 28 chords, the step varied by 20 to 40 per cent round the turn, 242 were one
  `.circle` on 0.13.0 and 4 are on 0.14.0. It is a known cost, reported upstream as
  [OCCTSwiftPDF#105](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/105), and
  no test here holds it, since upstream may reverse it.
  **Entity counts change on such a drawing, either
  way**, with every later index and the `:FITTED` identities on those strokes, so an index
  or an identity kept from a read on 0.13.0 does not name the same entity there. No option
  is set or exposed for it here, and upstream adds none.
  `DrawingLoaderPDFWholeTurnTests` holds three circles of 20 to 30 chords cut in equal
  steps, two centred on a grid point and one half a step from one, each one `.circle` and
  one closed circular edge, and an oval of 8 by 7.6 grid steps in 25 chords at three
  placements. Of the oval it asserts that no `.circle` is read, that every vertex is within
  a step of what was read, and that the shapes path builds no closed edge, and not how the
  stroke is split. All nine cases fail on 0.13.0, where the circles are three arcs or a
  polyline and the oval is a `.circle`.
  **Measured by OCCTSwiftPDF, not here.** On hand-built circles, refusals go from up to
  39.75 per cent to 0 of 9,600. On hand-built strokes at 40 placements each, read as a
  `CIRCLE`: an oval of 8 by 7.6 grid steps in 25 chords at 7 where it was at 33, an oval of
  6 by 5.4 in 20 chords at 2 where it was at 17, and a rounded square of half-side 8 in 36
  chords at 0 where it was at 6. Of the 326 sheets it compares with a DXF one entity
  differs from 0.13.0: an `ARC` of 358.7 degrees, which the DXF does not have, is a `CIRCLE`
  of all its 557 chords. Upstream found the cost of reading those sheets unchanged; it was
  not timed here.
  **Its limits are upstream's.** Under 1.41 grid steps of circumference to a chord the
  question is not asked of a run of the search, because rounding can put two places of a
  finer cut on one vertex, so a finely cut oval or rounded shape reads as on 0.13.0: the
  oval of 8 by 7.6 in 36 chords is still a `CIRCLE` at 31 placements of 40, and #89 stays
  open for that. In coarser chords the oval is still a `CIRCLE` where its rounded vertices
  are those of a circle (the 7 placements of 40 above); read here, the oval in 25 chords at
  one further placement, and in 36 chords there, was one `.circle` on 0.13.0 and on 0.14.0
  alike, which no test holds, since it is a limit and not a promise. Every figure for ovals and rounded squares is from hand-built strokes,
  since upstream's paired drawings hold no such shape. What the question costs a real
  circle that was not cut in equal steps is not known: under ten grid steps of radius, in
  chords of 1.41 grid steps or more, such a circle is refused, and where 0.13.0 read it as a
  `.circle` that is a circle lost (above, and
  [#105](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/105)); upstream has no count
  of them. The cut in equal steps is read off three sheets of one writer. The circles the
  tolerances find, of ten grid steps of radius and more, are not asked, and read large
  ovals as circles
  ([#102](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/102)).
- **A closed stroke of 7 to 14 chords is a circle where it is a turn a driver cut
  (OCCTSwiftPDF 0.15.0).** Up to 0.14.0 a closed stroke was asked the question of the point
  above only where its mean step was 24 degrees or less, so a small circle of fewer than 15
  chords stayed a `.polyline` ([#90](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/90)). That question cannot tell a circle from a
  regular polygon, whose vertices are those of a circle stepped by one angle. So a stroke of
  7 to 14 chords is asked it only where two marks of a driver's cut are present: its first
  vertex is written twice (`m P`, then `l P` to the same point), and its chord on the fitted
  circle is 1.5 to 3 grid steps (upstream's `gridMinimumChord` and `gridMaximumChord`, left
  at their defaults here). Where it then passes that question it is one `.circle`, tagged `FITTED`, and one closed
  circular edge on the shapes path. The same chords with the first vertex written once stay
  a `.polyline`, and so does a regular polygon of 7 to 14 sides as a CAD draws it, at any
  size. **Entity counts and identities change on a drawing with such circles**: a circle
  stands where a polyline stood, with a `:FITTED` identity, and on the shapes path one edge
  where 7 to 14 did, so an identity or an edge index kept from a read on 0.14.0 does not
  name the same thing there. A caller that reads small closed polylines for symbols sees
  circles there. No option is set or exposed for it here, and upstream adds none.
  `DrawingLoaderPDFFewChordCircleTests` holds six such strokes of 7 to 14 chords, each one
  `.circle` and one closed circular edge (a `.polyline` and straight edges on 0.14.0, where
  those twelve cases fail), and a negative that passes on both versions: an octagon as a
  CAD draws it at the size of a symbol is no `.circle`. No test holds the same chords with
  the first vertex written once, which is a limit of upstream's (below). It also asserts that the page content has the first vertex
  twice where it is meant to.
  **Measured by OCCTSwiftPDF, not here.** On the 326 sheets it compares with a DXF there are
  360 more circles, on three sheets, of 0.175 to 0.375 mm, each paired with a `CIRCLE` of
  the reference (radius error 0.007 mm at the median, 0.023 at worst); fits go from 261,699
  to 262,059, and no fit is gone or changed. Upstream found the cost of the read unchanged;
  it was not timed here.
  **Its limits are upstream's.** The doubled first vertex was found by looking for what set
  those 360 circles apart from 15 strokes of one symbol that the reference draws as an arc,
  so the paired sheets do not test it independently: one application, one driver (Acrobat
  PDFWriter), one family of sheets. Another driver may not write it, and its small circles
  then stay chords as before. A polygon, an oval or a rounded square inside the band of
  chords that carries the mark can be read as a `.circle`: upstream's README lists
  a rounded square of 2.5 to 4 grid steps of half-side, and hand-built at 40 placements each, an octagon of 2.6 grid
  steps of radius at 40 of 40 and an oval of 4.5 by 4.0 grid steps at 22 of 40, the largest
  such shape being 13.5 grid steps across (1.14 mm at 300 dpi). A regular polygon of 15
  sides or more on a coarse grid is read as a `.circle` with the mark or without it where
  its sides are 3 grid steps or under; in longer sides it was one up to 0.17.1 and is a
  `.polyline` from 0.18.0 ([#108](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/108), below). No test here holds either, since a later upstream release may
  change it. Still unread: circles of 3 to 6 chords on the coarse grid
  ([#107](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/107)) and closed strokes of
  six chords on finer grids
  ([#106](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/106)); upstream's study for
  0.17.0 found those to be hexagon symbols round a circle the read already has, not circles
  left as chords, and closed the issue.
- **A closed stroke of Bezier curves that was cut into arcs is one circle where it passes
  upstream's test (OCCTSwiftPDF 0.17.0).** Up to 0.16.0 the tolerances of the fitting cut a
  circle drawn as one closed stroke of curves in two cases
  ([#98](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/98)). A writer that rounds its
  numbers to a coarse grid can put a small circle further from its circle than they allow:
  upstream counts two `ARC`s of two circles, which lay over one another or met by where the
  writer started the stroke, and through `DrawingLoader` the symbol of the tests here, four
  grid steps in radius, was two `.arc`s and a `.spline`, the curve of one step between them
  (three edges on the shapes path). And a circle of any size whose stroke starts on a curve
  too short to be an arc was one `.arc` of 355 to 360 degrees and that curve as a `.spline`
  (two edges; upstream's is 1.38 mm in radius). From 0.17.0 a subpath of curves only that
  ends on its start point, of which the tolerances took arcs that are not a whole circle,
  is asked whole. It is one `.circle`, tagged `FITTED`, and one closed circular edge on the
  shapes path, where every sample is within the tolerance, or 3.5 times the noise of the
  file's coordinates where that is more, of the fitted circle, the stroke goes once round
  without backing up, and (where the noise is the wider of the two) its distance from the
  circle shows no second to sixth harmonic. A stroke the rule refuses reads as before, and
  not every true circle passes: the test of harmonics leaves 6 to 66 per cent of upstream's
  hand-built circles of 6 to 32 curves the arcs and splines they were.
  **It is not a rule of small circles on coarse grids alone.** The harmonics are asked
  where 3.5 noises are at least the tolerance in force: at the defaults, a grid of
  0.0099 mm or coarser and a circle of up to 2,526 grid steps in radius. On a file of finer
  numbers, or for a larger circle, the tolerance alone decides, as for any run of arc
  recovery, so a caller with fine-precision or large closed strokes of curves is affected
  too: an arc of 359 degrees and a spline become a `.circle` there, and a rounded square
  that is within the tolerance of a circle all the way round is a `.circle`.
  **Entity kinds, counts and identities change on a drawing with such circles**: one
  circle stands where the arcs and the spline stood, with an identity of its own, and on
  the shapes path one edge where two or three did, so an identity or an edge index kept
  from a read on 0.16.0 or earlier does not name the same thing there. The circle is
  fitted to the whole stroke and can be further from it than the tolerance.
  **There is no option for it here.** The rule is OCCTSwiftPDF's
  `PDF.ArcFitting.closedCurveCircles`, on by default, and `DrawingLoader` takes the
  default, as it does for every rule that reads a circle. A caller that draws small rounded
  symbols and needs the read of 0.16.0 reads the page with OCCTSwiftPDF itself:
  `page.fittedDrawing(PDF.ArcFitting(closedCurveCircles: false))`, which turns this rule
  off and nothing else.
  `DrawingLoaderPDFClosedCurveCircleTests` holds upstream's symbol, a circle of four grid
  steps in six curves on a grid of 0.06 points (0.021 mm), from two of its joints, and its
  circle of 65 steps (1.38 mm) that starts on the short curve between its halves: each is
  one `.circle` whose centre and radius are within half a grid step of the middle and half
  the width of the stroke, and one closed circular edge (on 0.15.0 two arcs and a spline
  for the symbol and one arc and a spline for the larger circle, where those six cases
  fail). It asserts that the page content is six curves that end on the start point, and
  that OCCTSwiftPDF with the option off reads the same page as arcs and no circle. Its
  negatives pass on 0.15.0 too and are shapes upstream's own tests assert are refused, with
  these margins there; they are not all far from a circle. A square of ten grid steps with
  corners of three is 0.543 of a step from its best circle, nearer than the symbol is to
  its own (0.64) and inside the bound of the noise (1.01 steps): its harmonics refuse it,
  99.6 where the limit is 23.21. An obround of ten steps by thirteen is 0.79 of a step
  from its circle, inside that bound too, and its harmonics are over five times the limit.
  An obround of eight by thirteen is outside the bound of the noise. The circle's stroke
  stopped a curve short of its start is not closed, and is not asked.
  **Measured by OCCTSwiftPDF, not here.** On the 326 drawings it compares with a DXF there
  are 422 circles in place of 828 arcs, on 13 sheets, all written by Acrobat Distiller; the
  other 313 read the same, row for row. Each new circle is on a circle of the reference,
  no reference has a polygon's lines there, and none doubles a circle the read already
  had. 406 of the 422 are one small symbol on three sheets. It was not timed here.
  **Its limits are upstream's.** A closed shape of curves close to a circle can be read as
  one, most of all under 3 grid steps of half-width (6 across) on a coarse grid, and on
  finer numbers wherever it is within the tolerance of a circle all the way round
  ([#125](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/125), open). Upstream's
  hand-built strokes, 960 of each shape on a grid of 0.085 mm, read as a `CIRCLE`: rounded
  squares 1 on 0.16.0 and 280 on 0.17.0, rounded hexagons 0 and 285, rounded triangles 0
  and 65, obrounds 25 and 237 (true circles: 124 of 320 before, 320 after). One read that
  was right is now wrong: an obround of 4 by 5 grid steps on that grid was two arcs of 199
  degrees and is a `CIRCLE`. None of these shapes was found on upstream's paired drawings.
  The level of the test of harmonics is nominal and errs towards refusing: it leaves 6 to
  66 per cent of hand-built true circles of 6 to 32 curves the arcs and splines they were.
  The evidence for the rule is one writer and, for 406 of the 422 circles, one symbol. The
  radius read of that symbol is 9.6 per cent under the reference's, as the arcs before it
  were ([#118](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/118), open). No test here
  holds any of these, since a later upstream release may change it.
- **A circle whose start a printer driver rounded to the page's grid is a circle, not an arc
  just short of the turn (OCCTSwiftPDF 0.19.0).** Acrobat PDFWriter 3.0J writes the `m` of
  a stroke as a whole number of device units (0.24 point at 300 to the inch, 0.12 at 600)
  and draws a circle as four Bezier curves that end on a half unit, so the stroke ends half
  a unit from where it starts, 0.042 or 0.021 mm. Up to 0.18.1 the closing test (359
  degrees, and ends within 0.02 mm) read that as an `ARC` of 341 to 359.7 degrees
  ([#138](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/138)): through `DrawingLoader` an `.arc`, and on the shapes path an open circular
  edge with that gap where the drawing has a closed circle. From 0.19.0 a fitted arc is one
  `.circle`, tagged `FITTED`, and one closed circular edge, where the page shows a device
  grid (the start of every stroked subpath and the end of every `l` is a whole number of
  one step, with at least 32 such positions), the arc is the whole of its subpath and
  every segment of it is a curve, its ends are within 0.51 of a step of each other as a
  distance, and the sweep it lacks is no more than 1.1 times what that gap subtends on its
  circle, nor than 20 degrees. A page that shows no grid reads as before, and so does a
  ring open by a grid step or more.
  **The kind changes, and the edge is closed.** The circle is at the arc's index, with the
  arc's `:FITTED` identity, centre and radius; no entity is added or removed, and the
  counts of `.arc` and `.circle` move by as many. On the shapes path the edge at that index
  is a whole turn and closed, where its ends were half a device unit apart.
  **There is no option for it here.** The rule is OCCTSwiftPDF's
  `PDF.ArcFitting.gridGapCircles`, on by default, and `DrawingLoader` takes the default, as
  it does for every rule that reads a circle. A caller that needs the read of 0.18.1 reads
  the page with OCCTSwiftPDF itself:
  `page.fittedDrawing(PDF.ArcFitting(gridGapCircles: false))`, which turns this rule off
  and nothing else.
  `DrawingLoaderPDFGridGapCircleTests` holds upstream's two strokes of the driver, a circle
  in a box of 13 units of 0.24 point and one in a box of 9 units of 0.12 point, each on a
  page of twenty lines on that grid, read with `recoversPDFDashedLines` on and off: each is
  one `.circle` whose centre and radius are within 0.002 mm of the middle and the half width of the stroke's box, and one closed
  circular edge, with an edge for each line and no other (on 0.17.0 an `.arc` of 355.6 and
  of 353.6 degrees and an open edge whose ends are 0.0424 and 0.0212 mm apart, where those
  eight cases fail). A ring open by one whole unit, and by two, is an `.arc` and an open
  edge, on 0.17.0 too. No test reads a page that shows no grid, or names the option: what
  such a page reads as is upstream's ([#144](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/144)).
  **Measured by OCCTSwiftPDF, not here.** On the 326 drawings it compares with a DXF,
  18,394 arcs on 82 sheets become circles and nothing else changes; of the 17,575 that are
  matched with the reference, 17,573 are on a reference `CIRCLE`. Hand-built at 40
  placements, rings open by 1 to 5 grid steps stay arcs at every radius. It was not timed
  here.
  **Its limits are upstream's.** The evidence is one driver and one family of sheets. A
  real ring open by half a grid step or less, and by 20 degrees or less, on a page with a
  grid cannot be told from the driver's circle and reads as a `.circle`; upstream found
  none on its paired drawings. One stray pen position off the grid turns the rule off for
  that page, or leaves a finer grid, and the page then reads as on 0.18.1. The drawn radius
  on these sheets is 0.5 to 1.5 device units under the reference's, because the driver
  dropped the fraction: the file holds the smaller circle, and the circle read is the
  file's ([#140](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/140)). The rule does not read a circle of one device unit (the next item reads it), a
  possible whole circle on a page with no grid ([#144](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/144)), or a circle drawn with something
  else in its subpath. No test here holds any of these, since a later upstream release may
  change it.
- **A printer driver's circle of one device unit is a circle of half a unit, not an arc
  and a spline (OCCTSwiftPDF 0.20.0).** The same driver draws its smallest circle as four
  Bezier curves in a box of one device unit, at a radius of half a unit: 0.0423 mm at 300
  to the inch and 0.0212 mm at 600. The `m` it rounds to a whole unit is then a whole
  radius off the circle, at the corner of the box, and up to 0.19.0 the stroke as written
  was no circle within the tolerances ([#139](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/139)): at 300 to the inch an `.arc` of two of the curves (107.8 degrees at
  0.0557 mm) and a `.spline` of the other two, and at 600 one `.spline`. From 0.20.0, on a
  page that shows a device grid, a stroked subpath of four curves and nothing else whose
  start is no more than 0.51 of a step from where its last curve ends is read from where
  it ends, and is one `.circle`, tagged `FITTED`, where the four curves then go once round
  and close and the circle's box is a whole number of steps across.
  **Two entities become one at 300 to the inch.** There the page has one entity and one
  edge fewer for each such stroke: the counts of `.arc` and `.spline` fall, every later
  entity and edge is at a lower index, the circle has the identity the arc had
  (`p1:op<n>:0:FITTED`), and later pieces of the same painted path are numbered one lower.
  At 600 to the inch the entity keeps its index and identity and its kind changes.
  **The circle is smaller than OCCTSwiftPDF's `minimumRadius`.** That option is 0.05 mm by
  default and is not set here; this one rule sets it aside while it is at its default,
  because the least radius it asks is half a step of the page's grid. A caller that took
  0.05 mm as the least radius of a `FITTED` circle of a PDF must allow for 0.0212 mm on a
  page with a grid.
  **On the shapes path it is one closed, valid circular edge.** `DXFLoader.shapes(of:)`
  asks of a `CIRCLE` only that its radius is over zero: it has no least radius or length,
  and OCCT builds the edge. Measured on five such circles on each of two pages: each edge
  is a circle, closed, with one vertex, valid by OCCT's checker, 0.13299 mm long at 600 to
  the inch and 0.26598 mm at 300, with the radius by its curvature 0.0000007 and 0.0000014
  mm under half a unit; no `.degenerate`, `.notBuilt` or `.fitted` warning is raised; and
  two circles three units apart are two edges. Up to 0.19.0 the edges were an open
  circular edge and an open B-spline edge (300 to the inch), or one open B-spline edge
  whose ends are 0.0212 mm apart (600).
  **There is no option for it here.** The rule runs under the same
  `PDF.ArcFitting.gridGapCircles` as the item above, so
  `page.fittedDrawing(PDF.ArcFitting(gridGapCircles: false))`, through OCCTSwiftPDF, turns
  both off and gives the read of 0.18.1.
  `DrawingLoaderPDFGridStartCircleTests` holds upstream's two strokes, each with four
  copies moved by whole units on a page of twenty lines on its grid, read with
  `recoversPDFDashedLines` on and off: each is one `.circle` with its radius within 0.0001
  mm of half a unit and its centre within 0.0001 mm of the middle of its box, and one
  closed, valid circular edge, in a valid compound with an edge for each entity and no
  warning of the shapes path (those eight cases fail on 0.19.0).
  **Measured by OCCTSwiftPDF, not here.** On its 326 paired drawings 6,204 strokes on 41 of
  them become circles, 1,907 at 300 to the inch and 4,297 at 600, and 6,128 of them are on
  a `CIRCLE` of the paired drawing; no fit is gone and no other fit changes. Hand-built
  small ovals, rounded squares, hexagons, obrounds and C shapes read as on 0.19.0. It was
  not timed here.
  **Its limits are upstream's.** The evidence is one driver and one family of sheets. A
  real stroke of four quarter curves round a circle of whole grid steps whose `m` stands
  up to half a step off its end is read as that circle. A circle of one unit with anything
  else in its subpath, in more or fewer than four curves, or in a box of no whole number
  of steps is left as it was, as is a stroke of which an arc is joined with a neighbour's
  and every stroke on a page that shows no grid ([#144](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/144)). The radius is the file's, half a unit, where the paired drawing has one to
  two units ([#140](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/140)). No test here holds any of these, since a later upstream release may change it.
- **A circle drawn as two half strokes that meet is a circle, not an arc and a spline
  (OCCTSwiftPDF 0.22.0).** Acrobat Distiller lays a page out on steps of 0.06 point and
  draws some circles as two strokes of half a turn each. The two meet exactly, so the file
  has a closed ring, and one of them starts and ends with a `c` one step long whose
  control points lie on the line of its ends. Up to 0.21.0 the two strokes were joined
  into one arc that took in one of the two pieces and not the other ([#148](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/148)): measured
  here on 0.20.0 on four such rings of 0.55 to 1.33 mm in radius, a `.spline` of the one
  piece, 0.0212 mm from end to end, and then an `.arc` of 357.8 to 359.1 degrees whose
  ends are 0.0211 to 0.0213 mm apart. From 0.22.0, on a page that shows a device grid, an
  arc of curves whose subpaths close one ring in the file, short of the turn by a single
  straight `c` piece of at most one grid step that joins the arc's two ends, is one
  `.circle`, tagged `FITTED`, with the centre and the radius the arc had.
  **Two entities become one.** The page has one entity and one edge fewer for each such
  ring: the counts of `.arc` and `.spline` fall by one each, every later entity and edge
  is at a lower index, the circle is at the index and has the piece number the spline had
  (`p1:op<n>:0:FITTED`, where the arc was `p1:op<n>:1:FITTED`), and later pieces of the
  same painted path are numbered one lower.
  **On the shapes path it is one closed, valid circular edge** with one vertex. Up to
  0.21.0 the edges were an edge of the piece (a straight edge of 0.0212 mm, or a B-spline
  edge 0.0387 mm long where the piece has a control point past its end) and an open
  circular edge whose ends are that step apart.
  **There is no option for it here.** The rule is upstream's
  `PDF.ArcFitting.bridgedCircles`, on by default; `bridgedCircles = false` on the
  `PDF.ArcFitting` given to `page.fittedDrawing(_:)`, through OCCTSwiftPDF, turns it off
  and nothing else, which gives the read of 0.20.0 of these rings on every page upstream
  measured (its account, not run here). It does not undo the grid of the next item.
  `DrawingLoaderPDFBridgedCircleTests` holds four of upstream's rings on four pages of
  lines on a grid of 0.06 point, read with `recoversPDFDashedLines` on and off: each is
  one `.circle` with its radius and its centre within 0.01 mm of the half width and the
  middle of its box, and one closed, valid circular edge, in a valid compound with an
  edge for each entity and no warning of the shapes path (those sixteen cases fail on
  0.20.0).
  **Measured by OCCTSwiftPDF, not here.** On its 326 paired drawings 19 fits on 7 of
  Distiller's sheets become circles, each on a circle the paired drawing has as two arcs
  of 180 degrees about one centre, with a radius within 1.5 per cent of the fit's; no
  other fit changes. It was not timed here.
  **Its limits are upstream's.** The evidence is one family of sheets and in effect one
  writer. A real flat of one grid step (0.021, 0.042 or 0.085 mm) drawn as a `c` curve
  between the arc's two ends is read as part of the circle. A ring whose piece is two
  steps or more, bends off the line of its ends or is a straight segment is not taken by
  this rule, nor are a notch or a spur of several pieces, a ring whose strokes do not meet
  in the file, one so small that a step is over 20 degrees of it, and every ring on a page
  that shows no grid: upstream reports each read as on 0.20.0 on every page it measured,
  and on a page that gains a grid the two older grid rules still read what they take (the
  next item). A
  short flat drawn with a line inside a stroke of curves is taken into a circle by arc
  recovery itself, as before ([#153](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/153)). No test here holds any of these, since a later upstream release may change it.
- **The device grid of a Distiller page is found (OCCTSwiftPDF 0.22.0, no option).** The
  three items above ask that the page shows a device grid. Distiller's grid is half a
  thousandth of a point off along y, so a file that keeps three decimals writes y with
  two remainders of the step, a thousandth apart, and up to 0.21.0 such a page showed no
  grid ([#147](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/147)). From 0.22.0 the step is that of one axis alone where every coordinate
  along the other has one of two remainders a thousandth apart. Upstream reports that no
  entity, fit or identity changed by this alone on the 2,426 pages it measured; two of
  the four pages of `DrawingLoaderPDFBridgedCircleTests` have such a grid. On a page
  upstream did not measure, the two driver's rules above can now read a `.circle` where
  they read an `.arc` or a spline: measured once here on a hand-built page with such a
  grid, and held by no test, a stroke of four curves that ends half a step from its start
  is an `.arc` of 353.6 degrees and an open edge on 0.20.0, and a `.circle` and a closed
  edge on 0.22.0. `PDF.ArcFitting(gridGapCircles: false)`, through OCCTSwiftPDF, gives the
  older read of such strokes.
- **A whole turn of chords longer than a driver cuts is a polygon (OCCTSwiftPDF 0.18.0).**
  A driver cuts a circle of any size into chords of about two grid steps, and the sides of
  a polygon grow with its size. From 0.18.0 a whole turn of chords on a coarse grid whose
  chord, on its fitted circle, is over `gridMaximumChord` grid steps (3) is no circle
  ([#108](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/108)): a closed stroke is one `.polyline` with no `FITTED` tag, and a straight edge
  for each side on the shapes path, where up to 0.17.1 it was one `.circle` and one closed
  circular edge. The kind, the identity and the number of edges change on a drawing with
  such a stroke. A circle in chords of about two steps reads as before
  (`DrawingLoaderPDFClosedChordCircleTests`: thirty chords of 1.97 steps, one circle and
  one closed circular edge). `DrawingLoader` has no option for it;
  `page.fittedDrawing(PDF.ArcFitting(gridMaximumChord: .infinity))` reads such a turn as a
  circle again, polygons included. `DrawingLoaderPDFGridGapCircleTests` holds a closed
  stroke of twenty chords of five steps of a grid of 0.24 point, with
  `recoversPDFDashedLines` on and off: one `.polyline` and twenty straight edges (a
  `.circle` of 1.350 mm on 0.17.0, where the two cases fail).
  **Its limits are upstream's**, and no test here holds them. A polygon whose sides are 3
  grid steps or under is still a `.circle`: its vertices are those of a circle the driver
  cut (16 sides up to 7.7 grid steps of circumradius, 20 up to 9.6, 24 up to 11.5, 32 up to
  15.3). A true circle that a writer cut into equal chords of over 3 grid steps is now a
  `.polyline`, since nothing in the stroke tells it from its polygon; upstream found none
  on its paired drawings, which read exactly as on 0.17.1, and no real drawing there has a
  polygon of 15 sides or more, so the refusal is shown on hand-built strokes only (1,400
  of 1,400 on a grid of 0.0847 mm and 2,320 of 2,320 on one of 0.0423 mm). On finer grids
  and at full precision a polygon of 16 sides or more is still a circle by the tolerances
  ([#130](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/130), [#131](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/131)).
- **Lines that meet a curve at a point written twice have that vertex once (OCCTSwiftPDF
  0.10.0).** A `lineto` to where the pen already is, between a curve or a recovered entity and
  the run of lines beside it, is no vertex of their `.polyline`, and a run left with two
  vertices is a `.line`. On 0.9.0 the polyline held the vertex twice (so one line beside a
  curve was a polyline of three vertices), and the shapes path counted the piece of no length
  in a `.degenerate` warning. Only the joint is covered: a vertex written twice inside a
  polyline that is not fitted stays
  ([OCCTSwiftPDF#67](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/67)). This too is so
  with `recoversPDFDashedLines` on and off.
- **The recovery is partial.** Measured on nine pairs of a synthetic drawing and its typed DXF
  (`Tests/OCCTSwiftIOTests/Fixtures/Pairs/README.md`): every line, whole circle and whole ellipse
  came back as itself, and nothing was missing or added within 0.05 mm. No PDF gave a whole
  circle its DXF has not: arcs of one circle are joined only where they are stroked alike, so a
  hidden arc the page draws dashed stays an arc beside the solid ones
  (OCCTSwiftPDF 0.5.0; 0.4.0 joined them,
  [OCCTSwiftPDF#36](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/36)).
  Of the DXF's length the
  PDF held as the same curve 0.94 to 1.00 of the arcs, 0.75 to 0.96 of the elliptical arcs and
  0.25 to 0.80 of the splines. From a writer of Bezier curves (CoreGraphics, cairo) every curve
  stayed a curve, but in pieces: a short Bezier curve of an ellipse or a spline can pass for an
  arc, so one drawing's 12 splines were 43 splines and 31 arcs. From a writer of chords, 0.68 to
  0.99 of the curves' length was a curve and the rest was still chords, as lines. OCCTSwiftPDF's
  release notes for 0.4.0 give its own figures (elliptical arcs read as such for 67 % of their
  length and splines for 64 % on synthetic drawings, and a real corner rounded in 0.21 % of the
  chord runs it smoothed on real ones).
- **Each stroked entity has a line type** (OCCTSwiftPDF 0.5.0). `drawing.entityLineTypes` is index for
  index with `drawing.entities`, as `identities` is, and `drawing.lineTypeName(ofEntityAt:)`
  reads it: `Continuous` (`PDF.continuousLineType`) for a solid stroke, and for a dashed one the
  name `PDF.lineTypeName(ofDash:)` makes of its pattern, `PDF_` and the lengths of one period,
  drawn then skipped, in whole micrometres on the sheet (`PDF_1058_706` draws 1.058 mm and skips
  0.706 mm). The same pattern has the same name on every page and in every file.
  `drawing.lineTypes` has `Continuous` and a record for each dashed name in use, with the pattern
  in millimetres as a DXF's `LTYPE` has it (a dash positive, a gap negative). A PDF has no named
  line types, so the name says what the stroke looks like and not what a standard calls it: a
  hidden line and a centre line are told apart only by their patterns. A text has no line type
  (`nil`), and the phase of a dash pattern is not read. A dashed line, circle, arc or whole
  ellipse that a writer draws as short solid strokes has a `PDF_` name too, on each stroke, where it is recognised
  ([Dashed lines drawn as strokes](#dashed-lines-drawn-as-strokes)). **A BRep edge does not carry
  it, and its source does**: `ShapeLoader` has no PDF, so for a PDF a caller passes
  `result.drawing` to `DXFLoader.shapes(of:)` to get the edges with their sources, and asks the
  drawing for `effectiveLineType(ofEntityAt:)` of each edge's `edgeSources` entry
  ([#143](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/143),
  [Edge sources](ShapeLoader.md#edge-sources)).
- A run of text with characters is a `.text`, also text drawn invisibly. Its characters come from
  the PDF's fonts, checked against PDFKit; a character nothing could decode is U+FFFD.

### Dashed lines drawn as strokes

Some writers do not use the PDF dash pattern: the Acrobat printer drivers (Distiller most of all)
draw each dash of a hidden line or a centre line as a short solid stroke of its own. Read as the
file has it, every dash is a `Continuous` line a millimetre or two long, and nothing says the row
is one dashed line. A hidden circle, arc or ellipse is drawn the same way, each dash a chord or a
few.

`DrawingLoader` asks OCCTSwiftPDF to mark them, unless `Options.recoversPDFDashedLines` is
`false`. The one option governs lines (OCCTSwiftPDF 0.6.0), circles and arcs (0.7.0), the
strokes of no length beside either (0.8.0), whole ellipses (0.9.0) and the runs that are marked
and given no shape (reported from 0.11.0):

```swift
let result = try DrawingLoader.read(from: url)
for line in result.recoveredDashedLines {
    line.entities      // the range of its strokes in result.drawing.entities
    line.lineType      // "PDF_2100_1100", the name on each of them
    line.strokes       // the identity of each of them; can be more than the dashes
    line.dashes        // the length of each dash, in millimetres on the sheet
    line.gap           // the gap between two strokes
    line.start, line.end   // the end can be a stroke of no length, past the last dash
}
for arc in result.recoveredDashedArcs {
    arc.entities       // the range of its strokes, lines and open polylines
    arc.shape          // .circle or .arc
    arc.center, arc.radius          // the circle fitted to the row, in millimetres on the sheet
    arc.startDeg, arc.endDeg        // of an arc, counter-clockwise; 0 and 360 for a circle
    arc.lineType, arc.dashes, arc.gap   // as a line's, the lengths measured along the circle
}
for ellipse in result.recoveredDashedEllipses {
    ellipse.entities   // the range of its strokes, lines and open polylines
    ellipse.center, ellipse.majorAxis        // the ellipse fitted to the row, in millimetres
    ellipse.semiMajor, ellipse.semiMinor     // on the sheet; always a whole ellipse
    ellipse.lineType   // the one name on every stroke of it
    ellipse.spacing    // .parameter or .length: what dashes and gap are measured along
    ellipse.dashes, ellipse.gap
}
for run in result.recoveredDashedStrokes {
    run.entities       // the range of its strokes: one run of dashes, and no curve is given
    run.reason         // why there is no shape: .ellipseFitsBetter
    run.lineType       // the one name on every stroke of it
    run.strokes        // the identity of each of them
    run.circleCenter, run.circleRadius   // the circle that was refused: not the shape of the run
    run.circleResidual                   // how far a vertex of a stroke is from that circle, at most
    run.dashes, run.gap                  // measured along that circle
}
let asDrawn = try DrawingLoader.read(from: url, options: .init(recoversPDFDashedLines: false))
```

- **What changes is line types, and nothing else.** Every stroke stays the entity it is, at the
  index it has, with the identity it has (no `:FITTED`): `entities` and `identities` are the same
  with the option on and off. Each stroke of a recognised row has the row's name in
  `drawing.entityLineTypes`, and `drawing.lineTypes` has a record of that name. This is
  OCCTSwiftPDF's `.marked` mode; its `.merged` mode, which puts one `LINE`, `CIRCLE` or `ARC` in
  place of the strokes, is not used here, so that an entity is always something the file drew.
  The strokes of a dashed circle stay lines and polylines: the circle is in the report
  (`center`, `radius`), not in `entities`. So do the strokes of a dashed ellipse: the ellipse
  is in the report (`center`, `majorAxis`, `semiMajor`, `semiMinor`), and no `.ellipse` is in
  `entities` for it.
- **A stated line type is told from an inferred one by the four lists.**
  A stroke in the `entities` range of a `recoveredDashedLines`, a `recoveredDashedArcs`, a
  `recoveredDashedEllipses` or a `recoveredDashedStrokes` entry was drawn solid, and its line
  type is an inference. Read all four: a circle or an arc is never in `recoveredDashedLines`,
  an ellipse is in neither of those two, and an entity is in one entry of one list at most.
  They hold OCCTSwiftPDF's `PDF.DashedLine`, `PDF.DashedArc`, `PDF.DashedEllipse` and
  `PDF.DashedStrokes` as they are given. Every entity whose line type the option changes is
  in exactly one of them, so an entity with a `PDF_` line type in no range was stroked with
  that dash pattern in the file. A read with the option off says the same another way: a
  stated name is the same in both reads and an inferred one is `Continuous` there.
- **A run with a line type and no shape (`recoveredDashedStrokes`, OCCTSwiftPDF 0.11.0).**
  Dashes that one circle fits within the tolerance but an ellipse fits markedly better are
  refused as an arc and keep the dashed line type (so since 0.9.0, when they were in no list).
  Each such run is one `PDF.DashedStrokes`: its `entities`, their `strokes`, the `lineType`,
  and a `reason`, of which there is one today, `.ellipseFitsBetter`. It is a piece of an
  ellipse as a rule, or dashes that run from one curve on to the next, and OCCTSwiftPDF does
  not recover an arc of an ellipse, so the entry gives no curve. `circleCenter`,
  `circleRadius` and `circleResidual` are the circle that was refused, which `dashes` and
  `gap` are measured along; it is not offered as the shape of the run, and nothing here
  builds an edge of it.
- **One option, not several.** `recoversPDFDashedLines` turns on and off the lines, the circles,
  the arcs and the ellipses together, as OCCTSwiftPDF's one `dashedLines` mode does (its
  `DashRecovery.arcs` and `DashRecovery.ellipses`, which are on within the mode, are left at
  their defaults and are not exposed here, as none of its bounds is, `minimumEllipseDashes`
  among them). It is the same inference about the same writers, a hidden circle is as much a
  dashed entity as a hidden line, and a second switch would give only the read of OCCTSwiftPDF
  0.6.0; a caller who needs that reads the page with OCCTSwiftPDF.
- **What is taken for a dashed line** is OCCTSwiftPDF's rule (`PDF.DashRecovery`, with its
  default bounds): at least three straight solid strokes of one layer, colour and line width,
  one after another in the file with nothing painted between them, along one line, with equal
  gaps and lengths that repeat as a line type's do, and with ends that other geometry does not
  meet. Two strokes alone are never taken; two and a stroke of no length one gap past them
  are (next item).
- **A stroke of no length that follows a row is part of it (OCCTSwiftPDF 0.8.0).** The same
  writers draw a move and a line to one point where a dash is cut to nothing and where a dashed
  line or arc ends. Such a stroke, in the row's style and on its line or circle, is marked with
  the row's line type and is in the `entities` range of its report, where 0.7.0 left it
  `Continuous` beside the row. On the end of the last dash it is more of that dash. One gap
  ahead it is a dash of length 0, the row goes on, and where such points alternate with dashes
  the name has a `0` in it (`PDF_2100_1100_0_1100`, whose record has a dash of no length, a
  dot). Nearer than a gap ahead it is where the entity ends: the report's `end` is on the
  point, past the last dash (for an arc that is `endDeg`, or `startDeg` where the arc was drawn
  clockwise, since the two angles are given counter-clockwise). On the row's start it ends the
  row too, and no end moves. So `strokes` can be
  longer than `dashes`. A point starts no row, a line still needs two strokes with length and
  a circle or arc four dashes with length. The entity is still the `.line` of no length the
  file drew. This is OCCTSwiftPDF's `DashRecovery.zeroLengthStrokes`, on within the mode, left
  at its default and not exposed here.
- **What is taken for a dashed circle or arc** is OCCTSwiftPDF's rule too: a row of consecutive
  lines and open polylines of one style round one circle, going one way and no further than
  once, with equal gaps, at least four dashes (strokes that meet end to start are one dash) and
  a radius whose standard error is at most 2 % of it. The circle is fitted to the row as a
  whole. Dashes that go all the way round are reported as a circle, others as an arc from the
  start of the first dash to the end of the last. Three dashes are never taken. A straight
  dashed line that lies wholly within such a row is a piece of the arc and is not listed as a
  line.
- **What is taken for a dashed ellipse (OCCTSwiftPDF 0.9.0)** is OCCTSwiftPDF's rule too: a row
  of that kind that one ellipse fits within the tolerance at every vertex and at the middle of
  every chord, where no circle does; a minor axis between a quarter and 0.97 of the major; at
  least six dashes (`minimumEllipseDashes`), all the way round, once; each gap within half as
  much again of the gap before it; and lengths that show a line type, measured round the circle
  the ellipse is a squashed copy of (`spacing` is `.parameter`) or, failing that, along the
  strokes (`.length`). It is always a whole ellipse: **dashes along an arc of an ellipse are
  not taken.** The circular arcs and lines that the same strokes would make in pieces are not
  listed beside it, and every stroke of it has one line type, where 0.8.0 gave the pieces
  several names or none. On 0.8.0 the twelve strokes of this repository's test ellipse all
  read `Continuous`.
- **The name is the measured pattern, to two significant figures**, in whole micrometres as the
  stated names are (`PDF_2100_1100` for strokes of 2.117 mm with 1.058 mm between them). The
  writers that draw dashes this way fit one period of the line type to each segment, so the
  lengths differ from one line to the next and one sheet can have many names for what its
  author drew with one line type. The name does not say which line type that was; the number of
  lengths in a period tells a plain dashed line from a chain line.
- **The edges of the shapes path follow.** `DXFLoader.shapes(of: result.drawing)` makes one edge
  for each stroke, as before, and `effectiveLineType(ofEntityAt:)` of an edge's `edgeSources`
  entry is the marked name ([Edge sources](ShapeLoader.md#edge-sources)). A stroke of no
  length has no edge, marked or not: it is counted in a `.degenerate` warning (`LINE`, "have
  no length"), so a row's report can name more entities than the row has edges. **No ellipse
  edge is built of a dashed ellipse**: its strokes are lines and polylines, so its edges are
  straight (one for each chord), and `recoveredDashedEllipses` is what says which of them are
  one ellipse and what ellipse that is. A caller who wants the curve builds it from the
  entry's `center`, `majorAxis` and `semiMinor`. The strokes of a `recoveredDashedStrokes`
  entry are straight edges likewise, and the entry has no curve to build.

**It is an inference, and it is wrong in both directions.** OCCTSwiftPDF measured it on 326
sheets that have a DXF of the same drawing to compare with (its 0.6.0, 0.7.0, 0.8.0 and 0.9.0 release notes
and its experiment page, "Dashed lines drawn as strokes"); none of these figures was measured
again here.

- *What it finds, lines (0.6.0).* Entities that read solid where the DXF has a dashed entity
  fell from 164,889 to 46,607: 36,401 lines were recovered from 141,581 strokes.
- *What it finds, circles and arcs (0.7.0).* With the circles and arcs taken as well, the
  46,607 fell to 29,188: 2,230 circles and arcs were recovered from 21,508 strokes, of which
  2,143 match a circle or an arc of the DXF in centre and radius, and 1,959 of those also in
  shape and ends. 615 of the lines 0.6.0 recovered were pieces of an arc: they are no longer in
  `recoveredDashedLines`, and their strokes can have another line type name than 0.6.0 gave.
- *What it finds, strokes of no length (0.8.0).* The 326 sheets have 4,314 strokes of no
  length, in 183 of them. 1,281 are taken into a row, 1,269 of them with a dashed entity of the
  DXF at the point, and the 29,188 fell to 28,923. 314 strokes with length are newly dashed and
  6 change name; none loses a line type. Circles and arcs rose from 2,230 to 2,240, and the ten
  new ones each match one of the DXF. 3,033 strokes of no length stay `Continuous`. One new row
  of two strokes reads dashed on a solid line of the DXF, on a sheet whose DXF pairs poorly. A
  recovered arc's end is nearer the DXF's for 359 arcs and further for 11, four of them by more
  than 0.5 mm
  ([OCCTSwiftPDF#59](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/59)). **The rule
  comes from one family of sheets and in effect one writer**: 1,206 of the 1,281 are Acrobat
  Distiller's, and no other writer that draws dashes as strokes was measured. No real drawing
  was read through this package with it on.
- *What it finds, ellipses (0.9.0).* With `.merged`, which this package does not use, 56
  ellipses were recovered from 837 strokes, each confirmed by 36 chord ends of the DXF lying on
  it; the DXF holds each as short dashed lines, so it confirms the shape and not an `ELLIPSE`
  entity. Circles and arcs from dashes that match nothing fell from 87 to 35, and matched ones
  went from 2,153 to 2,150. With `.marked`, which this package uses, entities that read dashed
  on a dashed entity of the DXF rose from 137,951 to 138,398, and those dashed on a solid one
  stayed at 319; no stroke loses a line type. A net 6 centre marks of three dashes are lost,
  where the circle they cross moved by under a micron
  ([OCCTSwiftPDF#64](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/64)). **All 56
  ellipses are from one family of sheets through one writer, Acrobat Distiller.** The fixes
  found in review of the ellipse search are shown by hand-made PDFs only. Not recovered
  ([OCCTSwiftPDF#69](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/69)): five pieces of
  an ellipse that stay circular arcs, dashed arcs of ellipses, ellipses with a semi-minor axis
  under three tolerances, and an ellipse between two dashed lines of its style.
- *Circles and arcs that match nothing (measured on 0.7.0).* 87 of the 2,230 match no circle or arc of the DXF: 70
  lie on dashed lines of the DXF, so the line type agrees and the shape is unconfirmed, 7 are
  more than 0.5 mm off an arc of the DXF, 3 are ambiguous and 7 are on two sheets whose DXF
  pairs poorly. A row that is taken only without its end dashes is unmatched about a third of
  the time (13 of 38,
  [OCCTSwiftPDF#54](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/54)). An arc whose
  opening is between one and two gaps is reported as a circle; no paired sheet has one.
- *False positives, lines (measured on 0.6.0).* 315 strokes, in 124 of the recovered lines, lie on a solid entity of the
  DXF. 262 of them are on three sheets whose DXF pairs poorly with the sheet (over half of the
  entities unmatched before any recovery), 37 are rows the DXF holds as separate short lines,
  which nothing in the page tells from a dashed line, and 16 are in 7 lines where the two
  disagree. A caller for whom a short solid line read as dashed is worse than a dash read as
  solid turns the option off.
- *What it misses.* 29,188 entities still read solid where the DXF has a dashed one (0.7.0's
  count; 28,923 on 0.8.0). The dashes of an arc of an ellipse and of a spline are not looked
  for as one curve (they stay `Continuous`, unless a line or one circle fits some of them, or
  they are refused as an arc and marked with no report), nor a dash that was drawn as a
  curve. A dashed line of one or two strokes is not
  taken, nor a circle or an arc of fewer than four dashes, nor a row whose dashes have
  something drawn between them, nor a line that other lines cross at its dashes; a dot of no
  length ends a row.
- *Where it was tuned.* The bounds were chosen on one family of sheets from one drawing
  application, and two writers in that corpus draw dashes as strokes. **Every circle and arc
  recovered on the paired sheets comes from one writer, Acrobat Distiller**; 62 found in files
  from other writers are unchecked. How it does on other writers' pages is not measured.
- *On this repository's own fixtures* it takes nothing: `bracket.pdf` and the nine PDFs of
  `Fixtures/Pairs` have no line, circle, arc, ellipse or run with no shape recovered
  (`DrawingLoaderPDFDashedLineTests`, `DrawingLoaderPDFDashedArcTests` and
  `DrawingLoaderPDFDashedEllipseTests` hold that), and their suites pass unchanged.
- Each optional content group is a layer of its own, and content in no group is on layer `0`. A
  group's layer is its name, unless that is in use (names are compared as a DXF compares them, not
  by case): then it is numbered, `<name>_2`, `<name>_3`, so two groups of one name are two layers
  and a group named `0` is `0_2`. A group with no name is `unnamed`. A layer the PDF's default view
  turns off (a watermark, often) has `isOff` set, and its entities are read like any other. A
  default view that says `/BaseState /OFF` turns off every group its `/ON` list leaves out
  (since OCCTSwiftPDF 0.3.0; 0.2.0 read the `/OFF` list alone). No
  group is ever `0`, so layer `0` is never off, and a group named `0` that is off leaves content in
  no group on. OCCTSwiftPDF's README ("Layers") has the whole of the naming.
- Each identity names where the entity came from: `p1:op5:0` is page 1, operator 5, first piece;
  the Form XObjects it was reached through are in `via`.

### What is not drawn

Each is a `skippedEntities` warning, by `type` and `layer`: `FILL` (a path that is filled and not
stroked, such as a solid arrowhead or text drawn as outlines), `IMAGE`, `TEXT` (a run with no
characters), `PAGE BORDER` (a rectangle on the page's own edge) and `SHADING` (no layer).
Annotations (markup added in a viewer) are not read and **not counted**, and a path used only to
clip is not part of the drawing.

### Scanned pages are refused

A scan is a picture of a drawing, and nothing is read from a picture (no OCR). The read throws
`LoadError.scannedPDF(fileName:page:pageCount:)`, and its message says the page is a scanned
(bitmap) image (and, in a file with more pages, that `Options.pdfPage` chooses another), when the
page is:

- `.raster` to OCCTSwiftPDF: images cover at least a quarter of the page and its drawing would have
  no entity, or they cover at least half of it and fewer than 200 segments are painted. The second
  holds even when a few lines or an OCR text layer are on it.
- `.mixed` (images over a quarter of it or more, with something drawn) and giving no entities but
  invisible text, such as an OCR layer. A `.mixed` page always has an entity to OCCTSwiftPDF, and
  an OCR layer's text is one, so a scan with one is this and not `.raster` when its images cover
  under half of the page, or 200 or more segments are painted.
- `.empty` but holding an image: a picture and nothing else.

Other `.mixed` pages, which have images **and** a drawing, are read, with a `mixedPage` warning that
says how much of the page the images cover. A blank page is an empty drawing (`emptyDrawing`) and
not a scan. Only the chosen page is tested, so a scanned cover sheet is refused even when a later
page is vector; set `pdfPage`.

The classification is from image coverage and a count of segments, so it can be wrong both ways,
and there is no option to override it: a drawing of fewer than 200 segments over a bitmap that
covers half the page or more is refused, and a scan with 200 or more segments painted over it is
read, with the `mixedPage` warning.

### Errors and limits

`PDF.Error.cannotOpen` for a file CoreGraphics cannot open or one locked with a password (one that
only restricts permissions opens). `import OCCTSwiftIO` brings the `PDF` namespace into scope, so it
can be caught by name. `ShapeLoader` does not read PDF.

### What a read costs

Timed in a release build ([#138](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/138)). The
recovery of circles, arcs, ellipses and splines is most of a PDF read, and it costs more since
OCCTSwiftPDF 0.4.0 typed ellipses and splines: over 590 real PDFs a read uses 2.4 times the
processor time it used on 0.3.0, and 0.5.0 is the same as 0.4.0. **0.6.0, 0.7.0, 0.8.0, 0.9.0, 0.10.0, 0.10.1, 0.11.0, 0.12.0, 0.13.0, 0.14.0, 0.15.0, 0.17.0, 0.19.0, 0.20.0 and 0.22.0 (the floor), and the
marking of dashed lines, circles, arcs and ellipses that is now on, are not in this table: what that pass
adds to a read was not timed.**

| OCCTSwiftPDF | Processor time, 590 files | Against 0.3.0 | The 452 read | The 138 refused |
|---|---:|---:|---:|---:|
| 0.3.0 | 26.0 s (25.7 to 26.3) | 1 | 25.4 s | 0.4 s |
| 0.4.0 | 61.1 s (58.5 to 61.6) | 2.36 | 60.9 s | 0.4 s |
| 0.5.0 | 61.7 s (60.1 to 62.3) | 2.38 | 61.5 s | 0.4 s |

Each figure in the second column is the median of six passes, with the least and the greatest; the
last two columns are the median of the three passes that timed each file.

- **These are seconds of processor time, not of waiting, and the machine was busy.** The read
  runs on one thread, so on an idle machine the time a caller waits should be close to these.
  It was not measured on one: other builds had the 1-minute load average at 40 to 181 on 10 cores
  throughout. The wall clock of the same passes was 49 to 239 s on 0.3.0, 96 to 574 s on 0.4.0
  and 115 to 364 s on 0.5.0, which says how busy the machine was and nothing about the read. The
  processor time of the passes agreed to within 2.5 % on 0.3.0, 5.1 % on 0.4.0 and 3.6 % on 0.5.0
  (the greatest minus the least, over the median), and a processor shared with that much other
  work may still do the same read in more processor time than an idle one, so read the seconds
  as an upper estimate and the ratios as the result.
- **Which files.** The 590 PDFs of the corpus OCCTSwiftPDF is measured on (a local folder,
  third-party drawings, not in any repository): 461 in `tecs-pairs`, 47 in `PDFs`, 45 in
  `d51498`, 15 in `simple`, 13 in `railway-components`, 8 in `railway` and 1 in
  `simple_drawing_examples`. On every version 452 were read, 137 refused as scanned and 1 does not
  open; the 452 hold 1,961,396 entities on 0.3.0, 1,938,786 on 0.4.0 and 1,938,858 on 0.5.0. **This
  is not the set the first figures came from.** v2.8.0's notes and #138 gave 39 s on 0.3.0 and
  143 s on 0.4.0 for 85 files in a debug build, 3.7 times, and no record says which 85. The 84
  files here outside `tecs-pairs` and `d51498` take 4.2 s, 6.5 s and 6.4 s (1.5 times); they are
  not claimed to be those 85.
- **By folder** (processor time on 0.3.0, on 0.5.0, and the ratio): `tecs-pairs` 18.1 s and
  49.2 s, 2.7; `d51498` 3.5 s and 6.2 s, 1.8; `PDFs` 3.1 s and 4.6 s, 1.5; `railway-components`
  0.48 s and 1.17 s, 2.4; `simple` 0.42 s and 0.43 s; `railway` 0.17 s and 0.17 s.
- **By file.** Of the 450 files that took 5 ms or more on 0.3.0, 427 take over 1.1 times as long
  on 0.5.0 and 4 under 0.9 times; the median file takes 2.0 times as long, one in ten over 4.1
  times, and the most is 5.5 times (`tecs-pairs/au13.pdf`). The longest read is
  `PDFs/repw618j.pdf` on every version: 0.84 s on 0.3.0 and 1.42 s on 0.4.0 and 0.5.0. The 138
  files that are refused or do not open cost 0.4 s together on all three: the recovery runs
  before the scan test, and a scanned page has little drawn on it to recover.
- **Where the time goes.** A profile (`sample`) of 0.3.0 and of 0.5.0 reading three of the TECS
  drawings twelve times each (2.8 s and 8.0 s of processor time, 2.8 times): reading the page
  (`PDF.read`, a tenth of the read on 0.5.0) takes 0.8 to 1.0 s on both, and
  `fittedDrawing()` goes from 1.8 s to 7.2 s. In 0.5.0, 64 % of the read is the step 0.4.0 added
  (`PDF.Page.curvePlan`): the test for ellipses 35 % (`planEllipses`, most of it
  `Ellipse.fitting`), circles from chords 12 % (`CurveClassifier.chordCircles`) and splines from
  chords 7 % (`planChordSplines`). The arcs' own search (`arcPlan`), which was 56 % of the read on
  0.3.0, is 20 %. So the added time is OCCTSwiftPDF's typed recovery, and what would shorten it
  is there ([OCCTSwiftPDF#30](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/30)), not in
  this package: `DrawingLoader` calls `fittedDrawing()` with its defaults for these recoveries
  and passes no option that would turn one of them off (`recoversPDFDashedLines` turns off the
  marking of dashed lines, circles and arcs only, which came later and is not in these figures).
- **What was timed.** `DrawingLoader.read(from:)` once for each file, in order, in one process:
  the processor time (user and system, `getrusage`) of each read, and of the whole process
  (`/usr/bin/time`). One pass of each version made a round, with the order of the versions turned
  each round; six rounds, in two batches of three (the second timed each file). The harness is a
  short executable in a scratch package that depends on a copy of this package by path and pins
  OCCTSwiftPDF with `exact:`; it is not part of this repository. The copy's floor for OCCTSwiftPDF
  was lowered to 0.3.0 so that the three versions resolve, with no other change: the sources are
  those of v2.8.0, which `main` still has, and they compile against all three.
- **Where.** 2026-12-24, Apple M4 (MacBook Air, 10 cores, 32 GB), macOS 27.3.1, Swift 6.4.4,
  `swift build -c release`, OCCTSwift 4.1.0, SwiftDXF 0.7.1.

**Not measured.** An idle machine, so the wall clock; memory; a debug build on this set; pages
other than the first; and what each recovery finds for its cost on these files.

## Dimensions recovered from a DXF or a DWG

Jw_cad drawings often travel as a DXF or a DWG export. The export keeps a dimension's pieces (a
dimension line, extension lines, arrow points and a value text) but not Jw_cad's flags that say
which belong together, and it is at the size it was drawn at, not full size, with nothing that says
so. With `DrawingLoader.Options(recoversDimensions: true)` the loader runs SwiftDXF's
`Drawing.rebuildingDimensions(_:)` over the drawing it read
([#72](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/72); the rebuilder is
[SwiftDXF#37](https://github.com/SecondMouseAU/SwiftDXF/issues/37), in SwiftDXF 0.6.0) and marks its
results the way a JWW's rebuilt dimensions are marked, so the two routes agree. This package decides
nothing about dimensions itself: what is paired, what scale is inferred and what is unexplained are
SwiftDXF's.

```swift
let result = try DrawingLoader.read(
    from: url, options: .init(recoversDimensions: true, dimensionNumbers: .commaSeparatesThousands))
result.rebuiltDimensions     // one for each dimension recovered: the identity of a .dimension in result.drawing
result.inferredScales        // a chain at 1:50: [ScaleEstimate(group: "0", scale: 50, supporting: 3, contradicting: 0)]
result.inferredScale         // 50: every group with a scale agrees on it
```

- **It is off by default**, and with it off nothing changes: the pieces stay loose entities and the
  five results above are empty.
- **Each recovered dimension is a `.dimension` entity added after the entities that were read**,
  with `rebuilt` set (the identities of the entities it was built from, and the scale it was
  explained at), measuring the drawn length: `drawing.displayedMeasurement(of:)` is that times the
  scale, the value the text states. It has the identity `REBUILT:n`, and is listed in
  `rebuiltDimensions`, so a `.dimension` that is not listed there was stored in the file. The
  pieces it was built from stay in the drawing as they were, and `pieceIdentities` names them: the
  value text first, then copies of it, then the dimension line pieces, extension lines and end
  marks in the order of the drawing, or the line and the circle or arc of a diameter or radius.
- **A rebuilt linear dimension's `defPoint2` and `defPoint3` are out along its extension lines**
  (SwiftDXF 0.7.1, [SwiftDXF#59](https://github.com/SecondMouseAU/SwiftDXF/issues/59)), as far as
  each line's far end, where 0.7.0 gave its arrow points on the dimension line. An end keeps its
  arrow point where its extension line is not clear (SwiftDXF's README lists the conditions).
  `measurement`, `defPoint`, `textPosition`, `rotation` and `kind` are as before. SwiftDXF's advice
  is to take the dimension line through `defPoint`, along `rotation` (`.linear`) or parallel to
  that pair (`.aligned`), and not from `defPoint2` to `defPoint3`; this package does not work out
  the line itself. The arrow points are the pieces of kind `arrowPoint`.
- **Each of a DXF's pieces has a kind, and it is SwiftDXF's role**
  ([#111](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/111), SwiftDXF 0.7.0).
  `pieceKinds[i]` is the kind of `pieceIdentities[i]`, mapped one to one from SwiftDXF's
  `Dimension.Rebuilt.roles[i]` (`valueText`, `valueTextCopy`, `dimensionLine` and `extensionLine`
  to the same names, `endMark` to `arrowPoint`, and `circle` to the new `Piece.Kind.circle`, the
  `CIRCLE` or `ARC` a diameter or radius measures). The rebuilder chose each piece as that role,
  and this package works out no role itself; a role SwiftDXF adds stops it compiling until it is
  placed. `pieceKinds` is empty for a JWW, and for a dimension SwiftDXF gave no roles, or not as
  many roles as pieces (which its rebuild never does), so check that the counts agree before
  pairing the two:

  ```swift
  for rebuilt in recovered.rebuiltDimensions where rebuilt.pieceKinds.count == rebuilt.pieceIdentities.count {
      for (identity, kind) in zip(rebuilt.pieceIdentities, rebuilt.pieceKinds) { ... }
  }
  ```
- **A DXF's kinds are named as a JWW's are, and are not decided as a JWW's are.** A caller must
  not expect the same kind for the same piece of the same dimension on the two routes. SwiftDXF
  calls a line an extension line when it touches or crosses the dimension line at an end, at about
  17 degrees or more to it, and not part of an end mark; SwiftJWW's extension line is one that ends
  on an arrow point at any angle but parallel. A short line across the dimension line is an
  `arrowPoint` (SwiftDXF's end mark: a tick) and not an extension line, and the strokes of an open
  arrowhead are end marks only when the mark they make is the one taken for their end. An entity
  chosen as more than one thing (a polyline drawn as the dimension line and both extension lines)
  has one kind, the first of dimension line, end mark, extension line. The dimension line pieces are
  those that reach the span, so a dimension line piece of a neighbouring dimension that begins where
  this one's span ends is among them. A dimension has no fixed number of `arrowPoint`s, not two as a JWW's: an end mark is one entity or
  several, and there can be none, when extension lines alone mark the ends. The order differs as well: a JWW's `pieces` are in file order, a DXF's are
  the value text, its copies and then the drawing's order. Compare the routes by kind and
  identity, not by position. A DXF's piece has no `points`, `layer` or `elementIndex`, which are a
  JWW element's: read the entity the identity names.
- **The scale is inferred, reported and not applied.** `inferredScales` has one
  `DXF.DimensionRebuild.ScaleEstimate` for each layer group that has value texts and a credible
  scale: `group` (the `0` of a Jw_cad layer `0-E`, otherwise the layer's name), `scale` (80 for
  1:80), `supporting` (the values it explains) and `contradicting` (the values of the group that
  have a dimension line beside them and count, but that it does not explain). The drawing's lengths
  are **not** multiplied by it: a drawing at 1:80 still has them at one eightieth, and a consumer
  that wants full size multiplies by `inferredScale` itself. `inferredScale` is the one scale when
  the groups agree, which is when SwiftDXF finds no disagreement (it allows 1%): the scale of the
  group with the most supporting values, the first of equals. It is `nil` when no group has a scale
  and when they disagree.
- **Groups that disagree are a warning, not an average.** When the groups' scales differ (SwiftDXF
  warns beyond 1%) each keeps its own estimate, `inferredScale` is `nil`, and there is a
  `mixedScales` warning, `count` the number of different scales.
- **Each value it could not explain stays a loose text, and is warned of.**
  `unexplainedDimensionValues` has every one: the text as written, its position as drawn and its
  layer. SwiftDXF lists a value text that is beside a dimension line or on a layer where a dimension
  was rebuilt.
- **The warnings are one for each layer and reason, not one for each value**
  ([#110](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/110)), so a title block of thirty
  numbers is one `unexplainedDimensionValue` warning with a `count` of 30. The message gives
  SwiftDXF's reason: no dimension line, circle or arc at the stated distance, no scale for the layer
  group, an angle, a unit other than millimetres, several numbers, or a number that is not read.
  A warning of one value names the value and its place. A warning of several gives how many, on
  which layer and why, and names none: read them from `unexplainedDimensionValues`. A layer whose
  values have different reasons has a warning for each, so none claims another's; the values do not
  carry their reason, so the result does not say which of that layer's values has which. The
  warnings are in the order of the first value of each. SwiftDXF's own account of the second reason
  is "too few values in its layer group to infer a scale", and it gives it whenever it accepts no
  scale for the group, also when there are many values that do not agree, some of them on other
  layers of a Jw_cad group. So the warnings say "on a layer group for which no scale was inferred",
  of one value as of several. Folding only changes how the warnings are said: which texts are values
  and why each is unexplained are SwiftDXF's.
- **A diameter or radius symbol the geometry does not bear out** (or a radius symbol on a straight
  dimension) is a `dimensionSymbolDisagrees` warning. The dimension is the kind the geometry gives.
- **A drawing with real `DIMENSION` entities and no loose pieces gains nothing and warns of
  nothing.** A stored `.dimension` is never changed. A drawing that has real dimensions and also a
  number beside a line, such as a title block, can still have an `unexplainedDimensionValue`
  warning: that is the rebuild saying it looked at the number and could not explain it.
- **A JWW ignores the option.** SwiftJWW rebuilds its dimensions from Jw_cad's own flags and its
  scale is stated (`layerGroupScales`), so there is nothing to infer.
- **A comma in a value** is read as a decimal mark or as a thousands separator, whichever the
  geometry bears out, unless `dimensionNumbers` says how the drawing writes numbers. A Jw_cad
  export writes `10,439` for 10439: pass `.commaSeparatesThousands` for one, so a comma is never
  read the other way where the geometry cannot tell.
- **Pieces are read from the drawing's entities**, as `expandBlocks` and `skipPaperSpace` leave
  them, and are taken from the layer of the value text. Loose pieces inside a block are found only
  when the blocks are expanded (the default).
- **Limits** (SwiftDXF's, in its README): angular and ordinate dimensions are not rebuilt, nor a
  text that is not beside its dimension line (a leader), nor two scales in one layer group, and an
  arrowhead drawn as a filled `SOLID` is not used as an end mark. The recovery runs over every
  entity, and what it costs is below ([What it costs](#what-it-costs)).

### What it costs

Timed in a release build on a machine that was close to idle
([#112](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/112)). On 14 real DWGs, from none of
which it recovered a dimension (so this is the cost of looking and finding nothing), the option made
the read take 1.02 to 2.01 times as long. It was about twice as long on the two where it costs most
(20 ms more on a read of 24 ms, 62 ms more on a read of 61 ms), 1.13 to 1.17 times on eight (0.3 to
1.3 ms more) and 1.02 to 1.04 times on four (under 0.1 ms more). On the one drawing timed that
holds loose dimension pieces, a DXF that SwiftJWW wrote from the 2120 (not Jw_cad's own export), the
option recovered 29 dimensions and the read took 2.13 times as long: 36 ms against 17 ms. On
hand-made DXF text of loose dimension chains, a read took 2.5 times as long with 30 dimensions
recovered, 2.7 to 3.3 times with 120 to 1,920, 4.9 times with 7,680 and 11 times with 30,720 (0.35
ms, 1.2 to 26 ms, 178 ms and 1.8 s more).

- **Which drawings.** The 14 DWGs are in a local folder of AutoCAD DWG samples (Autodesk sample
  drawings and LibreDWG test files), read in place and not kept in this repository. The folder keeps
  only DWGs that hold at least one real `DIMENSION` entity, so each of the 14 stores its
  dimensions (5 to 74 of them) and none holds the loose pieces of a Jw_cad export. Seven are
  LibreDWG test files and not engineering drawings (`TS1.dwg` and the six `example_20xx.dwg`, which
  have the same entity counts and appear to be one drawing saved as six DWG versions), so they are
  not 14 independent samples. The 15th is `2120_from_2120j.dxf`, which **SwiftJWW wrote from the
  2120, a Jw_cad drawing, and Jw_cad did not**: it has no header (so a `unitsNotDeclared`
  warning), no stored `DIMENSION` and the loose pieces of 29 dimensions at 1:80, none unexplained.
  Jw_cad's own export of the 2120 does not exist yet
  ([#72](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/72)), and it is the one gap: a DXF or a
  DWG from Jw_cad may differ from SwiftJWW's in ways that change the cost (blocks, `MTEXT`, how
  many pieces a dimension has).
- **What was timed.** `DrawingLoader.read(from:options:)` on each file, with the option off and on,
  in one process: a warm-up read of each, then 11 reads of each, alternating, the order swapped
  every other round. It is the wall-clock time of the whole read (the file, from the system's cache,
  the format, the DWG decoding, the warnings and, with the option, the rebuild), taken with a
  monotonic clock on a thread at user-interactive priority. After those reads, "Rebuild alone"
  times `rebuildingDimensions(_:)` and `applied(to:)` on the drawing already read, 11 times. The set
  was run in 6 batches, each in a fresh process and 1.5 to 4.5 minutes apart, so each figure is the
  median of 66 reads, with their least and greatest in brackets. The 6 batches' medians agreed to
  within 1.5 to 6.9% for the reads without and with the option, and 2.5 to 9.9% for the rebuild
  alone (the largest minus the smallest, over the median). The harness is a short executable in a
  scratch package that depends on this one by path; it is not part of this repository.
- **Where.** Apple M4 (MacBook Air, 10 cores, 32 GB), macOS 27.2.1, Swift 6.4.2, `swift build -c
  release`, OCCTSwiftIO at `1977015` (`main` after v2.5.1), SwiftDXF 0.7.0 and SwiftDWG 0.3.0.
  **The machine was close to idle, not idle.** `uptime` was read before and after each batch, and
  a batch was started only when the 1-minute load average was under 6 and no compiler, linker or
  build-tool process was using more than a tenth of a core (the check looked at nothing else). The
  1-minute load average was 2.6 to 4.8 on the 10 cores at those 12 readings, and 2.7 to 4.0 for the
  hand-made drawings' passes; the 15-minute average was still falling from an unrelated build
  earlier (13 to 8.8 over the six batches). The four processes using most CPU were also listed at
  each batch's start (`ps`'s decayed average, which overstates a burst). The storage-management
  daemon was in the list at 60 to 100% in all but one, and a backup daemon at 5 to 80% in most, so
  the figures include their effect. One batch of the real drawings started with a test helper and
  three crash-reporting processes in the list at about 100%; its medians were within 7% of the
  other batches' (1.6% above on average) and it is kept. One pass of the hand-made drawings
  started with a Spotlight indexer at 184% and an unrelated app at 83%. Load matters: a trial pass
  of the 15 files, run while an unrelated build had the load average at 27 to 34 and discarded,
  read `carriage.dwg` in 70 ms without the option and 172 ms with.
- **Against the first figures of this section**, which were taken on SwiftDXF 0.6.1 and SwiftDWG
  0.2.0 on a machine at a load average of 275 to 370: the same 14 DWGs have the same entity counts,
  the reads take about half as long (`carriage.dwg` 47 ms without the option there, 24 here) and
  the ratios are the same (1.90 there and 1.85 here on `carriage.dwg`, 2.02 and 2.01 on
  `gh44-error.dwg`). Rebuild alone is 19.3 ms on `carriage.dwg` here against 39.1. SwiftDXF 0.7.0
  (the version this package asks for from v2.4.0) also gives each piece a role; the two runs differ
  in the machine's load and in both libraries' versions, so what the roles add was not separated.

| Drawing | KB | Entities | Value texts | Segments | Dimensions stored | Dimensions recovered |
|---|---:|---:|---:|---:|---:|---:|
| carriage.dwg | 241 | 2,641 | 53 | 1,648 | 74 | 0 |
| mechanical_example-imperial.dwg | 142 | 88 | 0 | 56 | 17 | 0 |
| Pulley.dwg | 58 | 98 | 0 | 70 | 14 | 0 |
| Squared Flange - Complete.dwg | 60 | 68 | 0 | 51 | 13 | 0 |
| Arbor.dwg | 104 | 497 | 8 | 517 | 25 | 0 |
| gh44-error.dwg | 576 | 5,657 | 138 | 4,553 | 55 | 0 |
| House - Deck - Complete.dwg | 54 | 206 | 0 | 394 | 5 | 0 |
| example_2000.dwg | 583 | 157 | 0 | 3,731 | 9 | 0 |
| example_2004.dwg | 188 | 157 | 0 | 3,731 | 9 | 0 |
| example_2007.dwg | 456 | 157 | 0 | 3,731 | 9 | 0 |
| example_2010.dwg | 450 | 157 | 0 | 3,731 | 9 | 0 |
| example_2013.dwg | 147 | 157 | 0 | 3,731 | 9 | 0 |
| example_2018.dwg | 149 | 157 | 0 | 3,731 | 9 | 0 |
| TS1.dwg | 418 | 24 | 0 | 12 | 6 | 0 |
| 2120_from_2120j.dxf (SwiftJWW's DXF) | 532 | 6,348 | 30 | 4,351 | 0 | 29 |

| Drawing | Without | With | Added | Ratio | Rebuild alone |
|---|---:|---:|---:|---:|---:|
| carriage.dwg | 23.6 (22.6 to 25.8) | 43.7 (41.5 to 50.8) | 20.0 | 1.85 | 19.3 (18.1 to 20.1) |
| mechanical_example-imperial.dwg | 1.29 (1.22 to 1.36) | 1.35 (1.27 to 1.45) | 0.05 | 1.04 | 0.03 (0.03 to 0.04) |
| Pulley.dwg | 2.70 (2.59 to 2.91) | 2.79 (2.68 to 2.94) | 0.09 | 1.03 | 0.05 (0.05 to 0.06) |
| Squared Flange - Complete.dwg | 2.09 (2.00 to 2.20) | 2.15 (2.06 to 2.27) | 0.07 | 1.03 | 0.04 (0.04 to 0.05) |
| Arbor.dwg | 4.87 (4.71 to 5.11) | 5.51 (5.32 to 5.85) | 0.64 | 1.13 | 0.49 (0.45 to 0.52) |
| gh44-error.dwg | 61.2 (59.0 to 64.0) | 123 (120 to 128) | 61.6 | 2.01 | 59.1 (57.5 to 61.8) |
| House - Deck - Complete.dwg | 2.12 (1.96 to 2.24) | 2.41 (2.30 to 2.54) | 0.29 | 1.13 | 0.18 (0.17 to 0.19) |
| example_2000.dwg | 7.92 (7.82 to 8.36) | 9.24 (8.98 to 9.57) | 1.31 | 1.17 | 1.25 (1.20 to 1.30) |
| example_2004.dwg | 8.07 (7.82 to 8.37) | 9.35 (8.93 to 9.79) | 1.28 | 1.16 | 1.25 (1.12 to 1.29) |
| example_2007.dwg | 8.47 (8.08 to 9.28) | 9.79 (9.50 to 10.4) | 1.32 | 1.16 | 1.26 (1.20 to 1.31) |
| example_2010.dwg | 8.25 (7.99 to 8.55) | 9.58 (9.36 to 9.99) | 1.33 | 1.16 | 1.25 (1.21 to 1.31) |
| example_2013.dwg | 7.95 (7.73 to 8.44) | 9.26 (9.03 to 9.78) | 1.31 | 1.16 | 1.27 (1.22 to 1.32) |
| example_2018.dwg | 7.97 (7.70 to 8.31) | 9.26 (8.96 to 9.74) | 1.30 | 1.16 | 1.23 (1.19 to 1.33) |
| TS1.dwg | 1.19 (1.13 to 1.25) | 1.21 (1.11 to 1.32) | 0.02 | 1.02 | 0.01 (0.01 to 0.01) |
| 2120_from_2120j.dxf (SwiftJWW's DXF) | 17.1 (16.6 to 17.7) | 36.4 (35.8 to 37.5) | 19.3 | 2.13 | 17.5 (17.1 to 18.0) |

Times are in milliseconds: median, then least to greatest of the 66 reads in brackets. KB is 1,000
bytes of the file. Entities is what the read returns, with blocks expanded. Value texts is the
number of `TEXT` and `MTEXT` whose string starts with a number (after an optional `+`, `-` or `±`,
or one of the symbols `Ø`, `∅`, `⌀`, `ø`, `Φ`, `φ`, `R`, `r`, and an optional decimal point), which
is the kind of text the recovery looks for; it was counted outside the library and is approximate
(the first run counted 52 on `carriage.dwg`, and the rule was not kept exactly).
Segments is the lines and all the edges of polylines; the rebuild indexes only the straight ones
(71 of the 3,731 in each `example_20xx.dwg`). Dimensions stored is the `.dimension` entities the
file holds; Dimensions recovered is what `rebuiltDimensions` lists with the option on. Added is the
median with minus the median without, and Ratio is the second over the first. A difference under
about 0.1 ms is inside the spread of the reads, so for those drawings Rebuild alone is the better
figure. It times `rebuildingDimensions` and `applied(to:)` on the drawing already read, which is
most of what the option adds: the loader also indexes the drawing's identities and builds the
warnings, so Added is a little larger (20.0 against 19.3 on `carriage.dwg`, 19.3 against 17.5 on the
2120). The option found values it could not explain on three DWGs (12 on `carriage.dwg`, 8 on
`Arbor.dwg`, 30 on `gh44-error.dwg`) and none on the other eleven or on the 2120; other kinds of
warning were not counted. Each value was once a warning of its own. Counted by layer and reason
([#110](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/110)) they are 2 warnings on
`carriage.dwg` (of 3 and 9 values), 1 on `Arbor.dwg` (of 8) and 2 on `gh44-error.dwg` (of 29, and of
1 value in a unit other than millimetres).

`legacy-r11/ACEB10.dwg` is left out: it is a release 11 DWG, which SwiftDWG does not read (`DWG
version AC1009 is not supported`), with the option off as well, so there is nothing to compare.

**What the cost depends on.** It is not the size of the file, and it is not the number of entities
alone: `TS1.dwg` (418 KB) adds 0.02 ms, `example_2000.dwg` (583 KB) adds 1.3 ms and
`gh44-error.dwg` (576 KB) adds 62 ms; the 2120 (6,348 entities) adds 19 ms and `gh44-error.dwg`
(5,657) 62. There are four parts. Some of what follows is from the first run of this section
(SwiftDXF 0.6.1, the busy machine) and **was not repeated**: the timing of the rebuild alone on
`example_2000.dwg`, `carriage.dwg` and `gh44-error.dwg` with parts of them made inert or moved
(one run, 9 reads of each variant), and two profiles, of `gh44-error.dwg` and of 30,720 recovered
dimensions. The milliseconds there were about twice the ones here, so the experiments are given as
fractions of each variant's own baseline. What is timed on this machine is the number texts with no
line, the tiny lines and the chains of the hand-made drawings below.

- **A pass over every line and polyline.** `example_2000.dwg`, with 3,731 polyline edges and no
  number text, takes 1.25 ms to rebuild here. With every other line and polyline left out the
  rebuild took 0.39 of its baseline, and with every fourth kept 0.27: it grows with their number
  and their vertices, not exactly in proportion.
- **A search beside each number text**, which grows with how many there are and how much linework is
  near each. In `carriage.dwg` the rebuild took 0.28 of its baseline with its number texts moved
  away from the lines, 0.58 with every other one kept and 0.49 with every fourth kept, which was 0.5
  to 0.7 ms a text on the busy machine. A number text with no line near it is cheap: a
  hand-made drawing of 16,000 of them (random four-digit numbers, height 2.5, over 1,000 by 600)
  and no lines adds 56 ms here, 3.5 microseconds each (4,000 add 14 ms, the same each), and its
  read goes from 43 ms to 99 ms.
- **Small shapes close together grow faster than their number.** The rebuild groups the shapes no
  larger than twice the median height of the number texts, to find arrowheads, ticks and dots. In
  `gh44-error.dwg` 4,263 of the 5,657 entities are that small: its rebuild took 0.05 of its
  baseline with those left out, and still 0.98 with its 138 number texts moved away, and a profile
  put 92% of it in that grouping. In the hand-made drawings below, tiny lines spread over
  the area cost nearly in proportion to their number (net of the 3.3 ms that the 100 chains cost
  alone, 1.7 microseconds a line at 1,000, 2.6 at 16,000 and 2.9 at 64,000: 190 ms in all), and
  packed into one corner they grow much faster (3.4 microseconds a line at 1,000, 10 at 16,000 and
  34 at 64,000: 2.2 s in all).
- **Thousands of recovered dimensions grow faster than their number.** Choosing each text's
  dimension compares it with every dimension chosen so far, which a profile on the busy machine put
  at 93% of the time once 30,720 are recovered. The option adds 10 to 12 microseconds for each
  dimension recovered up to 480, 14 at 1,920, 23 at 7,680 and 60 at 30,720.

The hand-made drawings are DXF text, not real drawings: chains of three loose dimensions at 1:50
(1,000, 1,500 and 750), each with its dimension line, four extension lines and three value texts,
one chain to a 100 by 60 cell of a square grid (the form of `Support/LooseDimensionDXF.swift`), read
with the same harness, a warm-up read and then 5 reads of each in each of 3 passes (the 15 reads'
median is given; the passes' medians differ by under 10%), except the two drawings of number texts
only, which were in the last 2 passes (10 reads). In the second table the drawing is 100
of those chains (a 10 by 10 grid, 1,000 by 600) with unrelated lines of length 1 added at random,
which is under the 5 that the rebuild counts as small here (twice the median number text height of
2.5): over the whole area, or all inside the 100 by 60 corner that holds the first chain. Added
includes the recovery of the 100 chains themselves, about 3.3 ms (from the first table, between 120
and 480 dimensions). Some
dimensions are not recovered once unrelated lines are among the chains (their values are reported
as unexplained), so the dimensions recovered are in brackets (300 are there to recover).

| Chains | Entities | Dimensions recovered | Without | With | Added | Ratio |
|---:|---:|---:|---:|---:|---:|---:|
| 10 | 80 | 30 | 0.23 | 0.59 | 0.35 | 2.5 |
| 40 | 320 | 120 | 0.74 | 1.98 | 1.24 | 2.7 |
| 160 | 1,280 | 480 | 2.84 | 8.22 | 5.38 | 2.9 |
| 640 | 5,120 | 1,920 | 11.3 | 37.5 | 26.2 | 3.3 |
| 2,560 | 20,480 | 7,680 | 45.2 | 224 | 178 | 4.9 |
| 10,240 | 81,920 | 30,720 | 182 | 2,014 | 1,832 | 11.1 |

| Tiny lines added | Entities | Added, spread over the area (recovered) | Added, packed into the corner (recovered) |
|---:|---:|---:|---:|
| 1,000 | 1,800 | 4.97 (300) | 6.66 (298) |
| 4,000 | 4,800 | 11.0 (300) | 24.5 (295) |
| 16,000 | 16,800 | 44.2 (298) | 172 (294) |
| 64,000 | 64,800 | 190 (242) | 2,193 (294) |

**What it means.** On these 14 real drawings, the largest of 5,657 entities, where it recovered
nothing, turning the option on added at most 62 ms to a read and at most about doubled it. On the
2120, where it recovered 29 dimensions, it doubled the read, from 17 ms to 36 ms. For a drawing like
these, a caller who reads one at a time for its dimensions pays at most about the read's own time
again (at most 62 ms here). A caller who reads many drawings and does not want the dimensions
should leave it off, as it is by default: the cost does not depend on a dimension being found, and
where number texts sit among dense linework it is of the order of the read's own time. For a
drawing much larger than these, time one read both ways before turning it on in a pipeline: none of
these figures is a bound for it, and the hand-made drawings that reach the two cases that grow
faster than the entity count (thousands of small shapes close together, thousands of dimensions
recovered) cost 1.8 to 2.2 s. These figures do not call for more than this note. Nothing in them
asks for a time budget, a way to cancel the recovery or a change of default, because no real
drawing reached either case. If one does, the grouping and the comparison are SwiftDXF's, so a slow
drawing is a SwiftDXF issue and not this package's.

**Not timed.** Jw_cad's own export of the 2120, the file of the acceptance of
[#72](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/72), which does not exist yet; the DXF
SwiftJWW wrote of the 2120 stands in for it above and is not the same file. No other real DXF, and
no real drawing with more than 29 recovered dimensions was timed. What the roles of SwiftDXF 0.7.0
cost on their own was not separated from the rest of the rebuild (see above). The experiments that
make parts of a drawing inert or moved, and the two profiles, in "What the cost depends on" were
not repeated on this machine.

## `DrawingWarning`

What a read dropped or assumed, as data. Each has a `kind`, and where they concern one, a `type`,
a `layer` and a `count`, and a `message`.

A kind is added in a minor release, so switch over `kind` with a `default`: a `switch` without one
stops compiling when a kind is added. The first added since v2.0.0 is `dimensionSymbolDisagrees`,
in v2.3.0; `mixedPage` and `pagesNotRead` came with PDF, `undecodedText` in v2.7.0, `fitted`
in v2.9.0, and `tangentsNotUsed` with [#137](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/137).

| Kind | Meaning |
|---|---|
| `skippedEntities` | Entities of a type with no entity form, or that SwiftDWG does not decode, were not read, by type and layer. For a DWG the `type` is the DXF's name (a `VIEWPORT`, not SwiftDWG's `NOT_DECODED_VIEWPORT`) and the `layer` is the one SwiftDWG read from the entity; an entity whose layer it could not read is on layer `0`, as in a DXF, so `0` can also mean unknown. Before this package took SwiftDWG 0.3, `layer` was `nil` for a DWG. A PDF page has these for what it does not draw: `FILL`, `IMAGE`, `TEXT`, `PAGE BORDER` and `SHADING` ([above](#what-is-not-drawn)). |
| `unreadable` | The reader found something it could not read, so it is not in the drawing: an entity, a table record or a block, by `type` (`LINE`, `LAYER`, `BLOCK_RECORD`, `OBJECT` for one with no readable type). A DWG only; counts once for each reference that expanded the block; blocks left unexpanded are counted too. |
| `paperSpaceEntities` | Entities flagged as paper space were read, or left out when asked, by `type`. A DWG's viewports are named `VIEWPORT` here too. |
| `missingBlock`, `blockCycle`, `blockNestingTooDeep` | A reference names a block the file does not define; a block contains itself; nesting went past the limit. |
| `notTransformed`, `unsupportedExtrusion`, `extrusionNotApplied` | An entity a non-uniform scale could not carry was dropped; references with an extrusion not along z were expanded flat; entities with such an extrusion were read as if it were along z. |
| `expansionTruncated` | Block expansion stopped at its size limit. |
| `unitsNotDeclared` | The file declares no length unit. A JWW never has it: SwiftJWW's DXF text declares millimetres. |
| `emptyDrawing` | Nothing was read: `drawing.entities` is empty. A drawing whose only content is the attribute values of its block references is empty here, because `DrawingLoader` leaves an attribute on its reference (`drawing.references[i].attributes`); `ShapeLoader` reads it as `TEXT` and says `.noEdges` for it instead, which is the one place the two loaders' warnings differ besides the shapes-path kinds. |
| `scaleNotStated` | A JWW layer group that holds part of the drawing states no usable scale, so it was read at drawn size. `layer` is the group's layer-name prefix (`0-`). Every PDF read has one, with no `layer`: no scale is read from a PDF, so it is at the size of the sheet. |
| `mixedScales` | The layer groups have different scales. For a JWW, each is at its own full size. For a DXF or a DWG read with `recoversDimensions`, their inferred scales disagree: each keeps its own, none is averaged and the drawing is not scaled. `count` is the number of different scales. |
| `noEdges` | Entities were read but no edge comes of them, so `ShapeLoader` does not have them: `TEXT` (also `MTEXT` and an attribute's value), `DIMENSION`, `HATCH`, `LEADER`, `TOLERANCE`, `SOLID`, `WIPEOUT`, `3DFACE`, by `type` and `layer`. The shapes path only (`ShapeLoader`, `DXFLoader.load`, `DWGLoader`, `JWWLoader`): `DrawingLoader` gives the entities, so it never has one. An entity in an expanded block counts once for each reference. |
| `degenerate` | Drawable geometry with no size made no edge, so `ShapeLoader` does not have it: a `LINE` with equal end points in x and y (z is not used), a `CIRCLE` or `ARC` with no positive radius, a polyline with no vertices (`POLYLINE`) or a segment between equal points (a closed polyline that repeats its first vertex is not counted), an `ELLIPSE` with no major axis or no sweep, a `SPLINE` with no size (one point, or every point the same). By `type` and `layer`; `count` is entities, but segments of a polyline. The shapes path only. |
| `notBuilt` | Geometry with a size made no edge because OCCT would not make one (a `LINE` with an infinite coordinate), so it is not in the compound; `count` is entities, segments of a polyline or pieces of a fit. With no `type`, `count` edges were made and OCCT could not join them into a compound, so none is returned. The shapes path only. |
| `fitted` | An `ELLIPSE` or `SPLINE` whose own curve OCCT would not build (or built as something other than SwiftDXF evaluates) is **in the compound** as lines and circular arcs fitted to it, by `type` and `layer`, `count` the entities, with a message that says so; a spline OCCT's B-spline refuses, such as one whose interior knot repeats more than its degree, is one. It was counted in `notBuilt` until [#135](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/135). A piece of the fit that OCCT makes no edge of is still `notBuilt`. The shapes path only. |
| `tangentsNotUsed` | An open `SPLINE` of fit points alone stores an end tangent that did not shape its edge, so it is **in the compound** as the curve through its fit points alone, by `layer`, `count` the entities. Its knots are of a kind that is not built (square root, uniform over three points or more, bit 256), or the curve could not be solved or failed a check. The shapes path only. See [ShapeLoader](ShapeLoader.md#end-tangents-of-a-fit-point-spline). |
| `unexplainedDimensionValue` | A dimension value that is not a `.dimension` in the drawing; it stays a loose text. A JWW's (SwiftJWW could not pair it with arrow points, or its record stores no measured points), or, for a DXF or a DWG read with `recoversDimensions`, a text SwiftDXF's rebuild looked at and could not explain, with the reason in the message. A JWW has one per value. A DXF or a DWG has one per `layer` and reason, `count` the number of values ([#110](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/110)). Every value and its position are in `unexplainedDimensionValues`. |
| `mixedPage` | A PDF page has images and a drawing together; the images are not read. `count` is the number of images, and the message says how much of the page they cover. |
| `pagesNotRead` | A PDF has more pages than the one read; `count` is the number not read. |
| `undecodedText` | Strings of a JWW hold bytes that are not CP932, and were read with `U+FFFD` where such a byte stood; their other characters are kept. `count` is the number of strings. A layer or group name counts too, though it does not reach the drawing. |
| `dimensionSymbolDisagrees` | A DXF or a DWG read with `recoversDimensions`: a diameter or radius symbol in a recovered dimension's value that its geometry does not bear out, or a radius symbol on a straight dimension. The dimension is the kind the geometry gives. One per value, with its `layer`. |

A DWG's skipped records are classified with SwiftDWG's own `DWG.SkippedKind` (`Sources/OCCTSwiftIO/Drawing/DrawingLoader+Skipped.swift`),
so this package holds no copy of a prefix or a table name. `NOT_DECODED_<type>` is `skippedEntities`
and `paperSpaceEntities` for `<type>`. `UNREADABLE_<type>`, `UNREADABLE_OBJECT` and the five tables'
records (`DWG.unreadableTableTypes`: `LAYER`, `LTYPE`, `STYLE`, `DIMSTYLE`, `BLOCK_RECORD`) are
`unreadable`, worded as entities, objects or table records. A name that is none of SwiftDWG's is
a type SwiftDXF does not model, as for a DXF. The classification is a `switch` with no default, so a
case SwiftDWG adds stops this package compiling until it is placed.
