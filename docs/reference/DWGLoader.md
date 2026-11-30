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
    public let warnings: [String]
}
```

Each read records the bytes it came from, so a drawing can be traced back to them. `warnings` has one
line for each type of entity or record the reader could not read, and one for a result with no
entities. `DrawingLoader` reports those two as data, in `DrawingWarning` (`.unreadable`,
`.emptyDrawing`), and the entities with no entity form as `.skippedEntities`; here they are in
`drawing.skipped`.

## Supported DWG versions

What SwiftDWG reads, from its README: R2000 to R2018 (`AC1015`, `AC1018`, `AC1021`, `AC1024`,
`AC1027`, `AC1032`), checked against AutoCAD's own DXF of the same drawings. R14 (`AC1014`) is read
for simple entities. R13 is written and has never been run, and R12 and earlier are not read:
`DWG.Error.unsupportedVersion`.

What survives is what SwiftDXF models, so a DWG gives the same entity cases as a DXF. Entity types
SwiftDXF does not model, and polyface and polygon meshes, are counted as skipped. SwiftDWG 0.2.0
does not decode `ATTRIB` or `ATTDEF` (its sources hold only the object-type names), so a DWG's
attributes are not in the drawing; a DXF's are, onto the reference and the block. SwiftDWG `main`
decodes them (unreleased; see below).

## Limits that matter to a caller

This is the one account of SwiftDWG's limits in this repository. The README, the doc comments on
`DWGLoader` and `DrawingLoader`, `CLAUDE.md` and the OKF components page point here and do not
repeat it. The source is SwiftDWG's own README (its Limits section, as of 0.2.0); check it when
SwiftDWG is upgraded.

From v2.0.1 `Package.swift` requires SwiftDWG `.upToNextMinor(from: "0.2.0")`, so a fresh resolve
takes 0.2.x and never a 0.3, which is adopted on purpose and not by a resolve (v2.0.0 asks
`from: "0.2.0"` and is not capped). SwiftDWG `main` as of 2026-11-30
(a23bfc0, unreleased) differs from the 0.2.0 this page describes: its skipped records are named
`NOT_DECODED_<type>` and carry their layer, and it decodes `ATTRIB`, `TOLERANCE` and `WIPEOUT`. What
that changes here is measured in the changelog entry "SwiftDWG is capped below 0.3.0 for now".

- **Unreadable records.** An entity SwiftDWG cannot read is left out and counted; a table record
  (layer, line type, text style, dimension style) or block it cannot read is left out and counted,
  and entities on a lost layer read as layer `0`. A 2D or 3D polyline with a vertex that cannot be
  read is dropped whole, not kept a point short. `DrawingLoader` reports each as a
  `DrawingWarning` of kind `.unreadable`.
- **Skipped entities carry no layer.** SwiftDWG writes the entities it does not model, and the ones it
  could not read, as bare records, so SwiftDXF counts them on layer `0` (on the layer of the `INSERT`
  in a block that was expanded), whatever their layer was. `DrawingWarning.layer` is `nil` for a DWG.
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
