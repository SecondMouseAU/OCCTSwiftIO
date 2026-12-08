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
| `recoversDimensions` | `false` | Recover the dimensions a DXF or a DWG keeps as loose pieces, and the scale they imply ([#72](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/72)). Off by default because it is an inference. It also adds time: 1.0 to 2.0 times the read on 14 real DWGs where it recovered nothing, 2.4 times and more on hand-made drawings where it did (see [What it costs](#what-it-costs)). A JWW and a PDF ignore it. See [Dimensions recovered from a DXF or a DWG](#dimensions-recovered-from-a-dxf-or-a-dwg). |
| `dimensionNumbers` | `nil` | How the drawing writes numbers, which the recovery needs to read a comma in a value: `.commaSeparatesThousands` (Jw_cad: `10,439` is 10439), `.commaIsDecimalMark` (`0,125` is 0.125) or `.plain`. `nil` lets the geometry choose. Used only with `recoversDimensions`. |
| `pdfPage` | `nil` | The page of a PDF to read, from 1. `nil` reads the first page that is not empty ([which page](#which-page)). The other formats ignore it. |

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
}
```

For a DXF and a DWG read with the default options, and for a PDF, all five are empty
(`inferredScale` is `nil`), and `layerGroupScales` is empty for all three: only a JWW states its
scales. The initialiser takes the last four as defaulted parameters.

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
the DXF text it is read through: `drawing.version` is the release SwiftJWW declares there (`AC1015`
from SwiftJWW 2.1.0, `AC1009` in 2.0.0), and `source.version` is the one to record. For a PDF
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

OCCTSwiftPDF has no read of one page alone: asking for page N interprets pages 1 to N. Without
`pdfPage` the search reads 1 page, then 2, 4 and so on until one is not empty.

### The size is the sheet's

The drawing is in **millimetres on the upright sheet** (`drawing.insUnits` is 4): the lower left
corner of the crop box is the origin and the page's `/Rotate` is applied. It is **not at full
size**: a part drawn at 1:50 comes in at one fiftieth. No scale is read from a PDF or inferred, and
`recoversDimensions` does nothing to one, so every PDF read has a `scaleNotStated` warning.

### What comes out

- A stroked path is `.line` and `.polyline` entities for its straight runs and a degree-3 `.spline`
  for each Bezier curve. **A PDF has no circle**: one is usually four splines.
  `entity.fitted(tolerance:)` turns a spline into lines and arcs; OCCTSwiftPDF's
  `fittedDrawing()`, which recovers whole circles, is not what `DrawingLoader` calls.
- A run of text with characters is a `.text`, also text drawn invisibly. Its characters come from
  the PDF's fonts, checked against PDFKit; a character nothing could decode is U+FFFD.
- A layer is an optional content group's name, else `0`. A layer the PDF's default view turns off
  (a watermark, often) has `isOff` set, and its entities are read like any other. Groups are told
  apart by name only, so two of one name are off together; a group named `0` that is off leaves
  layer `0` on when the page also draws something that is in no group (a filled-only path is not
  drawn, so it does not count).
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

- `.raster` to OCCTSwiftPDF: images cover at least half of it and fewer than 200 segments are
  painted. This holds even when a few lines or an OCR text layer are on it.
- `.mixed` (images over a quarter of it or more) and giving no entities but invisible text, such as
  an OCR layer, or none at all. Some real scans are this and not `.raster`: bitmap sheets printed as
  71 strips of image with 284 painted segments.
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

Timed in a release build ([#112](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/112)). On 14
DWGs the option made the read take about twice as long on the two where it costs most (43 ms and
130 ms more) and 1.0 to 1.2 times as long on the other twelve (under 4 ms more). No dimension was
recovered in any of the 14, so this is the cost of looking and finding nothing. Where it does
recover dimensions it costs more: on hand-made DXF text of loose dimension chains, the only such
drawings timed, a read took 2.4 times as long with 30 dimensions recovered, 2.6 to 3.1 times with
120 to 1,920, 4.8 times with 7,680 and 10.7 times with 30,720 (0.7 ms, 3 to 55 ms, 385 ms and
4.0 s more).

- **Which drawings.** The folder keeps only DWGs that hold at least one real `DIMENSION` entity, so
  each of the 14 stores its dimensions and none holds the loose pieces of a Jw_cad export. Seven
  are LibreDWG test files and not engineering drawings (`TS1.dwg` and the six `example_20xx.dwg`,
  which have the same entity counts and appear to be one drawing saved as six DWG versions), so
  they are not 14 independent samples.
- **What was timed.** `DrawingLoader.read(from:options:)` on each DWG in OCCTDesignLoop's
  `drawingfiles/dwg-samples` (Autodesk sample drawings and LibreDWG test files), with the option off
  and on, in one process: a warm-up read of each, then 11 reads of each, alternating, the order
  swapped every other round. It is the wall-clock time of the whole read: the file, the format, the
  DWG decoding, the warnings and, with the option, the rebuild. The set was run in 8 passes about
  three minutes apart. In the table, "min" is the least of the 8 passes' least times and "median" is the
  median of the 8 passes' medians; the passes' medians differed from one another by 11 to 22% (the
  largest minus the smallest, over the median).
- **Where.** Apple M4 (MacBook Air, 10 cores, 32 GB), macOS 27.2.1, Swift 6.4.2, `swift build -c
  release`, OCCTSwiftIO at `898b22b` (the commit tagged v2.3.0), SwiftDXF 0.6.1, SwiftDWG 0.2.0.
  **Not re-timed on SwiftDXF 0.7.0**, which this package asks for from v2.4.0: its rebuild also
  gives each piece a role, and what that adds to the figures here was not measured.
  **The machine was busy with unrelated builds the whole time** (a load average of 275 to 370 on its
  10 cores; the timing thread ran at user-interactive priority), so the milliseconds are
  probably higher than a quiet machine gives. No pass of the whole set was made on a quiet machine;
  an earlier 5-run pass of the two costly drawings, started when the 1-minute load average was about
  16 (read from `uptime` just before; the pass did not record it), gave 27.7 ms without and 54.3 ms
  with on `carriage.dwg`, and 71.6 and 143.3 ms on `gh44-error.dwg`, about 0.6 of the figures below
  with the same ratio. Take the ratios and the dependence below as the finding, and the
  milliseconds as high for this machine.

| Drawing | KB | Entities | Value texts | Segments | Without (min / median) | With (min / median) | Added | Ratio | Rebuild alone |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| carriage.dwg | 241 | 2,641 | 52 | 1,648 | 42.8 / 47.3 | 81.5 / 89.9 | 42.5 | 1.90 | 39.1 |
| mechanical_example-imperial.dwg | 142 | 88 | 0 | 56 | 2.01 / 2.21 | 2.11 / 2.45 | 0.25 | 1.11 | 0.07 |
| Pulley.dwg | 58 | 98 | 0 | 70 | 4.72 / 5.07 | 4.88 / 5.31 | 0.24 | 1.05 | 0.11 |
| Squared Flange - Complete.dwg | 60 | 68 | 0 | 51 | 3.52 / 3.96 | 3.64 / 4.20 | 0.23 | 1.06 | 0.10 |
| Arbor.dwg | 104 | 497 | 8 | 517 | 8.66 / 9.16 | 9.86 / 11.0 | 1.81 | 1.20 | 0.99 |
| gh44-error.dwg | 576 | 5,657 | 138 | 4,553 | 114.3 / 127.5 | 231.0 / 257.4 | 129.9 | 2.02 | 126.7 |
| House - Deck - Complete.dwg | 54 | 206 | 0 | 394 | 3.56 / 4.13 | 4.04 / 4.75 | 0.62 | 1.15 | 0.41 |
| example_2000.dwg | 583 | 157 | 0 | 3,731 | 14.4 / 16.1 | 16.9 / 19.1 | 2.91 | 1.18 | 2.67 |
| example_2004.dwg | 188 | 157 | 0 | 3,731 | 14.5 / 16.2 | 17.0 / 18.7 | 2.51 | 1.15 | 2.65 |
| example_2007.dwg | 456 | 157 | 0 | 3,731 | 14.8 / 16.9 | 17.4 / 20.2 | 3.37 | 1.20 | 2.67 |
| example_2010.dwg | 450 | 157 | 0 | 3,731 | 14.6 / 16.8 | 17.1 / 19.7 | 2.85 | 1.17 | 2.75 |
| example_2013.dwg | 147 | 157 | 0 | 3,731 | 14.2 / 16.1 | 16.7 / 18.9 | 2.81 | 1.17 | 2.65 |
| example_2018.dwg | 149 | 157 | 0 | 3,731 | 14.2 / 16.0 | 16.7 / 18.3 | 2.30 | 1.14 | 2.61 |
| TS1.dwg | 418 | 24 | 0 | 12 | 1.86 / 2.17 | 1.90 / 2.17 | 0.00 | 1.00 | 0.02 |

Times are in milliseconds, and KB is 1,000 bytes of the file. Entities is what the read returns, with
blocks expanded. Value texts is the number of `TEXT` and `MTEXT` whose string starts with a number
(after an optional `+`, `-` or `±`, or one of the symbols `Ø`, `∅`, `⌀`, `ø`, `Φ`, `φ`, `R`, `r`), which is the kind of text the recovery
looks for; it was counted outside the library and is approximate. Segments is the lines and all the
edges of polylines; the rebuild indexes only the straight ones (71 of the 3,731 in each
`example_20xx.dwg`). Added is the median with minus the median without, and Ratio is the second over
the first. A difference under about 0.5 ms is inside the spread between passes, so for those
drawings Rebuild alone is the better figure. It times `rebuildingDimensions` and `applied(to:)` on
the drawing already read, which is most of what the option adds: the loader also indexes the
drawing's identities and builds the warnings, so Added is somewhat larger (42.5 against 39.1 on
`carriage.dwg`). The option found values it could not explain on three (12 on `carriage.dwg`, 8 on
`Arbor.dwg`, 30 on `gh44-error.dwg`) and none on the other eleven; other kinds of warning were not
counted. Each value was then a warning of its own. Counted by layer and reason
([#110](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/110)) they are 2 warnings on
`carriage.dwg` (of 3 and 9 values), 1 on `Arbor.dwg` (of 8) and 2 on `gh44-error.dwg` (of 29, and of
1 value in a unit other than millimetres).

`legacy-r11/ACEB10.dwg` is left out: it is a release 11 DWG, which SwiftDWG does not read (`DWG
version AC1009 is not supported`), with the option off as well, so there is nothing to compare.

**What the cost depends on.** From timing SwiftDXF 0.6.1's rebuild alone on these drawings with
parts of them made inert or moved (one run, 9 reads of each variant, so its figures differ a little
from Rebuild alone in the table: 43 ms against 39.1 for `carriage.dwg`, 135 against 126.7 for
`gh44-error.dwg`; leaving texts out can also shift the median text height, which sets the rebuild's
grid), from the hand-made drawings below, and from a profile of the two costly cases. It is not the
size of the file, and it is not the number of entities alone: `TS1.dwg`
(418 KB) adds nothing measurable, `example_2000.dwg` (583 KB) adds 3 ms and `gh44-error.dwg` (576 KB)
adds 130 ms. There are four parts:

- **A pass over every line and polyline.** `example_2000.dwg`, with 3,731 polyline edges and no
  number text, takes 2.8 ms to rebuild, 1.1 ms with every other line and polyline left out and
  0.75 ms with every fourth kept: it grows with their number and their vertices, not exactly in
  proportion.
- **A search beside each number text**, which grows with how many there are and how much linework is
  near each. In `carriage.dwg` the rebuild takes 43 ms; with its 52 number texts moved away from the
  lines it takes 12 ms, with every other one kept 25 ms and with every fourth 21 ms, which is 0.5 to
  0.7 ms a text. A number text with no line near it is cheap: 16,000 of them in a drawing with no
  lines add 110 ms, 7 microseconds each.
- **Small shapes close together grow faster than their number.** The rebuild groups the shapes no
  larger than twice the median height of the number texts, to find arrowheads, ticks and dots. In
  `gh44-error.dwg` 4,263 of the 5,657 entities are that small: its rebuild takes 135 ms, 7 ms with
  those left out, and still 132 ms with its 138 number texts moved away, and a profile puts 92% of it
  in that grouping. In the hand-made drawings below, tiny lines spread over the area cost in
  proportion to their number, and packed into one corner they grow faster than that.
- **Thousands of recovered dimensions grow faster than their number.** Choosing each text's
  dimension compares it with every dimension chosen so far, which a profile puts at 93% of the time
  once 30,720 are recovered. It is 23 microseconds a dimension up to 480 recovered, 28 at 1,920, 50
  at 7,680 and 131 at 30,720.

The hand-made drawings are DXF text, not real drawings: chains of three loose dimensions at 1:50
(1,000, 1,500 and 750), each with its dimension line, four extension lines and three value texts,
one chain to a 100 by 60 cell of a square grid (the form of `Support/LooseDimensionDXF.swift`), read
with the same harness, 5 reads of each, one pass, on the same busy machine. In the second table the
drawing is 100 of those chains (a 10 by 10 grid, 1,000 by 600) with unrelated lines of length 1 added
at random, which is under the 5 that the rebuild counts as small here (twice the median number text
height of 2.5): over the whole area, or all inside the 100 by 60 corner that holds the first chains.

| Chains | Entities | Dimensions recovered | Without | With | Added |
|---:|---:|---:|---:|---:|---:|
| 10 | 80 | 30 | 0.51 | 1.21 | 0.70 |
| 40 | 320 | 120 | 1.68 | 4.44 | 2.76 |
| 160 | 1,280 | 480 | 6.58 | 17.7 | 11.2 |
| 640 | 5,120 | 1,920 | 25.9 | 80.5 | 54.6 |
| 2,560 | 20,480 | 7,680 | 102 | 486 | 385 |
| 10,240 | 81,920 | 30,720 | 417 | 4,450 | 4,033 |

| Tiny lines added | Entities | Added, spread over the area | Added, packed into the corner |
|---:|---:|---:|---:|
| 1,000 | 1,800 | 10.6 | 13.9 |
| 4,000 | 4,800 | 23.2 | 49.1 |
| 16,000 | 16,800 | 92.4 | 351 |
| 64,000 | 64,800 | 391 | 4,671 |

**What it means.** On these 14 drawings, the largest of 5,657 entities, where it recovered nothing,
turning the option on added at most 130 ms to a read and at most about doubled it. Where it recovers
dimensions the read took 2.4 to 3.1 times as long on the hand-made drawings, up to 1,920 dimensions.
Neither is a bound for a larger drawing: the rebuild grows faster than the number of entities where
thousands of small shapes sit close together or thousands of dimensions are recovered, as the
hand-made drawings show, and no larger real drawing and no real drawing with loose pieces was timed.

**Not timed.** Jw_cad's own export of the 2120, the file of the acceptance of
[#72](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/72): it was not readable where this was
measured, and the DXFs SwiftJWW writes of its pieces need the 2120 JWW, which is not in the
repository. No real DXF was timed (the hand-made drawings are DXF), and the cost of recovering
dimensions was seen only on the hand-made drawings, since none of the 14 DWGs gave one.

## `DrawingWarning`

What a read dropped or assumed, as data. Each has a `kind`, and where they concern one, a `type`,
a `layer` and a `count`, and a `message`.

A kind is added in a minor release, so switch over `kind` with a `default`: a `switch` without one
stops compiling when a kind is added. The first added since v2.0.0 is `dimensionSymbolDisagrees`,
in v2.3.0; `mixedPage` and `pagesNotRead` came with PDF.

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
| `degenerate` | Drawable geometry with no size made no edge, so `ShapeLoader` does not have it: a `LINE` with equal end points in x and y (z is not used), a `CIRCLE` or `ARC` with no positive radius, a polyline with no vertices (`POLYLINE`) or a segment between equal points (a closed polyline that repeats its first vertex is not counted), an `ELLIPSE` or `SPLINE` that SwiftDXF's fit gives no pieces for. By `type` and `layer`; `count` is entities, but segments of a polyline. The shapes path only. |
| `notBuilt` | Geometry with a size made no edge because OCCT would not make one (a `LINE` with an infinite coordinate); `count` is entities, segments of a polyline or pieces of a fit. With no `type`, `count` edges were made and OCCT could not join them into a compound, so none is returned. The shapes path only. |
| `unexplainedDimensionValue` | A dimension value that is not a `.dimension` in the drawing; it stays a loose text. A JWW's (SwiftJWW could not pair it with arrow points, or its record stores no measured points), or, for a DXF or a DWG read with `recoversDimensions`, a text SwiftDXF's rebuild looked at and could not explain, with the reason in the message. A JWW has one per value. A DXF or a DWG has one per `layer` and reason, `count` the number of values ([#110](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/110)). Every value and its position are in `unexplainedDimensionValues`. |
| `mixedPage` | A PDF page has images and a drawing together; the images are not read. `count` is the number of images, and the message says how much of the page they cover. |
| `pagesNotRead` | A PDF has more pages than the one read; `count` is the number not read. |
| `dimensionSymbolDisagrees` | A DXF or a DWG read with `recoversDimensions`: a diameter or radius symbol in a recovered dimension's value that its geometry does not bear out, or a radius symbol on a straight dimension. The dimension is the kind the geometry gives. One per value, with its `layer`. |

A DWG's skipped records are classified with SwiftDWG's own `DWG.SkippedKind` (`Sources/OCCTSwiftIO/Drawing/DrawingLoader+Skipped.swift`),
so this package holds no copy of a prefix or a table name. `NOT_DECODED_<type>` is `skippedEntities`
and `paperSpaceEntities` for `<type>`. `UNREADABLE_<type>`, `UNREADABLE_OBJECT` and the five tables'
records (`DWG.unreadableTableTypes`: `LAYER`, `LTYPE`, `STYLE`, `DIMSTYLE`, `BLOCK_RECORD`) are
`unreadable`, worded as entities, objects or table records. A name that is none of SwiftDWG's is
a type SwiftDXF does not model, as for a DXF. The classification is a `switch` with no default, so a
case SwiftDWG adds stops this package compiling until it is placed.
