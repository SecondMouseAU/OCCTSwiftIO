---
title: DWGLoader
parent: API Reference
---

# DWGLoader

Reads DWG, AutoCAD's native drawing format, into the same SwiftDXF entity model
`DXFLoader.readEntities` returns. The reading is done by
[SwiftDWG](https://github.com/SecondMouseAU/SwiftDWG), a Swift reader that runs in process: there is
no tool to build, no subprocess and no environment variable, and it is not limited to macOS.

`import OCCTSwiftIO` also brings SwiftDWG's `DWG` namespace into scope (`DWG.Error`, `DWG.Version`,
`DWG.read`), as it does SwiftDXF's `DXF`. To read any of DXF, DWG and JWW through one call, use
`DrawingLoader.read(from:options:)`.

## `DWGLoader.readEntities(from:options:)`

```swift
public static func readEntities(
    from url: URL, options: DXF.ReadOptions = .init()
) throws -> Conversion
```

- **Parameters:** `url`, the DWG file. `options`, SwiftDXF's block-reference and paper-space options.
- **Returns:** a `Conversion`.
- **Throws:** `DWG.Error`: `.notADWG` (the bytes do not start like a DWG), `.unsupportedVersion`
  (a release SwiftDWG does not read), `.truncated` or `.invalid` (damage to the file's structure,
  which includes a layer, line type, text style, dimension style or block table whose control
  object cannot be read). An entity or table record that cannot be read does not throw: it is left
  out and reported in `warnings`.
- **Example:**
  ```swift
  do {
      let conversion = try DWGLoader.readEntities(from: dwgURL)
      for entity in conversion.drawing.entities { /* same cases as a DXF read */ }
      print(conversion.sourceVersion)   // AC1032
      print(conversion.readerVersion)   // SwiftDWG's release, such as 0.3.0
  } catch let error as DWG.Error {
      print(error)                      // "DWG version AC1009 is not supported"
  }
  ```

## `DWGLoader.Conversion`

```swift
public struct Conversion: Sendable {
    public let drawing: DXF.Drawing
    public let sourceSHA256: String    // lowercase hex
    public let sourceVersion: String   // DWG version code, e.g. AC1032
    public let readerVersion: String   // SwiftDWG's release, e.g. 0.3.0
    public let warnings: [String]
}
```

