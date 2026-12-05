---
title: DrawingLoader
parent: API Reference
---

# DrawingLoader

One entry point for 2D drawing import. It reads a DXF, a DWG or a JWW and returns one
`DrawingResult`, so a consumer neither picks a reader nor branches on the file extension.

## `DrawingLoader.read(from:options:)`

```swift
public static func read(from url: URL, options: Options = .init()) throws -> DrawingResult
```

- **Parameters:** `url`, the file. `options`, see below.
- **Returns:** a `DrawingResult`.
- **Throws:** `DrawingLoader.LoadError.unrecognizedFormat` when the file is none of the three;
  `DWG.Error` for a DWG that cannot be read (`.unsupportedVersion`, `.truncated`, `.invalid`, and
  `.notADWG` for a file named `.dwg` whose bytes are not one); the reader's own error for a DXF or a
  JWW. SwiftDWG runs in this process; a corrupt DWG is meant to end in `DWG.Error` and not to trap
  or hang, which is checked by sampling and not proved (see [DWGLoader](DWGLoader.md)).

The format is told from the file's bytes (`DrawingFormat.sniff`): JWW, then a DWG (`AC` and four
digits, whatever the release), then a DXF. The file extension is consulted only when the bytes say
nothing, so a DXF named `.dwg` is read as a DXF. DXF is read by SwiftDXF, DWG by
[SwiftDWG](https://github.com/SecondMouseAU/SwiftDWG) (see [DWGLoader](DWGLoader.md)), and JWW by
SwiftJWW and passed through its DXF writer, at full size and with the dimensions it rebuilds (see
[JWW](#jww) below). A DXF and a DWG are read as they are stored, at the size they were drawn at;
with `recoversDimensions` the dimensions they keep as loose pieces are recovered too (see
[Dimensions recovered from a DXF or a DWG](#dimensions-recovered-from-a-dxf-or-a-dwg)).

## `DrawingLoader.Options`

| Option | Default | Meaning |
|---|---|---|
| `expandBlocks` | `true` | Flatten block references into the entities, hatches and leaders. Each expanded entity's identity records the references it came through. |
| `skipPaperSpace` | `false` | Leave paper-space entities out, as a model-space read does. |
| `recoversDimensions` | `false` | Recover the dimensions a DXF or a DWG keeps as loose pieces, and the scale they imply ([#72](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/72)). Off by default because it is an inference; a JWW ignores it. See [Dimensions recovered from a DXF or a DWG](#dimensions-recovered-from-a-dxf-or-a-dwg). |
| `dimensionNumbers` | `nil` | How the drawing writes numbers, which the recovery needs to read a comma in a value: `.commaSeparatesThousands` (Jw_cad: `10,439` is 10439), `.commaIsDecimalMark` (`0,125` is 0.125) or `.plain`. `nil` lets the geometry choose. Used only with `recoversDimensions`. |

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

For a DXF and a DWG read with the default options all five are empty (`inferredScale` is `nil`),
and `layerGroupScales` is always empty: only a JWW states its scales. The initialiser takes the
last four as defaulted parameters.

```swift
extension DrawingResult {
    public struct RebuiltDimension: Sendable, Equatable {
        public var identity: DXF.Identity     // of the .dimension entity in drawing
        public var pieces: [Piece]            // a JWW's: the loose elements it was built from, in file order
        public var pieceIdentities: [DXF.Identity]  // a DXF's or DWG's: the entities it was built from, no roles
        public init(identity: DXF.Identity, pieces: [Piece] = [], pieceIdentities: [DXF.Identity] = [])

        public struct Piece: Sendable, Equatable {
            public enum Kind: String, Sendable, Equatable {
                case valueText, valueTextCopy, arrowPoint, dimensionLine, extensionLine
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
its `format` (`.dxf`, `.dwg`, `.jww`) and the format's own `version`: `$ACADVER` for a DXF and the
version code for a DWG (both like `AC1032`), the file version for a JWW (`700`). For a JWW that is
the JWW's own version, not the `$ACADVER` of the DXF text it is read through: `drawing.version` is
the release SwiftJWW declares there (`AC1015` from SwiftJWW 2.1.0, `AC1009` in 2.0.0), and
`source.version` is the one to record.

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
  ([#77](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/77)), so a consumer can check what was
  paired without the `JWW.Drawing`. A piece has a `kind`: the `valueText`, a `valueTextCopy` (the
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
  an `unexplainedDimensionValue` warning.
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
  value text first, then the dimension line pieces, extension lines and end marks, or the circle or
  arc.
- **A DXF's pieces have no roles.** A JWW's `RebuiltDimension.pieces` say which line is the
  dimension line and which an extension line, because SwiftJWW's recovery decides it and says so.
  SwiftDXF's rebuild gives only the identities in a fixed order, so `pieces` is empty for a DXF or
  a DWG and `pieceIdentities` is empty for a JWW, and this package does not work the roles out
  itself.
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
- **Each value it could not explain stays a loose text with a warning.** `unexplainedDimensionValues`
  has the text as written, its position as drawn and its layer, and there is an
  `unexplainedDimensionValue` warning for each whose message gives SwiftDXF's reason: no dimension
  line, circle or arc at the stated distance, a layer group with too few values to infer a scale,
  an angle, a unit other than millimetres, several numbers, or a number that is not read. SwiftDXF
  lists a value text that is beside a dimension line or on a layer where a dimension was rebuilt.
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
  entity, so it adds to the time of a large drawing.

## `DrawingWarning`

What a read dropped or assumed, as data. Each has a `kind`, and where they concern one, a `type`,
a `layer` and a `count`, and a `message`.

A kind is added in a minor release, so switch over `kind` with a `default`: a `switch` without one
stops compiling when a kind is added. The first added since v2.0.0 is `dimensionSymbolDisagrees`,
in v2.3.0.

| Kind | Meaning |
|---|---|
| `skippedEntities` | Entities of a type with no entity form were not read, by type and layer. `layer` is `nil` for a DWG, which does not tell it. |
| `unreadable` | The reader found something it could not read, so it is not in the drawing: an entity, a table record or a block, by `type` (`LINE`, `LAYER`, `BLOCK_RECORD`, `OBJECT` for one with no readable type). A DWG only; counts once for each reference that expanded the block; blocks left unexpanded are counted too. |
| `paperSpaceEntities` | Entities flagged as paper space were read, or left out when asked. |
| `missingBlock`, `blockCycle`, `blockNestingTooDeep` | A reference names a block the file does not define; a block contains itself; nesting went past the limit. |
| `notTransformed`, `unsupportedExtrusion`, `extrusionNotApplied` | An entity a non-uniform scale could not carry was dropped; references with an extrusion not along z were expanded flat; entities with such an extrusion were read as if it were along z. |
| `expansionTruncated` | Block expansion stopped at its size limit. |
| `unitsNotDeclared` | The file declares no length unit. A JWW never has it: SwiftJWW's DXF text declares millimetres. |
| `emptyDrawing` | Nothing was read. |
| `scaleNotStated` | A JWW layer group that holds part of the drawing states no usable scale, so it was read at drawn size. `layer` is the group's layer-name prefix (`0-`). |
| `mixedScales` | The layer groups have different scales. For a JWW, each is at its own full size. For a DXF or a DWG read with `recoversDimensions`, their inferred scales disagree: each keeps its own, none is averaged and the drawing is not scaled. `count` is the number of different scales. |
| `noEdges` | Entities were read but no edge comes of them, so `ShapeLoader` does not have them: `TEXT` (also `MTEXT` and an attribute's value), `DIMENSION`, `HATCH`, `LEADER`, `TOLERANCE`, `SOLID`, `WIPEOUT`, `3DFACE`, by `type` and `layer`. The shapes path only (`ShapeLoader`, `DXFLoader.load`, `DWGLoader`, `JWWLoader`): `DrawingLoader` gives the entities, so it never has one. An entity in an expanded block counts once for each reference. |
| `degenerate` | Drawable geometry with no size made no edge, so `ShapeLoader` does not have it: a `LINE` with equal end points in x and y (z is not used), a `CIRCLE` or `ARC` with no positive radius, a polyline with no vertices (`POLYLINE`) or a segment between equal points (a closed polyline that repeats its first vertex is not counted), an `ELLIPSE` or `SPLINE` that SwiftDXF's fit gives no pieces for. By `type` and `layer`; `count` is entities, but segments of a polyline. The shapes path only. |
| `notBuilt` | Geometry with a size made no edge because OCCT would not make one (a `LINE` with an infinite coordinate); `count` is entities, segments of a polyline or pieces of a fit. With no `type`, `count` edges were made and OCCT could not join them into a compound, so none is returned. The shapes path only. |
| `unexplainedDimensionValue` | A dimension value that is not a `.dimension` in the drawing; it stays a loose text. A JWW's (SwiftJWW could not pair it with arrow points, or its record stores no measured points), or, for a DXF or a DWG read with `recoversDimensions`, a text SwiftDXF's rebuild looked at and could not explain, with the reason in the message. One per value, with its `layer`; the value and position are in `unexplainedDimensionValues`. |
| `dimensionSymbolDisagrees` | A DXF or a DWG read with `recoversDimensions`: a diameter or radius symbol in a recovered dimension's value that its geometry does not bear out, or a radius symbol on a straight dimension. The dimension is the kind the geometry gives. One per value, with its `layer`. |

The `unreadable` kind reads the names SwiftDWG documents in its README: the `UNREADABLE_` prefix, and
`LAYER`, `LTYPE`, `STYLE`, `DIMSTYLE` and `BLOCK_RECORD` as the tables whose records it counts.
SwiftDWG does not export them, so `Sources/OCCTSwiftIO/Drawing/DrawingLoader+Skipped.swift` holds a
copy: check it against SwiftDWG's README when moving to a new release. A table it does not know is
worded as entities.
