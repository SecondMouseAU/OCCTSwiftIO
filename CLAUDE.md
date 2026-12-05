# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repo state

`v0.1.0` is the spin-out of file-I/O concerns from [OCCTSwiftTools](https://github.com/gsdali/OCCTSwiftTools) per [OCCTSwiftTools#12](https://github.com/gsdali/OCCTSwiftTools/issues/12). The point: headless consumers (Scripts, PadCAM CLI, batch pipelines) shouldn't drag in `OCCTSwiftViewport` transitively just to load a STEP file.

Load-bearing types in `Sources/OCCTSwiftIO/`:

- `DrawingLoader`: DXF / DWG / JWW → one `DrawingResult` (SwiftDXF `DXF.Drawing`, `DrawingSource`, `DrawingWarning`s, and its rebuilt dimensions with the pieces each was built from and the kind of each, unexplained dimension values and layer group scales). The one entry point for 2D drawing import; format sniffed from the bytes, blocks expanded by default, a JWW at full size. With `Options.recoversDimensions` (off by default) a DXF or DWG's loose dimension pieces are recovered too, with the scale they imply (#72).
- `DWGLoader`: DWG → `DXF.Drawing`, read in process by [SwiftDWG](https://github.com/SecondMouseAU/SwiftDWG) (no subprocess, no tool to build). Re-exports SwiftDWG's `DWG` namespace; a bad file throws `DWG.Error`.
- `ShapeLoader`: STEP / IGES / STL / OBJ / BREP / manifest → `ShapeLoadResult` (shapes + colors + AP242 metadata, **no bodies**). DXF, DWG and JWW load as one compound of edges, with blocks expanded and `warnings`.
- `ExportManager`: OBJ / PLY / STEP / BREP / glTF / GLB writers.
- `CADBodyMetadata`: pure-data type (face/edge/vertex pick indices). Produced by `OCCTSwiftTools.CADFileLoader.shapeToBodyAndMetadata` on the bridge side; lives here so the type itself doesn't carry a Viewport dep.
- `ScriptManifest`: Codable manifest format for the script harness.
- `ImportProgressClosure`: closure-backed `OCCTSwift.ImportProgress` for one-shot use.
- `DirectoryWatcher`: kqueue-backed file/directory change notifications, on every Darwin
  platform (`#if canImport(Darwin)`, [#98](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/98)). Ported from `OCCTSwiftViewport`'s demo-app
  `ScriptWatcher.swift` into a public, dependency-free type ([#42](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/42)).

## Architectural position

```
OCCTSwiftAIS          (depends on Tools)
       ↑
OCCTSwiftTools        (bridge: Shape ↔ ViewportBody, depends on IO + Viewport)
   ↑       ↑
   |   OCCTSwiftViewport  (Metal renderer)
   |
OCCTSwiftIO           ← this repo
       ↑
OCCTSwift             (B-Rep kernel)
```

**Hard rule: no Viewport dependency in this package.** That's the entire point. If you need to produce a `ViewportBody`, do it in `OCCTSwiftTools` (the bridge layer one floor up).

## Build & test

```bash
swift build
OCCT_SERIAL=1 swift test --parallel --num-workers 1                    # MUST run serially
OCCT_SERIAL=1 swift test --parallel --num-workers 1 \
    --filter ShapeLoaderTests/t_stepRoundTripProducesShapes             # single test
```

`OCCT_SERIAL=1` + serial workers is **required**: known NCollection container-overflow race in OCCT on arm64 macOS. Inherited from OCCTSwift; do not "fix".

`--filter` takes a regex over the test ID; use the Swift type name of the `@Suite` (e.g. `ShapeLoaderTests`), not the suite's display string.

## Behaviors worth knowing

These are non-obvious from type signatures and easy to get wrong:

- **AP242 metadata is STEP-only.** `ShapeLoadResult.dimensions / geomTolerances / datums` are populated only when loading STEP files via `Document.load`. Non-STEP formats (STL / OBJ / BREP / IGES) always return empty arrays; that's not a bug to fix, it's the format limitation.
- **`loadRobust` only differs for STL and IGES.** Those formats often ship with gaps that the basic importer can't close, so the robust path runs sewing/healing. For STEP / OBJ / BREP, `loadRobust` is identical to `load`.
- **Multi-shape export auto-numbers files.** `ExportManager.export(shapes:format:to:)` writes one file per shape when given >1 shape, inserting an index before the extension (`out.glb` → `out.0.glb`, `out.1.glb`, ...). Callers that expected a single combined file will be surprised.
- **A DXF or DWG through `ShapeLoader` is a compound of edges, with its block references expanded and its warnings in `ShapeLoadResult.warnings`.** `CADFileFormat.dwg` reads the DWG as `DXFLoader` reads a DXF: lines, arcs, circles, ellipses, polylines and splines become edges, text, dimensions, hatches, leaders, tolerance frames, solid fills, wipeouts and 3D faces have none, and each is counted in a `.noEdges` warning (the `.noEdges` item below). Both are read with `DXF.ReadOptions(expandBlocks: true, expandAttributes: true)` (`DXFLoader.shapeReadOptions`), as `DrawingLoader` reads them but for the attributes, so the geometry in an `INSERT` is in the compound (#70: on four real DWGs 8 to 44 % of the curves were in blocks). `warnings` is `DrawingLoader.warnings(...)` for the same read, and then the `.noEdges` warnings, so the two loaders say the same thing about a file but for that kind (and an `.emptyDrawing` that attribute values on empty blocks make untrue on the shapes path); a test pins that. JWW goes through the same step (next item). Other formats leave it empty. A bad file throws `DWG.Error`. Use `DrawingLoader` for the entities.
- **A JWW comes back at full size, with the dimensions SwiftJWW rebuilds (#67).** `DrawingLoader.readJWW` (shared by `DrawingLoader` and `JWWLoader`, so `ShapeLoader` agrees) asks SwiftJWW's `DXFWriter` for `fullSize` and `recoversDimensions`: each element is multiplied by its own layer group's scale, layers are named `<group>-<layer>` in hex (`0-E`), and loose dimension pieces with Jw_cad's flags become `DIMENSION`s. What the DXF text cannot carry comes from the writer's report and the `JWW.Drawing`: `rebuiltDimensions` (matched by handle, which survives SwiftDXF's parse as the identity), each with its `pieces` (#77, #90: the report's `recoveredDimensionPieces` for the handle, each piece's `kind` mapped one to one from SwiftJWW's `Role`, so nothing here decides dimension line against extension line; a test on the real drawings checks every piece against `recoveringDimensions()`), `unexplainedDimensionValues` (the report's unmatched texts by element index, plus the values of dimension records with no measured points, which a file older than 4.20 has and the writer leaves loose), `layerGroupScales` (the report's `appliedScales`). Every position is multiplied by the report's `appliedScales` for the element's group and every layer is named by `DXFWriter.layerName`, so nothing here copies the writer's scale rule or layer naming; the one copy left is `LayerGroupScale.layerNamePrefix`, which a test holds to `DXFWriter.layerName`. A group states no usable scale when the factor applied differs from the scale it states. The `SOLID` warning counts fills inside blocks as `unreadable` counts (#81): once per placement when blocks are expanded (`expandingBlocks().solidCount`, run only when a block holds a fill), once per block definition when not (`skippedSolidCount`, and the message says how many are in block definitions). A negative-sweep elliptical arc was written as the rest of the ellipse until SwiftJWW 1.5.0 (SwiftJWW#23). SwiftJWW's DXF text has had a `HEADER` since 2.0.0 (#90): `$INSUNITS` 4, so a JWW declares millimetres and has no `unitsNotDeclared` warning, and `$ACADVER`, so `drawing.version` is the DXF's and `source.version` is the JWW's own (`jww.version`): read the second for a JWW, never the first. The DXF's version is `AC1009` in SwiftJWW 2.0.0 and `AC1015` (R2000) from 2.1.0, so it is `AC1015` on every SwiftJWW this package resolves (2.2.0 and later), and 2.1.0 moved every handle in the text and puts `*Model_Space` and `*Paper_Space` first in `drawing.blocks`; the handles are still matched by identity against the report of the same call, and a test holds only that `drawing.version` starts with `AC`.
- **A DXF's or DWG's loose dimensions are recovered only when asked, by SwiftDXF's rebuilder, and marked as a JWW's are (#72).** `DrawingLoader.Options.recoversDimensions` (default `false`; `dimensionNumbers` says how the drawing writes a comma, `nil` lets the geometry choose) runs `DXF.Drawing.rebuildingDimensions(_:)` over the drawing as read and adds what it rebuilds with `DXF.DimensionRebuild.applied(to:)` (`DrawingLoader+RecoveredDimensions.swift`). What is paired, which scale is inferred and what is unexplained are SwiftDXF's decisions; nothing here works out a dimension, a role or a scale (SwiftDXF#37 put the rebuilder there on purpose, so a missing capability is a SwiftDXF issue and not code here). The marking is the JWW's: `rebuiltDimensions` lists the identity of each added `.dimension` (`REBUILT:n`), so a `.dimension` not listed was stored in the file; `unexplainedDimensionValues` and `.unexplainedDimensionValue` warnings say each value SwiftDXF could not explain, with its reason. SwiftDXF's `scalesDisagree` is the `.mixedScales` warning and its `symbolDisagrees` is `.dimensionSymbolDisagrees`; the three `Warning` cases and six `Reason` cases are switched with no default, so a new one stops this package compiling until it is placed. Three differences from the JWW route, each on purpose: **(1)** the scale is **inferred and not applied**: `inferredScales` (SwiftDXF's `ScaleEstimate`: group, scale, `supporting`, `contradicting`) and `inferredScale` (the loader's verdict from SwiftDXF's own `scalesDisagree`: the best supported group's scale when none is raised, else `nil`) are offered, and the drawing's lengths stay as drawn, where a JWW is multiplied out and has `layerGroupScales`; **(2)** a rebuilt dimension's pieces are `RebuiltDimension.pieceIdentities`, entity identities in SwiftDXF's order (value text, its copies, then the drawing's order), and `RebuiltDimension.pieceKinds` is the kind of each, index aligned (#111): SwiftDXF 0.7.0's `Dimension.Rebuilt.roles` mapped one to one by a `switch` with no default (`DrawingLoader+RecoveredDimensions.swift`; `endMark` is `.arrowPoint`, `circle` is `Piece.Kind.circle`, which SwiftJWW has no counterpart for), so a role SwiftDXF adds stops this package compiling until it is placed, and `pieceKinds` is empty when SwiftDXF gives no roles or not as many as pieces, never guessed. The names are SwiftJWW's but **the rules are not**: SwiftDXF calls a line an extension line when it touches or crosses the dimension line at an end at about 17 degrees or more, and a short line across it an end mark, where SwiftJWW's ends on an arrow point at any angle but parallel, so the two routes need not give the same kind to the same piece, and the order differs too (compare by kind and identity, not position). `pieces` (a JWW's, with `kind`, `points`, `layer` and `elementIndex`) stays empty for a DXF: those are a JWW element's, and nothing here invents them for an entity, so read the entity the identity names; **(3)** a JWW ignores the option, since SwiftJWW rebuilds from Jw_cad's flags. A drawing with real `DIMENSION`s and no loose pieces gains nothing, but a number beside a line (a title block) is still an `.unexplainedDimensionValue` warning, which is SwiftDXF's own behaviour on real drawings. The tests that need Jw_cad's own export of the 2120 (acceptance 1 of #72) read it from `OCCTSWIFTIO_RECOVERY_DRAWING` (a DWG or DXF) and `OCCTSWIFTIO_RECOVERY_JWW`, and are skipped when unset.
- **A STEP assembly loads as its leaves.** `ShapeLoader` returns one entry per leaf solid (or part), placed as in the assembly, and not the root compound as well: `Document.shapesWithColors()` returns both, which drew every triangle twice (#41). A compound that is the only thing in the file is the model and is kept.
- **Color is only carried by STEP.** STL / OBJ / BREP / IGES all return `color: nil` per shape; `shapesWithColors` still pairs them, but the color slot is empty.
- **Progress callbacks fire off the main thread.** `ImportProgressClosure` runs on whatever thread the importer used (usually a background thread under the async API). UI updates must hop to `@MainActor` explicitly.
- **The shapes path warns of what it read and made no edge of (#91).** `DXFLoader.shapes(of:layersKnown:)` counts each `TEXT`, `DIMENSION`, `HATCH`, `LEADER`, `TOLERANCE`, `SOLID`, `WIPEOUT` and `3DFACE` by type and layer in a `.noEdges` warning (`NoEdgeTally`, `DXFLoader+NoEdges.swift`), and the drawable geometry that made none in `.degenerate` (no size, including a fit with no pieces) or `.notBuilt` (OCCT would not make an edge, or could not join them) (`DroppedTally`, `DXFLoader+Dropped.swift`), after `DrawingLoader`'s own warnings; `DrawingLoader` never gives these kinds, because it returns the entities. Every `return`/`continue` in `shapes(of:)` that makes no edge must count it; `keep(_:type:layer:)` does that for an edge OCCT refuses. A new `DXF.Entity` case does not compile in either switch until it is placed. `shapeReadOptions` sets `expandAttributes` so a block's visible attribute values are counted as `TEXT`; SwiftDXF 0.6 keeps an `ATTDEF` on its block and an `ATTRIB` on its reference otherwise. Tests that compare the two loaders' warnings filter out the three kinds (`DrawingWarning.isShapesPathOnly` in the tests).
- **A DWG's warnings differ from a DXF's.** SwiftDWG's skipped entities carry no layer, so `DrawingWarning.layer` is `nil` for a DWG (`layersKnown: false`). An `UNREADABLE_<type>` entry in `skipped` surfaces as a `.unreadable` warning (type without the prefix), never as `.skippedEntities`; the prefix and the five table names are copied from SwiftDWG's README into `DrawingLoader+Skipped.swift`, so check them when SwiftDWG is upgraded (it is capped at 0.2.x in `Package.swift`; the cap and what moving it needs are in the `docs/CHANGELOG.md` entry "SwiftDWG is capped below 0.3.0 for now"). A damaged control object or a release SwiftDWG does not read (R12 and earlier) throws `DWG.Error` from `DWGLoader` and `DrawingLoader`, as does a non-DWG from `DWGLoader` (from `DrawingLoader` only when the file is named `.dwg`, else `LoadError.unrecognizedFormat`); it is not wrapped. SwiftDWG runs in this process; its limits, and what a corrupt file can do, are in `docs/reference/DWGLoader.md` (the one account of them: do not restate them here).
- **`DirectoryWatcher` is compiled on every Darwin platform (#98).** kqueue and `DispatchSource` file-system objects are Darwin's, not the Mac's, so the file is gated `#if canImport(Darwin)`; it was `#if os(macOS)`, which left iOS without the type. Compiled for the iOS Simulator SDK, the library and the test target (arm64), and never run on iOS: no simulator runtime was installed, and an app's sandboxed container is the only place it would watch there. The tests (`#if canImport(Darwin)` too, but for the `/dev/fd` descriptor-leak test, which is `#if os(macOS)`) run on macOS only, as CI does. tvOS and visionOS were not compiled: on their Simulator SDKs the build stops at OCCT's xcframework, which has no slice for them, so the package does not build there whatever `DirectoryWatcher`'s gate says.

## Platform floor

`Package.swift` pins `.iOS(.v18)`, `.macOS(.v15)`, `.visionOS(.v1)`, `.tvOS(.v18)`, matching OCCTSwiftTools so consumers using both don't have to reconcile. Could in principle relax to OCCTSwift's (15.0/12.0) since IO has no Viewport dep, but the practical consumer set lives at the Tools floor. `DirectoryWatcher` compiles on every platform the floor declares (it was macOS-only until #98), but the package as a whole does not build for the tvOS and visionOS Simulator SDKs, because OCCT's xcframework has no slice for them (see `DirectoryWatcher` above).

## Conventions cribbed from OCCTSwift

- **License**: LGPL 2.1 (matches OCCT / OCCTSwift / OCCTSwiftTools).
- **Swift**: tools-version 6.1, language mode `.v6`.
- **Tests**: Swift Testing (`@Suite` / `@Test` / `#expect`). Swift Testing **does not short-circuit**: never `#expect(x != nil); #expect(x!.isValid)`. Always `if let x { #expect(x.isValid) }`.
- **Test names must not shadow API method names** used inside the body; runner gets confused. Prefix `t_` or use descriptive English.
- **Versioning (pre-1.0)**: tiny additive features = patch bump. Minor for new public API surface. Free to break; document in `docs/CHANGELOG.md`.
- **Release pattern**: every shipped version commits + pushes + tags + creates a GitHub release with notes from CHANGELOG.

## What is explicitly out of scope

- Anything that produces `ViewportBody`. That's `OCCTSwiftTools`.
- Selection / picking / dimension widgets. That's `OCCTSwiftAIS` (two layers up).
- Headless ray tracing: use CADRays separately.
- Linux / Windows / Android / watchOS.

## Ecosystem context

- `~/Projects/OCCTSwift/CLAUDE.md`: kernel project conventions (this repo follows them).
- `~/Projects/OCCTSwiftTools/CLAUDE.md`: sibling that wraps this package with the bridge layer.