Each read records the bytes it came from, so a drawing can be traced back to them, and the release of
SwiftDWG that read them (`DWG.readerVersion`,
[#54](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/54)), so a changed result can be traced to
a changed reader. `DrawingLoader` records the same in `source.readerVersion`. It is a constant in
SwiftDWG's source, so a build of a SwiftDWG commit between two releases reports one of the two and
not the commit. SwiftDXF parses what SwiftDWG writes, and its release is not recorded.

`warnings` has one line for each type of entity or record the reader could not read, and one for a
result with no entities. `DrawingLoader` reports those two as data, in `DrawingWarning`
(`.unreadable`, `.emptyDrawing`), and the entities with no entity form, or that SwiftDWG does not decode, as
`.skippedEntities`; here they are in `drawing.skipped`, and `DWG.SkippedKind(typeName:)` tells which
is which: SwiftDWG names a type it does not decode `NOT_DECODED_<type>` (a `VIEWPORT` is
`NOT_DECODED_VIEWPORT`), and a warning names it `VIEWPORT`.

## Supported DWG versions

What SwiftDWG reads, from its README: R2000 to R2018 (`AC1015`, `AC1018`, `AC1021`, `AC1024`,
`AC1027`, `AC1032`), checked against AutoCAD's own DXF of the same drawings. R14 (`AC1014`) is read
for simple entities. R13 is written and has never been run, and R12 and earlier are not read:
`DWG.Error.unsupportedVersion`.

What survives is what SwiftDXF models, so a DWG gives the same entity cases as a DXF. Entity types
SwiftDXF does not model, and those SwiftDWG does not decode (a `VIEWPORT`, `IMAGE`, `3DSOLID`,
`MLINE`, `MESH`, `MULTILEADER`, a proxy entity, polyface and polygon meshes), are counted as skipped.
SwiftDWG 0.3 decodes `ATTRIB` and `ATTDEF`, so a DWG's attributes are on its references and its
attribute definitions on its blocks, as a DXF's are (SwiftDWG 0.2 did not, and `anonymous-names.dwg`
read as empty), and `TOLERANCE` and `WIPEOUT`. SwiftDWG 0.2 wrote the last two as bare records,
which SwiftDXF 0.6 and later read as a tolerance with no text at the origin and a wipeout that is a
unit square; SwiftDWG 0.3 gives them the content AutoCAD's DXF of the same drawing has.

## Limits that matter to a caller

This is the one account of SwiftDWG's limits in this repository. The README, the doc comments on
`DWGLoader` and `DrawingLoader`, `CLAUDE.md` and the OKF components page point here and do not
repeat it. The source is SwiftDWG's own README (its Limits section, as of 0.3.0); check it when
SwiftDWG is upgraded.

`Package.swift` requires SwiftDWG `from: "0.4.0"`, with no minor cap, on purpose (v2.5.0). The floor
is 0.4.0 because it writes the end tangents and the knot bits of a spline the DWG keeps as fit
points, which `ShapeLoader` builds the spline with
([#137](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/137)); on 0.3.0 they do not arrive.
It was 0.3.0 because `DrawingLoader` classifies a DWG's skipped records with `DWG.SkippedKind`, which 0.2.x
does not have. `from:` on a 0.x package takes every later 0.y on a fresh resolve (and stops below
1.0.0), and the `switch` over `DWG.SkippedKind` has no default, so a SwiftDWG minor that adds a case
stops this package compiling on a fresh resolve until the case is placed: that is a consequence of the
decision and not a defect. What
0.3 changed here, measured, is in the changelog entry for v2.5.0 (#118); the entry "SwiftDWG is capped
below 0.3.0 for now" (v2.0.1) is what was known of it before it was released.

- **Unreadable records.** An entity SwiftDWG cannot read is left out and counted; a table record
  (layer, line type, text style, dimension style) or block it cannot read is left out and counted,
  and entities on a lost layer read as layer `0`. A 2D or 3D polyline with a vertex that cannot be
  read is dropped whole, not kept a point short. `DrawingLoader` reports each as a
  `DrawingWarning` of kind `.unreadable`.
- **Skipped entities carry their layer, and `0` can mean unknown.** SwiftDWG 0.3 writes the layer of an
  entity it does not decode on its record, so a `.skippedEntities` warning has the layer the entity
  is on (SwiftDWG 0.2 wrote none, so SwiftDXF counted every one on layer `0`, and `DrawingWarning.layer`
  was `nil` for a DWG). An entity whose layer SwiftDWG could not read is counted on layer `0`
  by SwiftDXF, as in a DXF, and in a block that was expanded on the layer of the `INSERT`, so `0`
  is not proof that the entity is on layer `0`. On the R2000 and R2018 AutoCAD sample drawings the
  types, layers and counts equal those of AutoCAD's DXF of the same drawing, apart from a polyface
  mesh, which a DXF holds as a `POLYLINE`.
- **A corrupt file** ends in a `DWG.Error`, or in a drawing that counts what it lost. SwiftDWG's
  README says it is not meant to stop the process with a trap or to never return, and that memory is
  bounded by the sizes the file declares. That is checked by inverting single bytes of sampled files:
  in SwiftDWG's committed drawings every byte of the file header and one in 1,009 of the rest, and,
  on a developer machine, in the AutoCAD sample drawings the first 1,280 bytes and some 250 more of
  each. It is not proved for every byte of every file, so a file found to trap or hang is a SwiftDWG
  bug to report. This repository's `DWGDamagedFileTests` repeats the check on two of its fixtures,
  also by sampling. The reader runs in this process, unlike the converter it replaces; a pipeline
  that reads DWGs it does not trust may want to run it out of process.
- **Splines** that AutoCAD stored as fit points only come back with fit points and no control points.
  `ShapeLoader` builds an open one with the end tangents and knots the file states
  ([ShapeLoader](ShapeLoader.md#end-tangents-of-a-fit-point-spline)): SwiftDWG 0.4.0, the floor,
  writes group 70 with 1024 and the knot bit (a file older than R2013 as chord length), the
  tangents where they are not zero, and the fit tolerance (group 44, which SwiftDXF does not
  read).
- **Leader hook lines** have the vertices the DWG holds, not the extra vertex AutoCAD adds in its DXF.
- **True colours.** An entity's true colour comes with the palette index AutoCAD chose. A layer's
  does not, so its index is the nearest one in RGB, which AutoCAD picks differently now and then.
- **Three or more unreadable entities in one block, before R2004.** The ones that cannot be read are
  counted and the others kept, but what lies between two unreadable ones is found by its owner, in
  handle order, so a block's drawing order can be lost there. An entity whose own header cannot be
  read, between two other unreadable ones, is neither kept nor counted.
- **Text before R2007** is decoded from the code pages SwiftDWG has a table for and read as
  Windows-1252 otherwise, so text in another code page can come out wrong.
- Anonymous block names keep their DWG numbers; AutoCAD's DXF renumbers them. Performance has not
  been measured.

## Licence and credits

SwiftDWG is MIT. It is a Swift port of the DWG reader in [ACadSharp](https://github.com/DomCR/ACadSharp)
(MIT) together with the Open Design Alliance's published specification of the format; it says so, and
is not a clean-room implementation. Its `NOTICE.md` has the acknowledgements and the ACadSharp licence
text. LibreDWG (GPL) is not used.
