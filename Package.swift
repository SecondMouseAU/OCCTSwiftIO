// swift-tools-version: 6.1

import PackageDescription
// Every dependency resolves from its published URL. NEVER from a `../<name>` sibling.
//
// The old helper preferred a sibling checkout when one existed, so the fleet would share the
// single OCCT.xcframework instead of each repo extracting its own (SecondMouseAU/ecosystem#8).
// The saving is real but bought in the wrong currency: a path dependency carries no version
// requirement, so SwiftPM compiles whatever happens to be checked out in that sibling and drops
// the pin from Package.resolved entirely. Committing that lockfile makes the repo unresolvable
// from any clean checkout, which is CI and every new clone.
//
// Not hypothetical: PadCAM's `main` was unresolvable for exactly this reason and nobody noticed,
// because everyone builds with siblings present. Four incidents in two days built stale sibling
// source (ecosystem#48), and four OCCTParts branches shipped a Package.resolved with every
// occtswift pin stripped, caught by a review bot reading the diff rather than by any check
// (ecosystem#51).
//
// Measured, which is what settles it: the artifact DOWNLOAD is already shared, in
// ~/Library/Caches/org.swift.swiftpm/artifacts, so a URL-resolved build reports
// "Fetched ... from cache" and touches no network. Sibling resolution only ever saved the
// per-project EXTRACTION, about 594 MB in .build/artifacts/. That is disk worth paying for a
// lockfile that means what it says, and it is separately recoverable by sharing the extraction
// (symlink or APFS clone) without substituting source at all.
//
// Ed's rule, 2026-08-20: nothing resolves locally except binaries, and the binary is already
// shared by the artifact cache. The helper is kept rather than reverted to a bare
// `.package(url:)` so the call sites stay identical across the fleet.
func occtDep(_ name: String, from version: String) -> Package.Dependency {
    .package(url: "https://github.com/SecondMouseAU/\(name).git", from: Version(version)!)
}
func meshDep(_ name: String, from version: String) -> Package.Dependency {
    .package(url: "https://github.com/SecondMouseAU/\(name).git", from: Version(version)!)
}

let package = Package(
    name: "OCCTSwiftIO",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "OCCTSwiftIO",
            targets: ["OCCTSwiftIO"]
        ),
        // Pure-Swift mesh I/O (no OCCT). The 3D-mesh formats live here so OCCT-free consumers (e.g. the
        // raw-mesh reconstruction ingest) can read them without dragging in the kernel.
        .library(
            name: "MeshIO",
            targets: ["MeshIO"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/SecondMouseAU/OCCTSwift.git", from: "4.0.2"),  // ≥4.0.2: fixes only, no API change and the same kernel as 4.0.1: calls that ended the process now return (edgesInFace(at:) and commonEdges(with:) on a cone apex or sphere pole, a second FilletBuilder or ChamferBuilder build(), Document.referenceArray(tag:) on an unset slot: OCCTSwift#3594, #3588, #3582) and a fillet or chamfer builder builds again after reset() (#3588). Nothing in this package's Sources or tests calls any of them, so the floor is raised to take the fixes and not for a source change. ≥4.0.1: the kernel downloads of earlier releases were deleted (OCCTSwift#3577). 4.0.0 was the first stable 4.x. A range with no pre-release bound never resolves a pre-release, and the kernel assets now live on non-semver tags (kernel-8.0.2-c1), so the exact pins that existed because the v4.0.0-kernel.N tags sorted above the betas are no longer needed. ≥4.0.0: no source change since the beta.6 requirement. The package builds with no deprecation warning and all 205 tests pass unmodified against v4.0.0 (OCCT 8.0.2, kernel-8.0.2-c1), run serially as CLAUDE.md requires (185 in 22 suites and 20 in 3), so none of the breaks in OCCTSwift's docs/SEMVER.md#v400 beyond the GD&T fold below reaches this repo's call sites. OCCTSwift 4.0.0 folds the untyped GD&T family (DimensionInfo, GeomToleranceInfo, DatumInfo) into Document.Dimension, Document.GeomTolerance and Document.Datum (OCCTSwift#996), which ShapeLoadResult exposes, so this is source-breaking here too. The other 4.0.0 breaks have no call sites in this repo. ≥3.0.0: Rule 2 major on a small surface (docs/SEMVER.md#v300); OCCT itself does not move, the kernel stays 8.0.1 rebuilt as v3.0.0-kernel.1 to carry two patches the v2.0.0 asset missed (OCCTSwift#905/#913). Three breaks, all compile errors: Selector.SubShapeType.compsolid renamed .compSolid, and Shape.ShapeFilterType.RawValue moving Int32 to Int as ShapeFilterType becomes a ShapeType typealias (both OCCTSwift#844), have zero hits in this repo; Shape.bounds/size/center, Wire.bounds, Edge.bounds and Face.bounds/exactBounds becoming Optional (OCCTSwift#943) is the one that bit. Audited every call site (OCCTSwiftIO#38): Sources never read those accessors, so the shipped library is unchanged; three test call sites did (DXFLoaderTests, JWWLoaderTests) and now unwrap through the `try #require` they already sat behind, not a default, because a void bounding box has to fail the assertion rather than read as a zero-size shape at the world origin. ≥2.0.0: correctness release (OCCTSwift#377/#669), OCCT absorbed to 8.0.1. 17 breaking changes (docs/SEMVER.md#v200); audited against every OCCTSwift call site in this repo (OCCTSwiftIO#34): none touch the changed sub-shape-enumeration/AAG/mass-property/continuity surfaces, so no source change was needed. ≥1.17.0: Pass 1a duplication/bug-fix audit (OCCTSwift#377/#380): continuity enum consolidation (source-compatible via deprecated aliases), Surface.drawMesh/evaluateGrid now return SurfaceGrid (not used here); ≥1.12.9: OCCT kernel crash/hang fixes through #318 and #323 (patches 0003-0009); multibody importers (#302)
        // Pure-Swift source-format readers (no OCCT), adapted by MeshIO.
        meshDep("SwiftPMX", from: "1.1.0"),     // PMX (MikuMikuDance): 1.1.0 adds Mesh.submeshes
        meshDep("SwiftX", from: "1.0.0"),       // DirectX .x
        meshDep("SwiftJWW", from: "2.3.0"),     // 2.3.0 writes the DXF as R2007 (AC1021) in UTF-8 and names each entity's line type, with the Japanese names of the header (SwiftJWW#56), and reads block names as CP932 and lists the strings it could not decode (Drawing.undecodedStrings, SwiftJWW#58), which DrawingLoader warns of; the floor is raised to it. 2.2.0 makes JWW.Point, JWW.Drawing, JWW.BlockDef and JWW.Drawing.Counts constructible from outside the module (SwiftJWW#53); nothing in this package's Sources calls them, and the minimum is raised to the version the suite was run on (205 tests, serially). 2.1.0 writes the DXF text as R2000, AC1015 (SwiftJWW#46). 2.0.0 is a major release for two source breaks, neither of which breaks a call site here: JWW.RecoveredDimension.elementIndices is get-only (computed from pieces) and DXFWriter.Report.init no longer takes recoveredDimensionElements:. It gives each piece of a rebuilt dimension its role in DXFWriter.Report.recoveredDimensionPieces, from the recovery's own decision (SwiftJWW#35), so DrawingLoader no longer re-derives dimension line against extension line; it derives Report.recoveredDimensionElements from those pieces so the two cannot disagree (#39); and its DXF HEADER declares $INSUNITS 4 (millimetres, #34), $ACADVER AC1009 (#34) and $HANDLING 1 with a $HANDSEED (#38), so a JWW no longer reads as a file with no length unit. 1.5.0 writes an elliptical arc with a negative sweep correctly (SwiftJWW#23) and an ellipse with a ratio above 1 as valid DXF (#27), counts solid fills inside blocks (#24), and its report names the pieces of each rebuilt dimension (#22). JWW (Jw_cad) 2D vector: used by OCCTSwiftIO, not MeshIO. 1.4.0 adds DXFWriter.Options(fullSize:recoversDimensions:) and DXFWriter.output with its Report, which DrawingLoader reads a JWW with (#67); it also names every layer <group>-<layer> and gives every entity a handle
        .package(url: "https://github.com/SecondMouseAU/SwiftDXF.git", from: "0.7.1"),     // The floor is 0.7.1 because it puts a rebuilt linear dimension's defPoint2 and defPoint3 out along its extension lines, as far as each line's far end (SwiftDXF#59), where 0.7.0 left them on the dimension line, at the arrow points (an end keeps its arrow point where its extension line is not clear). A DXF or a DWG read with recoversDimensions has its rebuilt dimensions' definition points there, and OCCTSwiftPDF 0.3.0 asks for 0.7.1. measurement, defPoint, textPosition, rotation, kind and pieces are unchanged; no signature changes and no enum gains a case. 0.7.0 added DXF.Dimension.Rebuilt.roles (SwiftDXF#55), index aligned with Rebuilt.pieces, and Rebuilt.Role (valueText, valueTextCopy, dimensionLine, extensionLine, endMark, circle), which DrawingLoader maps with a switch with no default to RebuiltDimension.pieceKinds for a DXF or a DWG (#111); 0.6.1 has neither. 0.7.0 also changes what an old file reads as: a SOLID of R12 or earlier takes its elevation (group 38) as the z of a corner that has none. It adds no case to an enum that already existed, and three new enums (Rebuilt.Role, AngleUnit, Wipeout.ClipType). It adds Drawing.expandingBlockReferences, Dimension.blockName, the unit and decimal places of an angle (DIMAUNIT, DIMADEC) and Wipeout.clipType, which this package does not use. There is no minor cap, on purpose (v2.5.0): from: on a 0.x package takes every later 0.y on a fresh resolve (and stops below 1.0.0), and DXFLoader and NoEdgeTally switch over DXF.Entity, DrawingLoader over Rebuilt.Role and DimensionRebuild.Reason and its Warning, all with no default, so a SwiftDXF minor that adds a case stops this package compiling on a fresh resolve until the case is placed (#60, #91). That is a consequence of leaving the cap off, and the switches stay without a default so that nothing is dropped silently. 0.6.1 compares an attribute tag with its definition's as written, not ignoring case, which is where the changelog's attribute counts were measured. 0.6.0 adds Drawing.rebuildingDimensions and DimensionRebuild, which DrawingLoader runs for Options.recoversDimensions (#72). 0.6.0 adds DXF.Entity .tolerance, .solid, .wipeout and .face3D (source-breaking for exhaustive switches; DXFLoader counts them, with .text, .dimension, .hatch and .leader, in a .noEdges warning). 0.6.0 also reads SOLID, WIPEOUT, 3DFACE and TOLERANCE as entities and a block's ATTDEFs onto the block, so none is in drawing.skipped (#91). 0.5.0 decodes TEXT and MTEXT codes and keeps stacked tolerances as data (SwiftDXF#32); the .text case keeps its shape. DXF (AutoCAD) 2D vector: used by OCCTSwiftIO, not MeshIO. 0.4.0 adds DIMENSION rotation/computed value/style/text parts (measurement is now nil when not stored), Drawing.identities, block references with expansion (ReadOptions), layer and line type tables, Entity.fitted, and the extrusion of arcs/circles/polylines; DXF.Entity gains .hatch and .leader (source-breaking for exhaustive switches). 0.3.0 adds DXF.Entity.spline (source-breaking for exhaustive switches) and drawing.contours, which DXFLoader.loadContours needs
        .package(url: "https://github.com/SecondMouseAU/SwiftDWG.git", from: "0.3.0"),   // The floor is 0.3.0 because it adds DWG.SkippedKind, which DrawingLoader classifies a DWG's skipped records with (DrawingLoader+Skipped.swift; 0.2.x has neither it nor the constants it is made of, DWG.unreadablePrefix, DWG.notDecodedPrefix and DWG.unreadableTableTypes; its README only describes the names). 0.3.0 names an entity it does not decode NOT_DECODED_<type> (a VIEWPORT is NOT_DECODED_VIEWPORT) and writes its layer, so DrawingWarning.layer is the DWG's own and not nil. It decodes ATTRIB and ATTDEF (a DWG's attributes are on its references, and a DWG read for shapes has them as TEXT), and TOLERANCE and WIPEOUT, which 0.2.x wrote as bare records that SwiftDXF 0.6 and later read as a tolerance with no text at the origin and a wipeout that is a unit square. It also writes every decoded header variable into its DXF text and adds DWG.readerVersion, which DrawingLoader and DWGLoader record with a DWG's entities (#54); 0.2.x does not have it either. There is no minor cap, on purpose (v2.5.0), as for SwiftDXF: from: on a 0.x package takes every later 0.y on a fresh resolve (and stops below 1.0.0), and DrawingLoader+Skipped.swift switches over DWG.SkippedKind with no default, so a SwiftDWG minor that adds a case stops this package compiling on a fresh resolve until the case is placed. That is a consequence of leaving the cap off, and the switch stays without a default so that nothing is dropped silently. 0.2.0 reads R14 lightweight polylines and hatches (SwiftDWG#12). DWG (AutoCAD native) 2D vector, read in process into SwiftDXF's DXF.Drawing: used by OCCTSwiftIO, not MeshIO. Replaces the dwg2dxf subprocess
        .package(url: "https://github.com/SecondMouseAU/OCCTSwiftPDF.git", from: "0.8.0"),   // Vector PDF pages as SwiftDXF's DXF.Drawing, for DrawingLoader (#83): used by OCCTSwiftIO, not MeshIO. The floor is 0.8.0 because, under the option DrawingLoader already asks for (dashedLines, .marked), a stroke of no length that follows a run of dashes is part of the run (PDF.DashRecovery.zeroLengthStrokes, true by default there and not set here; OCCTSwiftPDF#50): it has the run's PDF_ line type where it was Continuous, it is in the entities range of the run's entry in DrawingResult.recoveredDashedLines or recoveredDashedArcs, the entry's end (an arc's endDeg, or startDeg where it was drawn clockwise) can lie on it, past the last dash, its strokes can be more than its dashes, and a line type name can carry a 0 (PDF_2100_1100_0_1100). 0.8.0 adds no name this package calls, so it compiles on 0.7.0 and no source here changes; the floor is raised and not left at 0.7.0 because from: "0.7.0" took 0.8.0 on a fresh resolve anyway, and the documents and DrawingLoaderPDFDashedPointTests (seven of its eight tests fail on 0.7.0) describe the read of 0.8.0. It is a behaviour change for a PDF with such strokes (some strokes with length are newly dashed too, and a few change name) and for no other; with Options.recoversPDFDashedLines off the read is unchanged. The edges of the shapes path do not change: a LINE of no length made no edge and makes none, and is counted in a .degenerate warning either way. docs/CHANGELOG.md has upstream's figures and limits. 0.7.0 was the floor before because, under that option, it also recovers a dashed circle or arc drawn as a row of short solid strokes (PDF.DashRecovery.arcs, true by default there; OCCTSwiftPDF#44), and reports them in PDF.FittedDrawing.dashedArcs (PDF.DashedArc) and not in dashedLines, which DrawingResult.recoveredDashedArcs passes on (#153); on 0.6.0 neither name exists, so this package does not compile. That floor was raised and not left at 0.6.0 because from: "0.6.0" took 0.7.0 on a fresh resolve anyway: the strokes of such an arc then had a PDF_ line type that no report here listed, so an inferred name could not be told from one the file states. It is a behaviour change for a PDF with such strokes (they were Continuous, or pieces of them were marked as straight dashed lines) and for no other; with Options.recoversPDFDashedLines off the read is unchanged. docs/CHANGELOG.md has upstream's figures and limits. 0.6.0 was the floor before because it adds PDF.ArcFitting.dashedLines (PDF.DashRecovery: off, marked, merged; off by default there) and PDF.FittedDrawing.dashedLines, which DrawingLoader's PDF read asks for with .marked unless Options.recoversPDFDashedLines is off: a dashed line that a writer drew dash by dash, as short solid strokes with no dash array, keeps every stroke as its own entity and has the PDF_ name of its measured pattern in entityLineTypes, with a record in lineTypes, and DrawingResult.recoveredDashedLines lists each line; on 0.5.0 neither name exists, so this package does not compile. It is a behaviour change for a PDF with such strokes (they were Continuous) and for no other. It is an inference with measured false positives, and 0.6.0 does not take the dashes of a circle or an arc (OCCTSwiftPDF#44); docs/CHANGELOG.md has the figures. With the option off the read is 0.5.0's. 0.5.0 was the floor before because it fills the drawing's entityLineTypes, index for index with entities, and its lineTypes records (a solid stroke is PDF.continuousLineType, Continuous, and a dashed one the name PDF.lineTypeName(ofDash:) makes of its pattern, PDF_ and the lengths of one period in micrometres on the paper), which DrawingLoaderPDFLineTypeTests asks of a PDF read (#143); on 0.4.0 both are empty. It also no longer joins arcs of one circle across a change of dash (OCCTSwiftPDF#36), so the whole circle SyntheticPairEdgeTests allowed one pair beyond its DXF's is two arcs, a solid one and a dashed one, and the allowance is gone. No source here changes: DrawingLoader passes the drawing on as it is read, and the BRep edges made of a PDF's drawing do not carry a line type (#143). 0.4.0 was the floor before because its fittedDrawing() types what it recognises by default, and DrawingLoader's PDF read and SyntheticPairEdgeTests need that: an ellipse or an elliptical arc is an ELLIPSE, a chain of smooth Bezier curves is one SPLINE where it was one for each curve, and a flattened curve that no conic fits is one spline where it was its chords, each tagged FITTED as the circles and arcs are; it also takes more arcs from chords (chords a writer rounded to a coarse grid, and the odd chord at the end of a flattened arc). The API is source compatible and no PDF.Kind case is added, so no source here changes; what DrawingLoader gives for a PDF does, and on 0.3.0 SyntheticPairEdgeTests fails (no ellipse edge, one B-spline edge for each Bezier curve). drawing() is unchanged. 0.3.0 was the floor before because it adds PDF.Page.recoveringDimensions(_:), which rebuilds a page's dimensions from their loose pieces and infers the scale of the sheet, and requires SwiftDXF 0.7.1, the floor above. DrawingLoader reads a PDF with page.fittedDrawing().drawing, its default fitting, so that a circle or an arc drawn as Bezier curves or as short lines is a .circle or an .arc, tagged FITTED in its identity, and not splines or chords; page.drawing() is what it read before, and 0.3.0 does not change it but for one thing: a default configuration that says /BaseState /OFF now turns off every group its /ON list leaves out in PDF.Document.layersOff, where 0.2.0 read /OFF alone, so DrawingLoader sets isOff for more layers of such a file. It does not call the new recoveries yet. 0.3.0 also adds PDF.TextDecoding.ocr and PDF.Document.recoveringShapeText(options:), which reads text drawn as shapes with Apple Vision and is never called by read or drawing(), and takes arcs of Bezier curves from 25 degrees in fittedDrawing(), which this package calls. It no longer declares tvOS. 0.2.0 gives each optional content group a layer of its own and keeps `0` for content in no group (a group named 0 is 0_2, OCCTSwiftPDF#18), so DrawingLoader sets isOff from PDF.Document.layersOff as it is; on 0.1.0 a group named 0 and content in no group were both layer 0, which a special case here had to tell apart. 0.2.0 also makes a page whose images cover a quarter of it or more, with nothing drawn, .raster (#17), and reads one page by number with the page count (#15, #16), which DrawingLoader uses for Options.pdfPage. from:, not the exact: pin #83 asked for, because its tags are not pre-releases and the rule here is from: on the latest tags with no minor cap; as for SwiftDXF, a 0.y that adds a PDF.Kind case stops this package compiling on a fresh resolve until the case is placed (isScan switches over it with no default). Its library requires SwiftDXF 0.7.1, the floor above, and nothing else outside Apple's SDKs (SwiftJWW is its pdfprobe tool's alone)
        .package(url: "https://github.com/tomasf/ThreeMF.git", from: "0.2.3"),   // 3MF read+write (MIT)
        .package(url: "https://github.com/schwa/SwiftGLTF.git", from: "1.0.2"),  // glTF/GLB read (BSD-3)
    ],
    targets: [
        // Pure-Swift 3D mesh formats: STL / OBJ / PLY native + PMX / .x via the standalone packages.
        // ZERO OCCT: importing MeshIO must not pull in the kernel.
        .target(
            name: "MeshIO",
            dependencies: [
                .product(name: "SwiftPMX", package: "SwiftPMX"),
                .product(name: "SwiftX", package: "SwiftX"),
                .product(name: "ThreeMF", package: "ThreeMF"),
                .product(name: "SwiftGLTF", package: "SwiftGLTF"),
            ],
            path: "Sources/MeshIO",
            // ThreeMF → Nodal → pugixml is C++; importing it requires C++ interop on this target (and,
            // virally, on MeshIO's importers, consistent with the ecosystem's existing Manifold C++ dep).
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .interoperabilityMode(.Cxx)
            ]
        ),
        .target(
            name: "OCCTSwiftIO",
            dependencies: [
                .product(name: "OCCTSwift", package: "OCCTSwift"),
                .product(name: "SwiftJWW", package: "SwiftJWW"),
                .product(name: "SwiftDXF", package: "SwiftDXF"),
                .product(name: "SwiftDWG", package: "SwiftDWG"),
                .product(name: "OCCTSwiftPDF", package: "OCCTSwiftPDF"),
            ],
            path: "Sources/OCCTSwiftIO",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "MeshIOTests",
            dependencies: ["MeshIO"],
            path: "Tests/MeshIOTests",
            swiftSettings: [.interoperabilityMode(.Cxx)]   // viral: MeshIO pulls in ThreeMF's C++ (pugixml)
        ),
        .testTarget(
            name: "OCCTSwiftIOTests",
            // SwiftJWW for the tests that check a JWW's rebuilt dimensions against its elements.
            dependencies: ["OCCTSwiftIO", .product(name: "SwiftJWW", package: "SwiftJWW")],
            path: "Tests/OCCTSwiftIOTests",
            exclude: ["Fixtures"]
        ),
    ]
)
