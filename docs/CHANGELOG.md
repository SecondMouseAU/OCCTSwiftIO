# Changelog

Most recent first. Pre-1.0: free to break; deprecations documented here. SemVer-stable from v1.0.0.

> Note: v1.1.0–v1.4.1 (MeshIO / 3MF / glTF / JWW) shipped as tagged GitHub releases without entries here; this log resumes at v1.5.0.

## v2.23.0 (2026-12-27)

No change to what `Sources` does (one comment), and no change to the API. The OCCTSwiftPDF floor
moves to 0.22.0, which changes what a PDF reads as in one case on the pages upstream measured,
with `Options.recoversPDFDashedLines` on or off (on a page it did not measure the grid 0.22.0
finds can change one more; the grid item below). A circle that the file draws as two half strokes
that meet exactly is one `.circle` and one closed circular edge, where it was a `.spline`
of 0.021 mm and an `.arc` a grid step short of the turn, and two open edges.

**A circle in two half strokes is a circle, not an arc and a spline.** Acrobat Distiller
lays a page out on steps of 0.06 point (1200 to the inch) and draws some circles as two
strokes of half a turn each. The two meet exactly, so the file has a closed ring, and one
of them starts and ends with a `c` one step long whose control points lie on the line of
its ends: a piece of the circle too short for the grid to bend. Up to OCCTSwiftPDF 0.21.0
the reader joined the two strokes into one arc that took in one of the two pieces and not
the other, so the arc stopped a step short of the turn and the closing test read an `ARC`,
with the piece left over as a `SPLINE` one step long
([OCCTSwiftPDF#148](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/148), closed). From 0.22.0, on a page that shows a device grid, an arc of curves whose
subpaths close one ring in the file, short of the turn by a single straight `c` piece of
at most one grid step that joins the arc's two ends, is one `CIRCLE`. The rule is
upstream's `PDF.ArcFitting.bridgedCircles`, **on by default**, and `DrawingLoader` takes
the default. 0.22.0 also finds the device grid of Distiller's pages, which the grid rules
ask of a page ([OCCTSwiftPDF#147](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/147), closed; below). 0.21.0 changed upstream's scoring only, which this
package does not call. v2.22.0 requires OCCTSwiftPDF `from: "0.20.0"`, so a fresh resolve
of v2.22.0 already takes 0.22.0 and reads as below. This raises the floor and says what is
read.

- **What a caller on v2.22.0 sees differently.** With v2.22.0 resolved to 0.22.0 (a fresh
  resolve): nothing. With v2.22.0 resolved to OCCTSwiftPDF 0.20.0 or 0.21.0 (a kept
  `Package.resolved`), on a page that shows its grid:
  - **Two entities become one, and two edges become one closed edge.** Measured here on
    0.20.0 on upstream's four rings, of 0.55 to 1.33 mm in radius: each is a `.spline` of
    the one piece, 0.0212 mm from end to end, and then an `.arc`, tagged `FITTED`, of
    357.8 to 359.1 degrees whose ends are 0.0211 to 0.0213 mm apart. On the shapes path
    the spline is an edge of its own (a straight edge of 0.0212 mm on three of the rings; a
    B-spline edge 0.0387 mm long on the one whose piece has a control point past its end)
    and the arc an open circular edge with that gap. On 0.22.0: one `.circle`, tagged
    `FITTED`, with the centre and the radius the arc had, and one closed circular edge
    with one vertex.
  - **The counts and the indices move.** Each such ring is one entity and one edge fewer,
    so `entities.count` falls, the counts of `.arc` and `.spline` fall by one each and
    that of `.circle` rises by one, and every later entity and edge is at an index one
    lower for each ring before it. The circle is at the index the spline had.
  - **The identities move.** The piece came before the arc in its painted path on each
    ring measured, so the circle has the piece number the spline had
    (`p1:op<n>:0:FITTED`, where the arc was `p1:op<n>:1:FITTED`), and later pieces of the
    same painted path are numbered one lower for each ring before them: on the page with
    two rings in one pair of paths the second arc was `:3:FITTED` and its circle is
    `:1:FITTED`.
  - **There is no new option here.** A caller that needs the read of 0.20.0 of these rings
    (the grid item below is behind no option, and this does not undo it) reads the page
    with OCCTSwiftPDF itself, which `import OCCTSwiftIO` brings into scope:
    `bridgedCircles = false` on a `PDF.ArcFitting` given to `page.fittedDrawing(_:)` turns
    the rule off and nothing else (upstream's account; not run here).
- **The grid of a Distiller page is found (OCCTSwiftPDF 0.22.0, no option).** Distiller's
  grid is half a thousandth of a point off along y, so a file that keeps three decimals
  writes y with two remainders of the step, a thousandth apart, and up to 0.21.0 such a
  page showed no grid, which turned off every rule that asks for one. From 0.22.0 the
  step is that of one axis alone where every coordinate along the other has one of two
  remainders a thousandth apart.
  - Upstream reports that no entity, fit or identity changed by this alone on the 2,426
    pages it measured, so on those pages a caller sees it only through the rings above:
    two of the four pages of the new tests have such a grid, and their rings are circles
    because the grid is found and because the ring is read.
  - What it can change on a page upstream did not measure is what the two older grid
    rules read (v2.21.0 and v2.22.0). Measured once here and held by no test, on a
    hand-built page with such a grid: a stroke of four curves that ends half a step from
    its start is an `.arc` of 353.6 degrees and an open edge with a gap of 0.0106 mm on
    0.20.0, and a `.circle` and a closed edge on 0.22.0; on a page with one remainder
    along y it is a `.circle` on both. No writer upstream measured draws that stroke on
    that grid. `PDF.ArcFitting(gridGapCircles: false)`, through OCCTSwiftPDF, gives the
    older read of such strokes.
- **Measured by OCCTSwiftPDF, not here** (its 0.22.0 release notes and README). On
  upstream's 326 paired drawings 19 fits on 7 of Distiller's sheets change, of 0.55 to 1.33
  mm in radius: the fitted circles go from 80,805 to 80,824 and the arcs from 185,145 to
  185,126. Each of the 19 was read by coordinates against the paired drawing, which has
  two arcs of 180 degrees about one centre there, a whole circle in two halves, with a
  radius within 1.5 per cent of the fit's. No other fit changes. The grid is found on all
  173 of Distiller's paired sheets, where it was found on 52. Nothing was timed here.
- **Its limits are upstream's, and no test here holds one.**
  - **One family of sheets, and in effect one writer.**
  - A real flat of one grid step (0.021, 0.042 or 0.085 mm on grids of 0.06, 0.12 and 0.24
    point) drawn as a `c` curve between the arc's two ends is read as part of the circle.
  - Not taken by this rule: a ring whose piece is two steps or more, bends off the line
    of its ends or is a straight segment; a notch or a spur of several pieces between the
    ends; a ring whose strokes do not meet in the file; one so small that a step is over 20
    degrees of it; and every ring on a page that shows no grid. Upstream reports each read
    as on 0.20.0 on every page it measured. On a page that gains a grid, a stroke that the
    two older grid rules take is read by them all the same (the grid item above).
  - Known upstream and not changed by 0.22.0: a short flat drawn with a line inside a
    stroke of curves is taken into a `CIRCLE` by arc recovery itself ([OCCTSwiftPDF#153](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/153)).
- **Floor: OCCTSwiftPDF 0.22.0** (was 0.20.0). 0.22.0 adds no name the library calls, so
  `Sources` compiles on 0.20.0; the floor is raised so that the documents and the tests
  describe one read. No test names an option of upstream's, so the tests compile on
  0.20.0.
- **Tests:** one new suite on hand-made pages, `DrawingLoaderPDFBridgedCircleTests`,
  three tests (17 cases). The strokes of the rings and the lines that show each page's
  grid follow OCCTSwiftPDF's own `BridgedCircleTests` and `PageGridOffsetTests`.
  - Four pages on a grid of 0.06 point. Two have 24 lines whose y has two remainders a
    thousandth apart: one with two rings about one centre, the right halves of both in
    one path and the left halves in another, and one with one ring in two strokes. Two
    have 20 lines with one remainder along y: one with a ring whose pieces have a control
    point a step past an end, and one whose pieces run along y. Read with
    `Options.recoversPDFDashedLines` on and off, the page has its lines and one `.circle`
    for each ring and no other entity, each circle tagged `FITTED`, with its radius
    within 0.01 mm of the half width of the ring's box and its centre within 0.01 mm of
    the middle (under half a grid step; measured, the centres are 0.0018 to 0.0043 mm
    from the middle and the radii 0.0000 to 0.0013 mm from the half width, because the
    curves are the writer's and the circle is fitted to all of them). These eight cases
    fail on 0.20.0.
  - On the shapes path each page is one valid compound of an edge for each entity, each
    of its own entity, with no warning of the shapes path, and each ring's edge is a
    circle, closed, valid, with one vertex and a whole turn of parameters, whose radius
    by its curvature is the one its length gives and is within 0.01 mm of the ring's, as
    is its centre. These eight cases fail on 0.20.0.
  - A control asserts that each ring is two subpaths of curves that each start where the
    other ends, as written, that the longer one starts and ends with a curve one step
    from end to end along one axis, and that the lines of each page have one remainder
    along y or two a thousandth apart. It passes on 0.20.0.
  - With OCCTSwiftPDF pinned to 0.20.0 sixteen of the 17 cases fail: each ring reads as a
    spline and an arc, and two open edges.
  - No test reads a page that shows no grid, a ring the rule refuses or a read with an
    option of upstream's off, and none holds a limit of upstream's.
- **No existing expectation moved.** The suites pass on 0.22.0 with no test changed.

## v2.22.0 (2026-12-27)

No change to what `Sources` does (one comment), and no change to the API. The OCCTSwiftPDF floor
moves to 0.20.0, which changes what a PDF reads as in one case, with
`Options.recoversPDFDashedLines` on or off. A printer driver's circle in a box of one device
unit is one `.circle` of half a unit in radius and one closed circular edge, where it was an
`.arc` and a `.spline`, or one `.spline`, and open edges.

**The driver's smallest circle is a circle, not an arc and a spline.** Acrobat PDFWriter 3.0J
lays a page out in whole device units (0.24 point at 300 to the inch, 0.12 at 600) and draws
its smallest circle in a box of one unit: four Bezier curves round a centre on a half unit,
at a radius of half a unit, 0.0423 or 0.0212 mm. It writes the `m` of the stroke as a whole
number of units, which on this circle is a whole radius off it: the stroke starts at the
corner of the box. Up to OCCTSwiftPDF 0.19.0 the stroke as written was no circle within the
tolerances ([OCCTSwiftPDF#139](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/139), closed): at 300 to the inch an `ARC` of two of the four curves and a `SPLINE` of the
other two, and at 600 one `SPLINE`. From 0.20.0, on a page that shows a device grid, a
stroked subpath of four curves and nothing else whose start is no more than 0.51 of a step
from where its last curve ends is read from where it ends, and is one `CIRCLE` where the
four curves then go once round and close and the circle's box is a whole number of steps
across. The rule runs under upstream's `PDF.ArcFitting.gridGapCircles`, **on by default**,
and `DrawingLoader` takes the default. v2.21.0 requires OCCTSwiftPDF `from: "0.19.0"`, so a
fresh resolve of v2.21.0 already takes 0.20.0 and reads as below. This raises the floor and
says what is read.

- **What a caller on v2.21.0 sees differently.** With v2.21.0 resolved to 0.20.0 (a fresh
  resolve): nothing. With v2.21.0 resolved to OCCTSwiftPDF 0.19.0 (a kept
  `Package.resolved`), on a page that shows its grid:
  - **At 300 to the inch, two entities become one.** Measured here on 0.19.0 on upstream's
    stroke: an `.arc` of 107.8 degrees at a radius of 0.0557 mm, about a centre 0.015 mm
    from the circle's, and a `.spline`, and on the shapes path an open circular edge and an
    open B-spline edge, whose ends are 0.090 and 0.085 mm apart. On 0.20.0: one `.circle`
    of 0.0423 mm about the middle of the box, tagged `FITTED`, and one closed circular
    edge.
  - **At 600 to the inch, a spline becomes a circle.** On 0.19.0 the stroke was one
    `.spline` and one open B-spline edge of 0.124 mm whose ends are 0.0212 mm apart. On
    0.20.0: one `.circle` of 0.0212 mm and one closed circular edge of 0.133 mm.
  - **The counts and the indices move at 300 to the inch.** Each such stroke is one entity
    and one edge fewer, so `entities.count` falls, the counts of `.arc` and `.spline` fall
    and that of `.circle` rises by as many, and every later entity and edge is at a lower
    index. The circle has the identity the arc had (`p1:op<n>:0:FITTED`) and the spline's
    (`...:1:FITTED`) is gone; where the same painted path has more subpaths after the
    stroke, their piece numbers are one lower (upstream's account, not measured here). At
    600 to the inch the entity keeps its index and identity, and its kind changes.
  - **A `.circle` can now be smaller than OCCTSwiftPDF's `minimumRadius`.** The default
    of that option is 0.05 mm and `DrawingLoader` does not set it; until 0.20.0 no fitted
    circle or arc of a PDF read here was under it. These are 0.0423 and 0.0212 mm, because
    for this one rule the least radius is half a step of the page's grid while
    `minimumRadius` is at its default. A caller that took 0.05 mm as the least radius of a
    `FITTED` circle must allow for these on a page with a grid.
  - **There is no new option here.** A caller that needs the read of 0.19.0 reads the page
    with OCCTSwiftPDF itself, which `import OCCTSwiftIO` brings into scope:
    `page.fittedDrawing(PDF.ArcFitting(gridGapCircles: false))` turns this rule off, and
    the rule of 0.19.0 with it (v2.21.0), so the driver's larger circles are arcs just
    short of the turn again. Upstream says a `minimumRadius` raised over its default is
    asked of these circles as of any other fit and leaves the stroke as 0.19.0 read it;
    that was not run here.
- **OCCT builds a closed, valid edge of a circle of 0.0212 mm, and nothing here drops,
  merges, fits or warns of it.** This was the open question of the change, and it was
  measured here on five such circles on each of two pages.
  - `DXFLoader.shapes(of:)` asks one thing of a `CIRCLE`: a radius over zero. It has no
    least radius or least length, the equal-points test is for lines and the 1e-7 and 1e-6
    limits in `DXFLoader+Curves.swift` are for ellipses and splines, and the fit
    tolerance (a ten-thousandth of the drawing's diagonal) is asked only where an ellipse
    or a spline falls back to a fit. So the circle goes to `Shape.edgeFromCircle` as read.
  - Each edge is a circle, closed, with one vertex and parameters from 0 to 2 pi; OCCT's
    checker calls the edge and the compound valid; its length is 0.13299 mm at 600 to the
    inch and 0.26598 mm at 300; and the radius by its curvature is 0.021166 and 0.042332
    mm, 0.0000007 and 0.0000014 mm under half a unit, about the centre the page has to
    under 0.00001 mm. The circumference is over a million times OCCT's
    `Precision::Confusion` (1e-7).
  - No `.degenerate`, `.notBuilt` or `.fitted` warning is raised, and
    `ShapeLoadResult.edgeSources` gives each edge its own entity.
  - Two circles three units apart, with two units between them, 0.085 or 0.169 mm,
    are two edges.
  - Not held by a test, measured once: `DXFLoader.contourFaces(of:)` at SwiftDXF's default
    tolerances (0.01 mm to join and to fit) builds a valid face of each circle, of 0.00141
    and 0.00563 square millimetres, where on 0.19.0 each stroke was an open chain.
- **Measured by OCCTSwiftPDF, not here** (its 0.20.0 release notes and README). On the 326
  of upstream's paired drawings, 6,204 strokes on 41 of them become circles, all from the
  one driver: 1,907 at 300 to the inch and 4,297 at 600. 6,128 of them are on a `CIRCLE` of
  the paired drawing, and the other 76 are on the one drawing whose pair covers a third of
  it. The fitted circles go from 74,601 to 80,805 and the arcs from 187,052 to 185,145; no
  fit is gone and no other fit changes. Small ovals, squares with rounded sides or
  corners, hexagons, obrounds and C shapes hand-built at 40 placements read as on 0.19.0.
  Nothing was timed here.
- **Its limits are upstream's, and no test here holds one.**
  - **One driver and one family of sheets.**
  - A real stroke of four quarter curves round a circle of whole grid steps whose `m`
    stands up to half a step off its end is read as that circle.
  - Left as 0.19.0 read it: a circle of one unit with anything else in its subpath, or in
    more or fewer than four curves; four curves in a box of no whole number of steps; a
    stroke of which an arc is joined with a neighbour's; and every stroke on a page that
    shows no grid ([OCCTSwiftPDF#144](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/144)).
  - The radius is the file's, half a unit, where the paired drawing has one to two units:
    the driver dropped the fraction ([OCCTSwiftPDF#140](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/140)).
- **Floor: OCCTSwiftPDF 0.20.0** (was 0.19.0). 0.20.0 adds no name the library calls, so
  `Sources` compiles on 0.19.0; the floor is raised so that the documents and the tests
  describe one read. No test names an option of upstream's, so the tests compile on
  0.19.0.
- **Tests:** one new suite on hand-made pages, `DrawingLoaderPDFGridStartCircleTests`,
  three tests (9 cases). The two strokes follow OCCTSwiftPDF's own `GridStartCircleTests`,
  and the lines that show a page's grid are `DrawingLoaderPDFGridGapCircleTests`'s.
  - Two pages, one of twenty lines on a grid of 0.24 point and one on a grid of 0.12
    point, each with upstream's stroke of that grid and four copies of it moved by whole
    units, one of them three units from the first. Read with
    `Options.recoversPDFDashedLines` on and off, each stroke is one `.circle`, tagged
    `FITTED`, whose radius is within 0.0001 mm of half a unit and whose centre is within
    0.0001 mm of the middle of its box, and the page has the lines and five circles and no
    other entity. These four cases fail on 0.19.0.
  - On the shapes path each page is one valid compound of an edge for each entity, with no
    warning of the shapes path, and each stroke's edge is a circle, closed, valid, with
    one vertex, a whole turn of parameters, the length of the circle of half a unit, and
    that radius and the page's centre by its curvature at three parameters. These four
    cases fail on 0.19.0.
  - A control asserts that each stroke is one `m` on the grid at the corner of the box and
    four curves that each end on the circle of half a unit, the last a whole radius below
    the start. It passes on 0.19.0.
  - With OCCTSwiftPDF pinned to 0.19.0 eight of the 9 cases fail: at 300 to the inch the
    five strokes read as ten entities and ten open edges, and at 600 as five splines and
    five open B-spline edges.
  - No test reads a page that shows no grid, a stroke the rule refuses or a read with an
    option of upstream's off, and none holds a limit of upstream's.
- **No existing expectation moved.** The suites pass on 0.20.0 with no test changed.

## v2.21.0 (2026-12-27)

No change to what `Sources` does (one comment), and no change to the API. The OCCTSwiftPDF floor
moves to 0.19.0, which changes what a PDF reads as in two cases, with
`Options.recoversPDFDashedLines` on or off. A whole circle that a printer driver starts half a
device unit from where its last curve ends is one `.circle` and one closed circular edge,
where it was an `.arc` just short of the turn and an open edge (0.19.0). A whole turn of
chords on a coarse grid in chords of over 3 grid steps is a polygon, a `.polyline` and
straight edges, where it was a `.circle` (0.18.0).

**A circle whose start a driver rounded to the page's grid is a circle, not an arc of 359
degrees.** Acrobat PDFWriter 3.0J writes the `m` of a stroke as a whole number of device
units (0.24 point at 300 to the inch, 0.12 at 600) and draws a circle as four Bezier curves
that end on a half unit, so the stroke ends half a unit from where it starts: 0.042 or
0.021 mm. Up to OCCTSwiftPDF 0.18.1 the closing test (359 degrees, and ends within 0.02 mm)
read that as an `ARC` of 341 to 359.7 degrees ([OCCTSwiftPDF#138](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/138), closed), and the shapes path built
an open circular edge with that gap where the drawing has a closed circle. From 0.19.0 a
fitted arc is a `CIRCLE` where the page shows a device grid (the start of every stroked
subpath and the end of every `l` is a whole number of one step, and there are at least 32
such positions), the arc is the whole of its subpath and every segment of it is a curve, its
ends are within 0.51 of a step of each other as a distance, and the sweep it lacks is no
more than 1.1 times what that gap subtends on its circle, nor than 20 degrees. The rule is
upstream's `PDF.ArcFitting.gridGapCircles`, **on by default**, and `DrawingLoader` takes the
default. This is the read the PDF route is for: a circle of the drawing reaches OCCTSwift as
a closed circular edge.

**A whole turn in chords longer than a driver cuts is a polygon.** A driver that cuts
circles into chords cuts every one into chords of about two grid steps, whatever the radius,
and the sides of a polygon grow with its size. From OCCTSwiftPDF 0.18.0 a whole turn of
chords on a coarse grid whose chord, on its fitted circle, is over `gridMaximumChord` grid
steps (an option that was there before, default 3) is no circle: its sides stay chords
([OCCTSwiftPDF#108](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/108), closed). Up to 0.17.1 a closed stroke of 15 chords or more whose vertices are
those of a circle cut in equal steps was a `CIRCLE` at any size, a regular polygon included.

OCCTSwiftPDF 0.17.1 and 0.18.1 changed only its scoring of a read against a reference
drawing, which this package does not call. v2.20.0 requires OCCTSwiftPDF `from: "0.17.0"`,
so a fresh resolve of v2.20.0 already takes 0.19.0 and reads as below. This raises the floor
and says what is read.

- **What a caller on v2.20.0 sees differently.** With v2.20.0 resolved to 0.19.0 (a fresh
  resolve): nothing. With v2.20.0 resolved to OCCTSwiftPDF 0.17.0 or 0.17.1 (a kept
  `Package.resolved`):
  - **A driver's circle on a page that shows its grid is one `.circle`**, tagged `FITTED`,
    and one closed circular edge on the shapes path, where it was an `.arc` and an open
    circular edge. Measured here on 0.17.0 on upstream's two strokes: the one at 300 to the
    inch was an arc of 355.6 degrees whose edge has its ends 0.0424 mm apart, and the one at
    600 an arc of 353.6 degrees with 0.0212 mm between them. On 0.19.0 each is a circle
    with the centre and the radius the arc had, and an edge that is closed.
  - **For such a circle the kind changes and nothing else.** The entity is at the same
    index with the same `:FITTED` identity, centre, radius and layer (measured here on the
    two strokes) and, by upstream's account, the same line type; no entity is added or
    removed, and the counts of `.arc` and `.circle` move by as many. The edge is
    at the same index and is closed, and its length is the whole turn.
  - **A closed stroke of 15 chords or more in chords of over 3 grid steps is a
    `.polyline`**, with no `FITTED` tag, and a straight edge for each side, where it was
    one `.circle` and one closed circular edge. Measured here: a stroke of twenty chords of
    five steps of a grid of 0.24 point was a circle of 1.350 mm on 0.17.0 and is a polyline
    and twenty straight edges on 0.19.0. The kind, the identity and the number of edges
    change there, so the indices of later edges move.
  - A circle a driver cut into chords of about two grid steps reads as before
    (`DrawingLoaderPDFClosedChordCircleTests`, thirty chords of 1.97 steps), and so does a
    page that shows no grid.
  - **There is no new option here.** `DrawingLoader.Options` has no switch for any rule that
    reads a circle, and gets none for these. A caller that needs the earlier read reads the
    page with OCCTSwiftPDF itself, which `import OCCTSwiftIO` brings into scope:
    `page.fittedDrawing(PDF.ArcFitting(gridGapCircles: false))` gives the read of 0.18.1
    for the driver's circles and changes nothing else, and
    `page.fittedDrawing(PDF.ArcFitting(gridMaximumChord: .infinity))` reads a turn in long
    chords as a circle again, polygons included.
- **Measured by OCCTSwiftPDF, not here** (its 0.18.0 and 0.19.0 release notes and README).
  - 0.19.0, on the 326 drawings it compares with a DXF of the same drawing: 18,394 arcs on
    82 sheets become circles and nothing else changes (circles 56,207 to 74,601, arcs
    205,446 to 187,052), all from the one driver. Of the 17,575 that are matched with the
    reference, 17,573 are on a reference `CIRCLE`. Hand-built at 40 placements, rings open
    by 1 to 5 grid steps stay arcs at every radius, and rings at full precision are
    unchanged.
  - 0.18.0: the 326 paired drawings read exactly as on 0.17.1, and no real drawing has a
    polygon of 15 sides or more. Hand-built polygons of 15 to 32 sides in sides of over 3
    steps, at 40 placements: 1,400 of 1,400 on a grid of 0.0847 mm and 2,320 of 2,320 on
    one of 0.0423 mm were a `CIRCLE` and are a `POLYLINE`. The 150 circles of chords on the
    paired drawings have chords of 1.86 to 2.06 grid steps.
  - Neither was timed here.
- **Limits, which are OCCTSwiftPDF's, and not fixed or measured here.** No test here holds
  any of them, since a later upstream release may change it.
  - **One driver and one family of sheets.** The rule of 0.19.0 is keyed on the grid and
    the gap, not on the writer's name, and its evidence is Acrobat PDFWriter's sheets
    alone.
  - **A real ring open by half a grid step or less, and by 20 degrees or less, on a page
    with a grid reads as a `.circle`.** It cannot be told from the driver's circle. Upstream
    found none on its paired drawings. A ring open by one grid step or more stays an `.arc`.
  - **One stray pen position off the grid turns the rule off for that page**, or leaves a
    finer grid (half the step where it is half a step off), and the page is then read as on
    0.18.1. No page of upstream's paired drawings has one.
  - **The drawn radius on these sheets is 0.5 to 1.5 device units under the reference's**,
    because the driver dropped the fraction ([OCCTSwiftPDF#140](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/140)). The file holds the smaller circle,
    and the circle read is the file's, not the drawing's.
  - Not read by the rule: a circle of one device unit, which is an arc of two curves and a
    spline ([OCCTSwiftPDF#139](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/139)), and a possible whole circle on a page with no grid ([OCCTSwiftPDF#144](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/144)). A
    circle drawn with something else in its subpath is left as it was.
  - Small rounded shapes written the driver's way are circles only where the closed stroke
    already is one since 0.17.0 ([OCCTSwiftPDF#125](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/125)), but for 2 of 40 hand-built squares in one cell.
  - **A polygon whose sides are 3 grid steps or under is still a `.circle`** (0.18.0): its
    vertices are those of a circle the driver cut. Upstream gives 16 sides up to 7.7 grid
    steps of circumradius, 20 up to 9.6, 24 up to 11.5 and 32 up to 15.3.
  - **A true circle cut into equal chords of over 3 grid steps is now a `.polyline`**:
    nothing in the stroke tells it from its polygon. Upstream found none on its paired
    drawings.
  - On finer grids and at full precision a polygon of 16 sides or more is still read as a
    circle by the tolerances ([OCCTSwiftPDF#130](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/130), [OCCTSwiftPDF#131](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/131)). Of 1,040 hand-built polygons reached by a
    straight lead, 20 keep an arc of a few sides. Nine circles traced from grid point to
    grid point stay chords ([OCCTSwiftPDF#129](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/129)).
  - A true circle cut into chords at unequal steps on a coarse grid, of under ten grid
    steps of radius, is still refused ([OCCTSwiftPDF#105](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/105), written down upstream and left as it is).
  - The limits listed under v2.20.0 are otherwise as they were (OCCTSwiftPDF#125,
    OCCTSwiftPDF#118), and those under v2.19.0 but for OCCTSwiftPDF#108, which is fixed for
    sides of over 3 grid steps.
- **Floor: OCCTSwiftPDF 0.19.0** (was 0.17.0). 0.19.0 adds no name the library calls, so
  `Sources` compiles on 0.17.0; the floor is raised so that the documents and the tests
  describe one read. No test names `gridGapCircles`, so the tests compile on 0.17.0.
- **Tests:** one new suite on hand-made pages, `DrawingLoaderPDFGridGapCircleTests`, five
  tests (13 cases). The two strokes, the lines that show a page's grid and the rings follow
  OCCTSwiftPDF's own `GridGapCircleTests`.
  - Upstream's two strokes of the driver, a circle in a box of 13 units of 0.24 point and
    one in a box of 9 units of 0.12 point, each on a page of twenty lines on that grid,
    read with `Options.recoversPDFDashedLines` on and off:
    each is one `.circle`, tagged `FITTED`, with its centre and its radius within 0.002 mm
    of the middle and the half width of the stroke's box (read: 0.0015 and 0.0008 mm off
    for the first, 0.0008 and 0.0004 for the second), and on the shapes path one closed
    circular edge of that length and an edge for each line, and no other. With OCCTSwiftPDF
    pinned to 0.17.0 these eight cases fail: each stroke is an `.arc` and an open edge.
  - A closed stroke of twenty chords of five grid steps on a grid of 0.24 point is one
    `.polyline` with each corner where the page has it, and twenty straight edges and no
    circular one, with the recovery of dashes on and off. These two cases fail on 0.17.0,
    where the stroke is a `.circle`.
  - A control asserts that each stroke is one `m` on the grid and four curves that end
    half a unit from it, and that the page holds lines and four splines before any
    recovery. It passes on 0.17.0.
  - A ring of four curves open by one whole unit, and by two, is an `.arc` that lacks what
    the opening subtends and an open circular edge whose ends are that far apart. These
    pass on 0.17.0 too: a ring that is open is an arc on both.
  - A page that shows no grid is not read by any test: that the rule does nothing there
    is upstream's limit ([OCCTSwiftPDF#144](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/144)), as is the count of 32 positions, and
    no test names `gridGapCircles`. The whole file compiles on 0.17.0, where ten of its 13
    cases fail.
  - The driver's circle in chords of about two grid steps, which 0.18.0 must keep, is not
    tested again: `DrawingLoaderPDFClosedChordCircleTests` holds it and passes unchanged.
- **No existing expectation moved.** The PDF suites pass on 0.19.0 with no test changed.
  The ten PDFs kept in `Fixtures` were each read through OCCTSwiftPDF with
  `gridGapCircles` on and off and with `gridMaximumChord` at 3 and infinite, with and
  without the marking of dashes: the entities and identities are the same in every case.

## v2.20.0 (2026-12-26)

No change to what `Sources` does (one comment), and no change to the API. The OCCTSwiftPDF floor
moves to 0.17.0, which changes what a PDF reads as where a circle is drawn as one closed stroke
of Bezier curves that the tolerances of the fitting cut into arcs, with
`Options.recoversPDFDashedLines` on or off: such a stroke is one `.circle` where it passes
upstream's test of the whole stroke, and was arcs and a spline. Most often it is a small circle
a writer rounded to a coarse grid; a larger circle whose stroke starts on a short curve, and a
closed stroke of curves in a file of finer numbers, are read so too. Not every true circle
passes: the test leaves 6 to 66 per cent of upstream's hand-built circles of 6 to 32 curves
the arcs they were.

**A closed stroke of Bezier curves that was cut into arcs is one circle where it passes
upstream's test.** Up to OCCTSwiftPDF 0.16.0 the tolerances cut a circle drawn as one closed
stroke of curves in two cases ([OCCTSwiftPDF#98](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/98), closed). A writer that rounds its
numbers to a coarse grid can put a small circle further from its circle than they allow:
upstream counts two `ARC`s of two circles, which lay over one another or met by where the
writer started the stroke, and through `DrawingLoader` the symbol of the tests here was two
`.arc`s and a `.spline`, the curve of one step between them. And a circle of any size whose
stroke starts on a curve too short to be an arc was one `ARC` of 355 to 360 degrees and that
curve as a spline. From 0.17.0 a subpath of curves only that ends on its start point, of
which the tolerances took arcs that are not a whole circle, is asked whole: it is one
`CIRCLE` where every sample is within the tolerance, or 3.5 times the noise of the file's
coordinates where that is more, of the fitted circle, the stroke goes once round without
backing up, and (where the noise is the wider of the two) its distance from the circle shows
no second to sixth harmonic. The harmonics are asked where 3.5 noises are at least the
tolerance in force (at the defaults, a grid of 0.0099 mm or coarser and a circle of up to
2,526 grid steps in radius); on a file of finer numbers, or for a larger circle, the
tolerance alone decides. The rule is upstream's
`PDF.ArcFitting.closedCurveCircles`, **on by default**, and `DrawingLoader` takes the default.
OCCTSwiftPDF 0.16.0, between the two floors, changed only its scoring of a read against a
reference drawing, which this package does not call: its reader is 0.15.0's. v2.19.0 requires
OCCTSwiftPDF `from: "0.15.0"`, so a fresh resolve of v2.19.0 already takes 0.17.0 and reads as
below. This raises the floor and says what is read.

- **What a caller on v2.19.0 sees differently.** With v2.19.0 resolved to 0.17.0 (a fresh
  resolve): nothing. With v2.19.0 resolved to OCCTSwiftPDF 0.15.0 or 0.16.0 (a kept
  `Package.resolved`):
  - **A circle of one closed stroke of curves that passes the rule is one `.circle`**,
    tagged `FITTED`, and one closed circular edge on the shapes path, where it was arcs and
    a spline and an edge for each. Measured here on 0.15.0: the symbol of the tests, a
    circle of four grid steps in six curves, was two `.arc`s and a `.spline` (two arc edges
    and a B-spline edge), and upstream's circle of 65 grid steps (1.38 mm) that starts on a
    short curve was one `.arc` and a `.spline` (an arc edge and a B-spline edge).
  - **It is not only small circles on coarse grids.** A caller whose PDFs keep finer
    numbers, or hold larger closed strokes of curves, is affected too: there the tolerance
    alone decides, an arc of 355 to 360 degrees and the spline beside it become one
    `.circle`, and a rounded square that is within the tolerance of a circle all the way
    round is a `.circle`.
  - **Entity kinds, counts and identities change on a drawing with such circles.** The
    circle has a `:FITTED` identity of its own where each arc and the spline had one, and on
    the shapes path one edge stands where two or three did, so the indices of later
    entities and edges move. An identity kept from a read on 0.15.0 or 0.16.0 does not name
    the same entity on such a page.
  - **The circle is fitted to the whole stroke**, and can be further from it than the
    tolerance of the fitting, as the stroke is from any one circle.
  - A closed stroke of curves that the rule refuses, a stroke that is not closed and a
    stroke with a chord in it read as on 0.15.0.
  - **There is no new option here.** `DrawingLoader.Options` has no switch for any rule that
    reads a circle, and gets none for this one. A caller that draws small rounded symbols and
    needs the read of 0.16.0 reads the page with OCCTSwiftPDF itself, which
    `import OCCTSwiftIO` brings into scope:
    `page.fittedDrawing(PDF.ArcFitting(closedCurveCircles: false))` turns this rule off and
    nothing else.
- **Measured by OCCTSwiftPDF, not here** (its 0.17.0 release notes and README).
  - On the 326 drawings it compares with a DXF of the same drawing: 422 circles replace 828
    arcs on 13 sheets, all written by Acrobat Distiller, and the other 313 are identical row
    for row. 406 of the 422 are one small symbol on three sheets, which 0.16.0 read as two
    arcs. Each new circle is on a circle of the reference, no reference has a polygon's lines
    there, and none doubles a circle the read already had. With the option off its scoring
    over those drawings equals 0.16.0's byte for byte. It was not timed here.
  - On hand-built circles rounded to a grid of 0.085 mm: 124 of 320 were read as a `CIRCLE`
    on 0.16.0 and 320 are on 0.17.0.
- **Limits, which are OCCTSwiftPDF's, and not fixed or measured here.**
  - **A closed shape of curves close to a circle can be read as a `.circle`**, most of all
    under 3 grid steps of half-width (6 across) on a coarse grid, and on a file of finer
    numbers wherever it is within the tolerance of a circle all the way round
    ([OCCTSwiftPDF#125](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/125), open). Upstream's hand-built strokes, 960 of each shape on
    a grid of 0.085 mm, read as a `CIRCLE`: rounded squares 1 on 0.16.0 and 280 on 0.17.0,
    rounded hexagons 0 and 285, rounded triangles 0 and 65, obrounds 25 and 237. One read
    that was right is now wrong: an obround of 4 by 5 grid steps on that grid was two arcs
    of 199 degrees and is a `CIRCLE`. None of these shapes was found on upstream's paired
    drawings. The rule is on by default upstream with this cost stated in its release
    notes. A caller that
    reads small closed symbols for what they are cannot tell such a shape from a circle by
    the entity. No test here holds it, since a later upstream release may change it.
  - **The test of harmonics is nominal and errs towards refusing.** It leaves 6 to 66 per
    cent of upstream's hand-built true circles of 6 to 32 curves the arcs and splines they
    were, so a circle of many curves on a coarse grid can still be arcs. No circle 0.16.0
    read is lost.
  - **The evidence is one writer and, for 406 of the 422 circles, one symbol.** Upstream
    also notes that the read figures were measured before its scoring change merged and the
    two were not measured again together, and that the last commit of each of its branches
    answered a review and was not reviewed again.
  - **The radius read of that symbol is 9.6 per cent under the reference's** on two of its
    three sheets and 13.1 per cent over it on the third, as the arcs before it were: the
    writer's rounding left one shape of four grid steps for all three
    ([OCCTSwiftPDF#118](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/118), open). The circle read is the stroke's, not the
    drawing's.
  - The six-chord closed strokes on finer grids that v2.19.0 lists as unread
    ([OCCTSwiftPDF#106](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/106)) are, by upstream's study for 0.17.0, hexagon symbols round
    a circle the read already has, not circles left as chords; the issue is closed.
  - The limits listed under v2.19.0 are otherwise as they were (#108, #107), and those under
    v2.18.0, v2.17.0 and v2.16.0 (#89, #102, #105, #97, #76, #74).
- **Floor: OCCTSwiftPDF 0.17.0** (was 0.15.0). 0.17.0 adds no name the library calls, so
  `Sources` compiles on 0.15.0; the floor is raised so that the documents and the tests
  describe one read. One of the new tests names `closedCurveCircles`, which 0.15.0 and 0.16.0
  do not have.
- **Tests:** one new suite on hand-made pages, `DrawingLoaderPDFClosedCurveCircleTests`, six
  tests (14 cases), on a grid of 0.06 points (0.021 mm). The strokes follow OCCTSwiftPDF's
  own `ClosedCurveCircleTests`.
  - Upstream's symbol, a circle of four grid steps in radius in six curves, from two of its
    joints, and its circle of 65 grid steps that starts on the short curve between its
    halves: each is one `.circle`, tagged `FITTED`, with its centre within half a grid step
    of the middle of the stroke and its radius within half a step of half the stroke's
    width (the symbol: 0.004 mm off, and 0.0848 mm read where four steps are 0.0847), and
    on the shapes path one closed circular edge of that length. Each end of a curve is held
    within two steps of the circle, which is what those two bounds allow, so a read with a
    radius nearer the drawing's than the stroke's would pass. With OCCTSwiftPDF pinned to
    0.15.0 these six cases fail: the symbol is two `.arc`s and a `.spline`, and the larger
    circle one `.arc` and a `.spline`.
  - OCCTSwiftPDF with `closedCurveCircles: false` reads the same three pages as arcs and a
    spline and no circle, which is the way to the earlier read that this entry names. This
    test does not compile on 0.15.0, and was taken out for the run on it.
  - Negatives that pass on 0.15.0 and on 0.17.0, each a shape upstream's own tests assert
    is refused, with these margins there, and none a limit. They are not all far from a
    circle. A square of ten grid steps with corners of three is 0.543 of a step from its
    best circle, nearer than the symbol is to its own (0.64) and inside the bound of the
    noise (1.01 steps): its harmonics refuse it, 99.6 where the limit is 23.21. An obround
    of ten steps by thirteen is 0.79 of a step from its circle, inside that bound too, and
    its harmonics are over five times the limit. An obround of eight by thirteen is outside
    the bound of the noise. The circle's stroke stopped a curve short of its start is not
    closed and is not asked. None is a `.circle`, and the shapes path builds no closed
    circular edge of one. They are there so that a rule without those questions shows.
  - One test asserts what the others stand on: each stroke is `c` operators alone after its
    `m`, the last ending on the point the `m` names (and the check refuses the stroke that
    stops short), and the page before any recovery is a spline for each curve.
  - No test holds a limit above (a rounded shape that is a `.circle`, a true circle
    the harmonics leave as arcs, the radius of the symbol): each is upstream's, and a later
    release may close it.
- **No existing expectation moved**: the PDF suites and `SyntheticPairEdgeTests` pass on
  0.17.0 as they are. The ten PDFs kept in `Tests/OCCTSwiftIOTests/Fixtures` (the bracket and
  the nine pairs) read the same, entity for entity and identity for identity, with
  `closedCurveCircles` on and off, so no pair holds a stroke the rule takes.

## v2.19.0 (2026-12-26)

No change to what `Sources` does (one comment), and no change to the API. The OCCTSwiftPDF floor
moves to 0.15.0, which changes what a PDF reads as where a small circle is drawn as one closed
stroke of 7 to 14 chords on a coarse grid, with `Options.recoversPDFDashedLines` on or off:
such a stroke is one `.circle` where it carries two marks of a printer driver's cut and its
vertices are those of a circle stepped round by one angle, and was a `.polyline` of its chords.

**A closed stroke of 7 to 14 chords is a circle where it is a turn a driver cut.** Up to
OCCTSwiftPDF 0.14.0 a closed stroke of chords was asked whether it is a circle only where its
mean step was 24 degrees or less, so a circle of fewer than 15 chords stayed its chords
([OCCTSwiftPDF#90](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/90), closed). The
question of 0.14.0 (whether some circle, stepped round by one angle, has a place within half a
grid step of each vertex) cannot tell a circle from a regular polygon, whose vertices are those
of a circle stepped by one angle. So from 0.15.0 a stroke of 7 to 14 chords is asked it only
where two marks of the driver's cut are present: its first vertex is written twice (`m P`, then
`l P` to the same point), and its chord on the fitted circle is 1.5 to 3 grid steps. The marks
let the stroke be asked and do not answer for it: it is a `.circle` only where it also passes
that question (upstream's oval of 4.5 by 4.0 grid steps with both marks is one at 22 of 40
placements on the grid). v2.18.0
requires OCCTSwiftPDF `from: "0.14.0"`, so a fresh resolve of v2.18.0 already takes 0.15.0 and
reads as below, and its documents list #90 as an open limit. This raises the floor and says
what is read.

- **What a caller on v2.18.0 sees differently.** With v2.18.0 resolved to 0.15.0 (a fresh
  resolve): nothing. With v2.18.0 resolved to OCCTSwiftPDF 0.14.0 (a kept `Package.resolved`):
  - **A small circle of one closed stroke of 7 to 14 chords with both marks, each vertex
    within half a grid step of its place on a circle stepped round by one angle, is one
    `.circle`**, tagged `FITTED`, and one closed circular edge on the shapes path, where it
    was one `.polyline` and a straight edge for each chord. A caller that reads small closed
    polylines for symbols sees circles there.
  - **Entity counts and identities change on a drawing with such circles.** A circle stands
    where a polyline stood, with a `:FITTED` identity, and on the shapes path one edge stands
    where 7 to 14 did, so the indices of later edges move. An identity kept from a read on
    0.14.0 does not name the same entity on such a page.
  - **The same chords with the first vertex written once stay a `.polyline`**, and so does a
    regular polygon of 7 to 14 sides as a CAD draws it, at any size. Both read as on 0.14.0.
  - There is no new option, here or upstream, and upstream adds no new number: the band of
    chords is its `gridMinimumChord` and `gridMaximumChord`, which this package leaves at
    their defaults.
- **Measured by OCCTSwiftPDF, not here** (its 0.15.0 release notes and README).
  - On the 326 sheets it compares with a DXF of the same drawing: fits go from 261,699 to
    262,059 and matched fits from 250,122 to 250,482, unmatched fits are 3,737 on both, and
    reference curves with no fit go from 118,617 to 118,257. The 360 new circles are on three
    sheets, of 0.175 to 0.375 mm, each paired with a `CIRCLE` of the reference (radius error
    0.007 mm at the median and 0.023 at worst). No fit is gone or changed, its synthetic pairs
    are byte-identical, and it found the cost of the read unchanged. It was not timed here.
  - On hand-built strokes at 40 placements each on the grid, with the first vertex written
    once, polygons of 7 to 14 sides are read as a `CIRCLE` at 0 of 40.
- **Limits, which are OCCTSwiftPDF's, and not fixed or measured here.**
  - **The paired drawings do not test the doubled first vertex independently.** Upstream
    found it by looking for what set the 360 circles apart from 15 strokes of one symbol, of
    9 chords, that the reference draws as an arc. That is one application, one driver (Acrobat
    PDFWriter) and one family of sheets. Another driver may not write it, and its small
    circles then stay chords as before.
  - **A polygon, an oval or a rounded square inside the band of chords that carries the
    mark can be read as a `.circle`.** Upstream's hand-built strokes with the first vertex
    written twice, at 40 placements each: an octagon of 2.6 grid steps of radius at 40 of 40,
    and an oval of 4.5 by 4.0 grid steps at 22 of 40. Its README also lists
    a rounded square of 2.5 to 4 grid steps of half-side. The largest such shape is 13.5 grid steps across (1.14 mm
    at 300 dpi). No test here holds it, since a later upstream release may change it.
  - **A regular polygon of 15 sides or more on a coarse grid is read as a `.circle`**, with
    the mark or without it. That is not from this release: it is so on 0.14.0 too
    ([OCCTSwiftPDF#108](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/108)). No test
    here holds it either.
  - Still unread: circles of 3 to 6 chords on the coarse grid
    ([OCCTSwiftPDF#107](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/107)), and
    closed strokes of six chords on finer grids
    ([OCCTSwiftPDF#106](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/106)).
  - Upstream notes that the commit that answered its review before the merge was not
    reviewed again.
  - The limits listed under v2.18.0 are otherwise as they were (#89, #102, #105), and those
    under v2.17.0 and v2.16.0 but for #90 (#97, #76, #74).
- **Floor: OCCTSwiftPDF 0.15.0** (was 0.14.0). 0.15.0 adds no name this package calls, so this
  package compiles on 0.14.0; the floor is raised so that the documents and the tests describe
  one read.
- **Tests:** one new suite on hand-made pages, `DrawingLoaderPDFFewChordCircleTests`, four
  tests (17 cases), on the grid of a 300 dpi driver (0.085 mm). The strokes follow
  OCCTSwiftPDF's own `FewChordCircleTests`.
  - Six closed strokes with the first vertex written twice: upstream's three of 7, 10 and 14
    chords as a driver cut them, and three cut here as that driver cuts (a vertex every two
    grid steps of arc, closed by what is left) from circles of 2.4, 3.0 and 4.3 grid steps on
    no grid point, of 8, 10 and 14 chords. Each is one `.circle`, tagged `FITTED`, with its
    radius within half a step of the circle's and every vertex within 0.71 of a step of it,
    and on the shapes path one closed circular edge of that length. With OCCTSwiftPDF pinned
    to 0.14.0 these twelve cases fail: each stroke is one `.polyline` and a straight edge for
    each chord.
  - A negative that passes on 0.14.0 and on 0.15.0: a regular polygon of 8 sides as a CAD
    draws it, its first vertex written once, at the size of a symbol (6 and 10 grid steps of
    circumradius, four placements) is no `.circle`, with every vertex within a step of what
    was read and no closed edge on the shapes path. Its sides are over three grid steps, so
    the length of its chords refuses it. It is there so that a looser rule shows.
  - One test asserts what the others stand on: each stroke has the chords its name says, and
    the content of the page begins `m` and then `l` to the same point where the first vertex
    is written twice, and does not where it is written once. The page helper of
    `DrawingLoaderPDFClosedChordCircleTests` writes each vertex it is given and merges none.
  - No test holds a limit above (a circle whose first vertex is written once and stays its
    chords, a marked polygon, oval or rounded square that is a `.circle`, a polygon of 15
    sides or more): each is upstream's, and a later release may close it.
- **No existing expectation moved**: the PDF suites and `SyntheticPairEdgeTests` pass on
  0.15.0 as they are.

## v2.18.0 (2026-12-26)

No change to what `Sources` does (one comment), and no change to the API. The OCCTSwiftPDF floor
moves to 0.14.0, which changes what a PDF reads as where a whole turn is drawn in chords on a
coarse grid, with `Options.recoversPDFDashedLines` on or off: a true circle cut in equal steps
is no longer refused for where its centre falls on the grid, fewer small ovals and rounded
squares are read as circles, and a small circle that was not cut in equal steps can stop being
one.

**A closed stroke of chords is a circle where its vertices are those of a circle a driver
cut.** OCCTSwiftPDF 0.12.0 and 0.13.0 asked three chi squares of a closed stroke of chords,
which take the errors of rounding as independent. Round a circle centred on a grid point, or
half a step from one, those errors repeat with the grid's symmetry, and a true circle was
refused up to 4 times in 10 and read as arcs of its pieces or as its chords
([OCCTSwiftPDF#94](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/94), closed). From
0.14.0 the question is a bound and not a statistic: whether some circle, stepped round by one
angle, has a place within half a grid step, in x and in y, of each vertex in turn. v2.17.0
requires OCCTSwiftPDF `from: "0.13.0"`, so a fresh resolve of v2.17.0 already takes 0.14.0 and
reads as below, and its documents list #94 as an open limit. This raises the floor and says
what is read.

- **What a caller on v2.17.0 sees differently.** With v2.17.0 resolved to 0.14.0 (a fresh
  resolve): nothing. With v2.17.0 resolved to OCCTSwiftPDF 0.13.0 (a kept `Package.resolved`):
  - **A true circle of one closed stroke of chords, cut in equal steps, is one `.circle`
    wherever its centre falls on the grid.** A stroke of 15 chords or more on a grid of 0.04
    to 0.09 mm that 0.13.0 refused, and read as two or three `.arc`s, arcs with polylines of
    the chords between them, or one polyline of all its chords, is one `.circle`, tagged
    `FITTED`, and one closed circular edge on the shapes path. So is a circle stepped by an
    angle that does not divide the turn, whose last chord is shorter than the others. The
    claim is for a cut in equal steps and no other (the next point but one).
  - **Fewer small ovals and rounded squares in coarse chords are read as a `.circle`.** A
    run of chords that upstream's older search finds going all the way round is asked the
    same question, where its circle has 1.41 grid steps or more of circumference to a chord
    ([OCCTSwiftPDF#89](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/89), which stays
    open). A closed oval, or a square or hexagon with rounded corners, that is within the
    rounding of a circle and that 0.13.0 read as one `.circle` is then, at most placements
    on the grid and not at all, its chords (a `.polyline`), or the arcs the read finds of
    its pieces with polylines between them: upstream's oval of 8 by 7.6 grid steps in 25
    chords was a `CIRCLE` at 33 of 40 placements and is one at 7. Where it is no circle, the
    shapes path has straight edges and open arc edges where it had one closed circular edge.
    **The change is not one way.** In a probe here that was not kept, one placement of that
    oval of 40 tried was a polyline on 0.13.0 and is a `.circle` on 0.14.0.
  - **A small circle that was not cut in equal steps can stop being a `.circle`.**
    Upstream's README says a circle in chords of 1.41 grid steps or more that was not cut in
    equal steps, where its radius is under ten grid steps, is no longer a `CIRCLE`: where
    0.13.0 read such a stroke as one `.circle`, 0.14.0 gives its chords, or the arcs the
    read finds of its pieces. The question cannot tell it from an oval, since it asks for
    one angle of step. This is a known cost of 0.14.0, reported upstream as
    [OCCTSwiftPDF#105](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/105). In a
    probe here that was not kept, of 480 hand-built true circles of 7 to 9 grid steps of
    radius in 22 to 28 chords, the step varied by 20 to 40 per cent round the turn, 242 were
    one `.circle` on 0.13.0 and 4 are on 0.14.0. No test holds it, since upstream may
    reverse it. How often a real drawing holds such a circle is not known (the limits
    below).
  - **Entity counts change on such a drawing, either way.** One circle stands where arcs and
    polylines stood, or the reverse, so later indices move, `entityLineTypes` and
    `identities` change length with them, and the `:FITTED` identities on those strokes
    change. An index or an identity kept from a read on 0.13.0 does not name the same entity
    on such a page.
  - There is no new option, here or upstream, and no threshold of the new question is tuned.
- **Measured by OCCTSwiftPDF, not here** (its 0.14.0 release notes and README).
  - On hand-built circles, refusals of a true circle go from up to 39.75 per cent to 0 of
    9,600.
  - On hand-built strokes at 40 placements each on the grid, read as a `CIRCLE`: an oval of
    8 by 7.6 grid steps in 25 chords at 7 where it was at 33; an oval of 6 by 5.4 in 20
    chords at 2 where it was at 17; a rounded square of half-side 8 in 36 chords at 0 where
    it was at 6.
  - On the 326 sheets it compares with a DXF of the same drawing, one entity differs from
    0.13.0: on one sheet an `ARC` of 358.7 degrees, which the DXF does not have, is a
    `CIRCLE` of all its 557 chords. Fits (261,699), matched fits (250,122) and unmatched fits
    (3,737) are the same, the 75 circles from closed strokes and the 23 joined from two half
    strokes are the same rows, and its synthetic pairs are byte-identical.
- **Cost.** Upstream found the cost of reading its paired drawings unchanged. The worst
  refused stroke it measured took 133 ms at 8,000 chords; the search gives up at 20,000
  linear programmes and refuses the stroke. It was not timed here.
- **Limits, which are OCCTSwiftPDF's, and not fixed or measured here.**
  - **Under 1.41 grid steps of circumference to a chord the question is not asked of a run
    of the search**, because rounding can put two places of a finer cut on one vertex. A
    finely cut oval or rounded shape reads as on 0.13.0: upstream's oval of 8 by 7.6 grid
    steps in 36 chords is still a `CIRCLE` at 31 placements of 40, the same oval in 40
    chords at 26 (28 on 0.13.0), and a square of half-side 8 with corners of 6 in 41 to 44
    chords at 30 (30 on 0.13.0). #89 stays open for that.
  - **In coarser chords the oval is still a `CIRCLE` at some placements** (7 of 40 for the
    oval of 8 by 7.6 in 25 chords, 2 of 40 for the oval of 6 by 5.4 in 20), where its rounded
    vertices are those of a circle: the grid cannot tell them apart. So fewer such shapes
    are read as circles, and not none.
  - **Every figure for ovals and rounded squares is from hand-built strokes.** Upstream's
    paired drawings hold no such shape, so no drawing shows what the question does to one.
  - **What the question costs a real circle that was not cut in equal steps is not known.**
    Such a circle under ten grid steps of radius, in chords of 1.41 grid steps or more, is
    refused, and where 0.13.0 read it as a `.circle` that is a circle lost (above). Upstream
    has no count of such circles, on hand-built strokes or on its sheets.
  - The cut in equal steps is read off three sheets of one writer.
  - The circles the tolerances find, of ten grid steps of radius and more, are not asked,
    and read large ovals as circles
    ([OCCTSwiftPDF#102](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/102)).
  - Upstream notes that the commit that answered its review before the merge was not
    reviewed again.
  - The limits listed under v2.17.0 and v2.16.0 are otherwise as they were (#97, #90, #76,
    #74).
- **Floor: OCCTSwiftPDF 0.14.0** (was 0.13.0). 0.14.0 adds no name this package calls, so this
  package compiles on 0.13.0; the floor is raised so that the documents and the tests describe
  one read.
- **Tests:** one new suite on hand-made pages, `DrawingLoaderPDFWholeTurnTests`, three tests
  (nine cases), on the grid of a 300 dpi driver (0.085 mm). The strokes follow
  OCCTSwiftPDF's own `SteppedCutTests` and `WholeTurnRunTests`.
  - Three circles cut in equal steps and rounded to the grid, each one `.circle`, tagged
    `FITTED`, with its centre and its radius within half a step of the circle that was cut
    and every vertex within a step of it, and on the shapes path one closed circular edge of
    that centre and length: 30 chords of 9.4 grid steps about a grid point, 20 chords of 6.5
    steps about a grid point, and 24 chords of 9 steps about a point half a step from the
    grid in y. With OCCTSwiftPDF pinned to 0.13.0 these six cases fail: the first and the
    third are three `.arc`s and the second is one polyline of its chords.
  - An oval of 8 by 7.6 grid steps in 25 chords (about 1.96 grid steps to a chord) at three
    placements is not read as a circle: its stroke is polylines, lines and arcs with no
    `.circle` among them, every vertex is within a step of what was read (of an arc, within
    its sweep), and the shapes path builds as many arc edges as arcs and no closed one. How
    the read splits the stroke is not asserted. With OCCTSwiftPDF pinned to 0.13.0 these
    three cases fail: each is one `.circle`.
  - No test holds the oval where it is still a `.circle`: that is upstream's limit and a
    later release may close it. Read here and not kept, the oval in 25 chords at one further
    placement, and in 36 chords there (about 1.36 grid steps to a chord, under the 1.41),
    was one `.circle` on 0.13.0 and on 0.14.0.
  - No test holds the circle cut in unequal steps either (above): it is a cost that
    upstream may reverse ([OCCTSwiftPDF#105](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/105)).
- **No existing expectation moved**: the PDF suites and `SyntheticPairEdgeTests` pass on
  0.14.0 as they are. The small rounded square of `DrawingLoaderPDFClosedChordCircleTests`
  reads at each of its eight placements as it did; its comments now say that from 0.14.0
  what refuses it is the question of the cut, as upstream's tests show, where it was one of
  the three statistics.

## v2.17.0 (2026-12-26)

No change to what `Sources` does (one comment), and no change to the API. The OCCTSwiftPDF floor
moves to 0.13.0, which changes what a PDF reads as where a circle is drawn as two strokes of
chords on a coarse grid, each a half of it, with `Options.recoversPDFDashedLines` on or off.

**A circle drawn as two half-circle strokes of chords is one circle.** Up to OCCTSwiftPDF
0.12.1 a driver's circle drawn as two strokes of line chords on a coarse grid was two `.arc`s.
The search finds each half a chord short and takes the long chord at its end back in without
asking the step ratio again; the join of the two then asked the ratio of every chord and
refused ([OCCTSwiftPDF#88](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/88), closed).
v2.16.0 requires OCCTSwiftPDF `from: "0.12.0"`, so a fresh resolve of v2.16.0 already takes
0.13.0 and reads as below, and its documents list this as an open limit. This raises the floor
and says what is read.

- **What a caller on v2.16.0 sees differently.** With v2.16.0 resolved to 0.13.0 (a fresh
  resolve): nothing. With v2.16.0 resolved to OCCTSwiftPDF 0.12.0 or 0.12.1 (a kept
  `Package.resolved`):
  - Two strokes of chords that each draw half of one circle, and meet at both ends, are one
    `.circle`, tagged `FITTED`, where they were two `.arc`s. On the shapes path they are one
    closed circular edge, where they were two open arc edges.
  - **Entity counts change on such a drawing.** `drawing.entities` holds one entity where it
    held two, so every later index moves down by one, `entityLineTypes` and `identities` are
    one shorter with it, and the `:FITTED` identities on those strokes change. An index or an
    identity kept from a read on 0.12.1 does not name the same entity on such a page.
  - **The join's other conditions are as they were, and all must hold** (upstream's
    `ArcJoining`): the strokes have one style (the same layer, colour and dash pattern, so a
    red half and a black half stay two arcs); one arc ends where the other starts and their
    circles agree in centre and radius, each within twice the fitting tolerance; each arc has
    one such neighbour at that end and no more; one circle fits every point of the run
    within the tolerance, the run goes one way and no further than once round, and no chord
    turns more than the greatest step allowed.
  - **What changed is the step ratio, asked last.** The join asks first what 0.12.1 asked,
    the ratio of all the chords against their limit. Only where that fails, and at least one
    of the arcs took a chord in at an end, it asks the ratio of the other chords against
    the limit of those. So a run that 0.12.1 joined is still joined and the change can only
    let through a join it refused. Arcs that took no chord in at an end and arcs with Bezier
    curves are joined or left exactly as before. There is no new option, here or upstream.
  - The join is not for half circles alone: two shorter arcs of chords that pass all of the
    above are one longer `.arc` where they were two.
- **Measured by OCCTSwiftPDF, not here** (its 0.13.0 release notes; 326 sheets that have a DXF
  of the same drawing): 16 sheets change, all of one writer, Acrobat PDFWriter, and of one
  family of drawings. 23 circles replace 46 arcs, and all 23 pair with a circle of the DXF, 22
  of them within 0.05 mm of its radius. On one of the 16 sheets two arcs of 89 degrees of one
  circle also become one arc of 180 degrees, which the DXF draws as two arcs laid end to end.
  Circles go from 55,401 to 55,424 and fits from 261,723 to 261,699; unmatched fits stay at
  3,736. The other 310 sheets read the same.
- **Limits, which are OCCTSwiftPDF's, and not fixed or measured here.**
  - The join rests on one writer and one family of sheets: 21 of the 23 circles are the same
    symbol of 58 chords.
  - The limit on the step ratio is fragile near a chord of 2.4 grid steps
    ([OCCTSwiftPDF#97](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/97)).
  - An arc or circle joined this way can in turn be what a short run of chords is joined to,
    which upstream did not see on its sheets.
  - The limits listed under v2.16.0 are otherwise as they were (#94, #90, #89, #76, #74).
- **The rest of 0.13.0 does not reach this package.** It is upstream's scoring of a read
  against a reference drawing (`PDF.compareArcs`, which now scores reference arcs laid end to
  end as one arc, and `PDF.ArcChains`). Nothing here calls it.
- **Floor: OCCTSwiftPDF 0.13.0** (was 0.12.0). 0.13.0 adds no name this package calls, so this
  package compiles on 0.12.0; the floor is raised so that the documents and the tests describe
  one read.
- **Tests:** one new suite on hand-made pages, `DrawingLoaderPDFHalfCircleTests`, four tests
  (eight cases). The strokes are those of OCCTSwiftPDF's own `HalfCircleJoinTests`: two halves
  of 29 chords each, about a circle of 22.6 grid steps on the grid of a 600 dpi driver
  (0.042 mm). In each of five orders (upper then lower, lower then upper, and with the lower,
  the upper or both drawn the other way round) they are one `.circle`, tagged `FITTED`, with its radius within half a
  step and every vertex of both strokes within a step of it, and on the shapes path one closed
  circular edge. On 0.12.1 these six cases fail, with two arcs and two open arc edges. Two
  negatives pass on 0.12.1 and on 0.13.0. The same two strokes with the second moved down by
  ten grid steps (0.42 mm) stay two `.arc`s and two open arc edges, each its own stroke's:
  the join refuses them as no neighbours before it asks the step ratio, so the case guards
  the test of where the ends and the circles are, and not the question 0.13.0 changed. The
  same two strokes where they are, the second stroked in red, stay two `.arc`s: without the
  colour they are the circle of the cases above, so the style alone keeps them apart.
- **No existing expectation moved**: the PDF suites and `SyntheticPairEdgeTests` pass on
  0.13.0 as they are.

## v2.16.0 (2026-12-26)

One new warning kind, `DrawingWarning.Kind.tangentsNotUsed`, and the floors move to SwiftDXF
0.8.0 and SwiftDWG 0.4.0. The edge of an open fit-point spline that stores an end tangent changes; no other edge
does.

**A fit-point spline is built with the end tangents the file stores
([#137](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/137)).** A spline held as fit points
alone (a DWG of R2013 or later, some DXF files) was OCCT's interpolation through the points,
and the tangents at its ends (groups 12 and 13) were not read. SwiftDXF 0.8.0 reads them
(`DXF.Spline.startTangent`, `endTangent`), and an open spline with one or both is now the cubic
AutoCAD writes for it in control points, where the rule is known.

- **The rule, read from AutoCAD's own DXF.** The curve is a cubic B-spline with one knot at
  each fit point, the knots are those group 70 states (32 chord length, 128 uniform, with 1024
  for the fit-point method), and a stored tangent is the derivative of the curve at that end
  over those knots, with its length. OCCT's interpolation with tangents is not used: it
  replaces a tangent's length with its own estimate, and on both chord-length samples its
  curve was further from AutoCAD's than the curve with no tangents (201.9 against 96.3, and
  90.0 against 85.6). The control points are solved in this package and built with
  `Curve3D.bspline`.
- **What is built.** Chord-length knots (bit 32, or no knot bit, which is what a release before
  R2013 stores), two fit points or more: the cubic, with each tangent as a derivative of
  length 1. Uniform knots and two fit points: the cubic over 0 to 1, with each tangent as the
  derivative it is. Two fit points with tangents are a cubic and no longer a line, unless every
  tangent points along the line. An end with no tangent beside one that has one gets a zero
  second derivative, which is not established against AutoCAD.
- **Over chord-length knots a tangent's length is not used**, by decision: both AutoCAD samples
  store tangents of length 1 there, a derivative over chord-length knots does not change with
  the drawing's scale, and a block reference or a change of unit multiplies the stored vector.
  Over uniform knots the length is the curve, so it is used, and `loadContours` now multiplies a
  spline's tangents by `unitScale` with its points.
- **Unchanged.** A spline with no stored tangent, a closed spline, and a spline with control
  points are the edges they were. A tangent along z alone is no tangent.
- **New: `DrawingWarning.Kind.tangentsNotUsed`.** An open fit-point spline whose stored
  tangent did not shape its edge is built as before and counted, by layer: square-root knots
  (bit 64), uniform knots over three fit points or more, bit 256 and more than one knot bit are
  not built because no AutoCAD output of them was measured, and a curve that cannot be solved
  or fails its checks (at every fit point within 1e-6, the derivative asked for at each end)
  falls back the same way. A caller that switches over `Kind` with no default places the case.
  `loadContours` builds the same edge and has no such count.
- **Measured against AutoCAD's control points** (greatest distance, drawing units): the
  two-point uniform spline of ACadSharp's `sample_AC1027` (handle 434) was 2.23 away as a line
  and is 1e-13; a six-point chord-length spline of libredwg's `example_2000` (handle 16E, about
  2,443 long) was 96.3 and is 2e-12; a five-point one with an end tangent only and a fit
  tolerance of 1.0 (handle 894) was 85.6 and is 0.54, where AutoCAD's own curve passes 1.0 from
  the fit points. The first is a fixture (`Fixtures/DXF/acadsharp/`, MIT); the other two are
  measurements and not in the repository.
- **`TS1.dwg`, the drawing of the report, does not change.** Its one fit-point spline stores
  zero tangents. What AutoCAD does at the ends of such a spline is not known, and it is still
  OCCT's interpolation. The cases left are in
  [#166](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/166).
- **From a DWG: SwiftDWG 0.4.0, the new floor.** It writes, for a spline the DWG keeps as fit
  points, group 70 with 1024 and the knot bit (a file older than R2013 as chord length, 1064),
  the tangents where they are not zero, and the fit tolerance (group 44, which SwiftDXF does not
  read). So a DWG's fit-point spline with a tangent changes as a DXF's does. Handle 434 read
  from `sample_AC1027.dwg` and from `sample_AC1032.dwg` through `ShapeLoader` is 1.1e-13 from
  the curve of AutoCAD's DXF of the same drawing (`DWGFitSplineTests`, skipped unless
  `DWG_CORPUS` names ACadSharp's samples). 0.4.0 also names an anonymous block a file calls only
  `*D` as `*D1`, `*D2`, and writes DIMSTYLE group 45 when it is not 0.
- **The DWG fixtures of this repository read the same on 0.4.0 as on 0.3.0**: the five DWGs
  under `Tests/OCCTSwiftIOTests/Fixtures/DWG` have the same entities, block names, dimension
  styles, warnings and edges on both. None holds a fit-point spline or a block named `*D`. No
  test changed for it.
- **SwiftDXF 0.8.0** also adds `DimensionStyle.Variables.rounding`, `Drawing.lineTypeScale` and
  `entityLineTypeScales`, which this package does not use. No test changed for it.

No change to what `Sources` does (one comment), and no change to the API. The OCCTSwiftPDF floor
moves to 0.12.0, which changes what a PDF reads as where a circle is drawn as one closed
stroke of chords on a coarse grid, with `Options.recoversPDFDashedLines` on or off.

**A circle drawn as one closed stroke of chords is one circle.** Up to OCCTSwiftPDF 0.11.0
such a stroke was two or three arcs, one arc with a chord or two left over, or nothing but its
chords, because the search for arcs cut the stroke before upstream's calibrated test saw the
whole of it ([OCCTSwiftPDF#80](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/80),
closed). Under ten grid steps of radius the search could not read it whole at all; above that
it could start at the wrong chord. So it is not small circles alone that change: the circles
upstream counts as new have 15 to 224 chords and 4.5 to 71 grid steps of radius (0.38 to
6.0 mm). v2.15.0
requires OCCTSwiftPDF `from: "0.11.0"`, so a fresh resolve of v2.15.0 already takes 0.12.0 and
reads as below, and its documents list this as an open limit. This raises the floor and says
what is read.

- **What a caller on v2.15.0 sees differently.** With v2.15.0 resolved to 0.12.0 (a fresh
  resolve): nothing. With v2.15.0 resolved to OCCTSwiftPDF 0.11.0 (a kept `Package.resolved`):
  - A stroke of chords alone that ends where it starts, on a grid of 0.04 to 0.09 mm (a 300
    dpi driver rounds to 0.085 mm), is put whole to the test. It is one `.circle`, tagged
    `FITTED`, where it has 15 chords or more (at the defaults, which this package does not
    change) and three statistics of the whole turn pass, each at the test's existing 1 per
    cent point: harmonics 2 to 4 of the radial residual, the residual sum, and how evenly the
    turn is cut. So `drawing.entities` holds one circle where it held two or three arcs,
    arcs and a polyline of the chords they left, or one polyline of all its chords, and every
    later index moves with it.
  - On the shapes path such a stroke is one closed circular edge, where it was an arc edge for
    each arc and a straight edge for each chord left over, or straight edges alone.
  - A stroke the rule refuses is read exactly as before. There is no new option, here or
    upstream.
  - A read with `minimumLineSegments: 8`, which this package does not offer, changes as the
    default read does; earlier releases of OCCTSwiftPDF kept it stable.
  - Upstream counts 11 circles that 0.11.0 already read whole whose radius differs by 0.05 to
    1.4 micrometres, because the rule takes them first and counts the closing vertex once.
- **Measured by OCCTSwiftPDF, not here** (its 0.12.0 release notes; 326 sheets that have a DXF
  of the same drawing): three sheets change, all of one writer, Acrobat PDFWriter, and of one
  family of drawings, with 64 new circles, of 15 to 224 chords and 4.5 to 71 grid steps of
  radius (0.38 to 6.0 mm). 39 of them replace 69 arcs and 25 had no arc at all, being read
  as their chords. 63 of the 64 match a circle of the DXF, with a median radius error of 0.003 mm against 0.026 mm for the arcs they replace,
  and no matched fit is left without a fit on its circle of the DXF. Over all the sheets fits
  go from 261,728 to 261,723, those matched from 250,151 to 250,146, and unmatched ones stay
  at 3,737. Of rounded squares, a sharp square and rounded triangles of 15 chords or more,
  tried at 40 placements each on the grid, the new rule takes none. The test's older search,
  which 0.12.0 does not change, still reads the larger rounded squares as circles, as 0.11.0
  did: half-side 8 grid steps at 31 of 40 placements and half-side 10 at 30 of 40
  ([OCCTSwiftPDF#89](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/89)). Upstream did not
  rerun its figures with dash recovery on, which is how this package reads by default, nor
  its line type report.
- **Cost.** Upstream found the cost of a read unchanged within noise. It was not timed here.
- **Limits, which are OCCTSwiftPDF's, open there, and not fixed or measured here.**
  - **A true circle centred on a grid point, or half a step from one, is refused up to 4
    times in 10** and read as before
    ([OCCTSwiftPDF#94](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/94)). For a centre
    anywhere it is 1 to 3 times in 100.
  - **Closed circles of 7 to 14 chords stay unread**
    ([OCCTSwiftPDF#90](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/90)).
  - A hexagon rounded to within 0.13 of a grid step of a circle passes for one: the grid
    cannot tell it from a circle.
  - A circle drawn as two half-circle strokes is not joined
    ([OCCTSwiftPDF#88](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/88)).
  - The test's older search still reads some larger rounded shapes as circles, as before
    ([OCCTSwiftPDF#89](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/89)).
  - The search over open runs is unchanged: it can still rule out a longer run from a first
    eight that do not fit
    ([OCCTSwiftPDF#74](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/74)), and a
    quarter circle of seven chords can still be read as the wrong circle
    ([OCCTSwiftPDF#76](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/76)).
- **Floor: OCCTSwiftPDF 0.12.0** (was 0.11.0). 0.12.0 adds no name this package calls, so this
  package compiles on 0.11.0; the floor is raised so that the documents and the tests describe
  one read.
- **Tests:** one new suite on hand-made pages, `DrawingLoaderPDFClosedChordCircleTests`, three
  tests (twelve cases). The strokes follow OCCTSwiftPDF's own `ClosedChordCircleTests` and
  `ClosedChordShapeTests`, on the grid of a 300 dpi driver. Two closed strokes of thirty
  chords about 9.4 grid steps in radius (upstream's, as a driver cut it, and one cut at equal
  angles from a circle whose centre is on no grid point or half step) are each one `.circle`,
  tagged `FITTED`, with every vertex within a grid step (0.085 mm) of it, its radius within
  half a step and its centre within half a step of the circle that was cut (within a step for
  upstream's stroke, whose circle is known only by its extents); read here, the radii are
  0.002 mm and under 0.001 mm from 9.4 steps and the centres 0.013 mm and 0.041 mm from the
  stated ones. The shapes path builds one closed circular edge of each, of that centre and
  length, and a line edge of the line beside it. A square of half-side 5 steps with corners of
  radius 3.5, twenty chords, at eight placements on the grid has its read pinned: one
  polyline at seven placements and a polyline, an arc of 117 degrees (held under half a turn) and a polyline
  at one, with every vertex within a step of what was read (of an arc, within its sweep), as
  many arc edges as arcs and no closed one. With OCCTSwiftPDF pinned to 0.11.0
  the two circle tests fail in all four cases (13 expectations): upstream's stroke is three
  arcs, which the shapes path makes three arc edges of, and the one cut at equal angles is
  three arcs and a polyline, three arc edges and four straight ones. The test of the square
  passes on 0.11.0 too, which had no such rule: it is there so that a looser rule shows. The existing PDF suites pass on 0.12.0 with no expectation changed,
  `SyntheticPairEdgeTests` among them, so its floors for the nine pairs of `Fixtures/Pairs`
  are unchanged.
- **Not measured:** any real drawing through this package (the figures above are upstream's),
  what 0.12.0 adds to the time of a read, the edge counts and shares of the nine pairs on
  0.12.0 (the suite's floors hold; the table in `Fixtures/Pairs/README.md` is as measured on
  0.10.0), and the limits above on pages of this package's own.

## v2.15.0 (2026-12-25)

Additive: one new result field, `DrawingResult.recoveredDashedStrokes`, and the OCCTSwiftPDF
floor moves to 0.11.0. No entity, line type, identity, warning or edge of any read changes.

**Dashes that are marked and given no shape are listed.** Since v2.13.0 (OCCTSwiftPDF 0.9.0) a
run of short strokes that one circle fits within the tolerance and an ellipse fits markedly
better was refused as a dashed arc, kept its inferred `PDF_` line type and was in no list, the
one case where the lists did not say that a name was inferred. OCCTSwiftPDF 0.11.0 reports such
a run ([OCCTSwiftPDF#72](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/72)), and this
passes the report on.

- **New, additive: `DrawingResult.recoveredDashedStrokes`** (`[PDF.DashedStrokes]`,
  OCCTSwiftPDF's own type, as the other three lists hold its types). Each entry is one run:
  `entities` (the range of its strokes in `drawing.entities`), `strokes` (their identities),
  `lineType`, `lineWidth`, `pattern`, `measured`, `dashes`, `gap`, `reason` (one case today,
  `.ellipseFitsBetter`) and `circleCenter`, `circleRadius` and `circleResidual`, the circle
  that was refused, which the dashes and the gap are measured along. It is in the order of the
  entities, and empty for the other formats and for a PDF read with
  `Options.recoversPDFDashedLines` off. The initialiser takes it as a defaulted last
  parameter, so a caller that builds a `DrawingResult` compiles unchanged.
- **The rule now has no exception.** With the option on, every entity whose line type differs
  from the read with the option off is in exactly one range of `recoveredDashedLines`,
  `recoveredDashedArcs`, `recoveredDashedEllipses` or `recoveredDashedStrokes`. So a `PDF_`
  line type on an entity in none of the four is one the file states, and a second read with
  the option off is no longer needed to tell.
- **No shape is given, and none is built.** An entry says that its strokes are one run of
  dashes and does not say what curve they lie on: a piece of an ellipse, or dashes that run
  from one curve on to the next. The circle in it is the one that was refused,
  not the shape of the run. The strokes stay the lines and polylines they are, and
  `DXFLoader.shapes(of:)` makes the same straight edges of them as before. Nothing in this
  package reads the list: it is carried from `PDF.FittedDrawing.dashedStrokes` as it is.
- **What a caller on v2.14.1 sees differently:** nothing in `drawing`, `warnings` or the other
  three lists. A caller that told stated names from inferred ones by the three lists counted
  the strokes of such a run as stated; it should read the fourth list too.
- **Floor: OCCTSwiftPDF 0.11.0** (was 0.10.1). `PDF.DashedStrokes` and
  `PDF.FittedDrawing.dashedStrokes` do not exist on 0.10.1, so this package does not compile
  there.
- **Tests:** `DrawingLoaderPDFDashedEllipseTests`, nine tests (was eight). `refusedArc` now
  expects the six dashes along the flat side of an ellipse as one entry of the new list, with
  the entities, identities and line type of those strokes, and holds the rule above entity by
  entity against a read with the option off; `refusedArcOptionOff` holds that the same page
  has no entry with the option off; the fixtures test holds that none of the ten fixture PDFs
  has an entry. On OCCTSwiftPDF 0.10.1 the suite does not compile.
- **Measured by OCCTSwiftPDF, not here** (its 0.11.0 release notes; 326 sheets that have a DXF
  of the same drawing): 11 such runs, 74 strokes, on 8 sheets, all from one writer on one
  family of sheets. Its totals are unchanged (35,876 dashed lines, 2,185 circles and arcs, 56
  ellipses), and with dash recovery off its reports are byte-identical to 0.10.1's.
- **Limits, upstream's.** The runs are not recovered as elliptical arcs: its reference
  drawings do not confirm that they are. Six of the 11 have four reference line ends or fewer
  near them, and two are whole small ellipses under the floor of its ellipse search
  ([OCCTSwiftPDF#69](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/69)). A refused run
  that is then extended by strokes of no length is reported with the circle through the whole
  run, and no test there or here builds that case.

## v2.14.1 (2026-12-25)

No change to what `Sources` does (one comment), and no change to the API. The OCCTSwiftPDF floor
moves to 0.10.1, which changes what a PDF reads as where a run of seven chords stood on the
chords of a longer arc, with `Options.recoversPDFDashedLines` on or off.

**A run of seven chords no longer takes chords from a longer arc the search finds.**
On 0.10.0 such an arc was read as a shorter arc of another radius, or as up to three arcs.
v2.14.0 requires OCCTSwiftPDF `from: "0.10.0"`, so a fresh resolve of v2.14.0 already takes
0.10.1 and reads as below, and its documents list this as an open limit. This raises the floor
and says what is read.

- **What a caller on v2.14.0 sees differently.** With v2.14.0 resolved to 0.10.1 (a fresh
  resolve): nothing. With v2.14.0 resolved to OCCTSwiftPDF 0.10.0 (a kept `Package.resolved`):
  - An arc the search with eight chords as the least finds is that `.arc`, where a run of
    seven of its chords could be taken first. That left a shorter arc of another radius and a
    `.polyline` of the chords beside it, or one to three arcs on other circles
    ([OCCTSwiftPDF#78](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/78), closed).
    0.10.1 runs the whole read with eight chords as the least first, and looks for shorter
    runs only in the chords that read left. So `drawing.entities` can hold fewer polylines
    and another arc for such a stroke, or fewer arcs, and every later index moves with it.
  - On the shapes path such a stroke is one arc edge, where it was a shorter arc edge and
    straight edges, or more than one arc edge.
  - A run of seven chords that stands on no longer arc's chords is still an arc. Upstream
    counts the arcs of seven chords going from 4,005 to 3,983: 23 that stood on a longer
    arc's chords are gone, one is new and one moved.
  - Short runs on one circle are joined with one another, and a short run on the circle of a
    longer arc is joined to it. Upstream found no such join on its paired sheets.
  - A read with `minimumLineSegments: 8`, which this package does not offer, is unchanged.
- **Measured by OCCTSwiftPDF, not here** (its 0.10.1 release notes; 326 sheets that have a DXF
  of the same drawing, typed read with dash recovery off): only three sheets change, all of one
  writer, Acrobat PDFWriter. On them 30 fits are gone and 29 are new, every new one matched to
  an arc of the DXF; the 27 arcs of 8 to 17 chords that 0.10.0 cut short are the longer arc
  again. Over all the sheets fits go from 261,729 to 261,728, those matched from 250,151 to
  250,150, and unmatched ones stay at 3,736.
- **Cost.** Upstream measured about 16% more processor time for reading a sheet of that
  writer, and no change for other sheets. It was not timed here.
- **Limits, which are OCCTSwiftPDF's, open there, and not fixed or measured again here.**
  - **A small circle of about 30 chords is still read as two or three arcs** and not as one
    circle ([OCCTSwiftPDF#80](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/80)); the
    arcs above are pieces of such circles.
  - A quarter circle of seven chords cut at equal angles and rounded to a grid can be read as
    the wrong circle
    ([OCCTSwiftPDF#76](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/76)), as before.
  - The search for arcs of eight chords or more can still rule out a longer run from a first
    eight that do not fit
    ([OCCTSwiftPDF#74](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/74)).
  - With a least of six chords, arcs of the read with seven are shortened
    ([OCCTSwiftPDF#82](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/82)). This
    package does not set the least, so it reads with seven and is not affected.
- **Floor: OCCTSwiftPDF 0.10.1** (was 0.10.0). 0.10.1 adds no name this package calls, so this
  package compiles on 0.10.0; the floor is raised so that the documents and the tests describe
  one read.
- **Tests:** one new suite on hand-made pages, `DrawingLoaderPDFLongerArcTests`, two tests.
  Two strokes on the grid of a 300 dpi driver, of ten chords and of fourteen, which follow the
  shapes of OCCTSwiftPDF's own `LongerArcTests`: each is one `.arc`, tagged `FITTED`, that
  sweeps 114 or 189 degrees to within one, ends within a grid step (0.085 mm) of the ends of
  the stroke and has every vertex within a step of its circle; and the shapes path builds one
  arc edge of the ten chords and a line edge of the line beside it. With OCCTSwiftPDF pinned to
  0.10.0 both fail (10 expectations): there the ten chords are an arc of 69 degrees and a
  polyline, which the shapes path makes an arc edge and three straight edges of, and the
  fourteen are a polyline, an arc and a polyline. The existing PDF suites pass on 0.10.1 with
  no expectation changed, `SyntheticPairEdgeTests` among them, so its floors for the nine pairs
  of `Fixtures/Pairs` are unchanged.
- **Not measured:** any real drawing through this package (the figures above are upstream's),
  what 0.10.1 adds to the time of a read, the edge counts and shares of the nine pairs on
  0.10.1 (the suite's floors hold; the table in `Fixtures/Pairs/README.md` is as measured on
  0.10.0), and the limits above on pages of this package's own.

## v2.14.0 (2026-12-25)

No change to what `Sources` does (one comment), and no change to the API. The OCCTSwiftPDF floor
moves to 0.10.0, which changes what a PDF reads as for every PDF read, with
`Options.recoversPDFDashedLines` on or off.

**An arc a PDF draws as seven chords is an arc, and lines that meet a curve at a point written
twice have that vertex once.** v2.13.0 requires OCCTSwiftPDF `from: "0.9.0"`, so a fresh resolve
of v2.13.0 already takes 0.10.0 and reads as below, and its documents describe the read of
0.9.0. This raises the floor and says what is read.

- **What a caller on v2.13.0 sees differently.** With v2.13.0 resolved to 0.10.0 (a fresh
  resolve): nothing. With v2.13.0 resolved to OCCTSwiftPDF 0.9.0 (a kept `Package.resolved`):
  - A run of seven chords that fits a circle is one `.arc`, tagged `FITTED` in its identity,
    where it was a `.polyline`. The least was eight
    (`PDF.ArcFitting.minimumLineSegments`, now 7 by default there and not set here;
    [OCCTSwiftPDF#65](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/65)). The search
    still tries eight chords first where there are eight. Six chords are still a polyline. So
    `drawing.entities` holds more arcs and fewer polylines, and where one subpath gives more or
    fewer entities than before, every later index moves.
  - On the shapes path such an arc is one arc edge where it was seven straight edges.
  - A `lineto` to where the pen already is, between a curve or a recovered entity and the run
    of lines beside it, is no vertex of the lines' `.polyline`: the polyline has the joint
    once where it had it twice, and a run left with two vertices is a `.line` where it was a
    polyline of three
    ([OCCTSwiftPDF#67](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/67), in part).
    Upstream counts 53 polylines changed on 33 of its 326 paired sheets.
  - On the shapes path the doubled vertex was a piece of no length, counted in a `.degenerate`
    warning for `POLYLINE`; now there is nothing to count, so that warning's count falls or the
    warning goes. The edges with length are the same.
  - A vertex written twice inside a polyline that is not fitted, away from a curve, stays as the
    file writes it (open on OCCTSwiftPDF#67), and so does its `.degenerate` warning.
  - A fit on a subpath of under eight distinct points reports a grid step of 0 upstream
    ([OCCTSwiftPDF#66](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/66)). That is in
    OCCTSwiftPDF's own fit report, which this package does not pass on, and no entity changes
    with it.
  - The dashed lines, circles, arcs and ellipses recovered from strokes are the same (upstream
    measured the same reports on its paired sheets with `.marked` and `.merged`).
- **No option is added.** `DrawingLoader` reads a page with OCCTSwiftPDF's default fitting but
  for `dashedLines`, and the least number of chords stays one of those defaults, as the
  tolerances and the other bounds are. A caller who needs the arc search of 0.9.0 reads the page
  with OCCTSwiftPDF (`PDF.ArcFitting(minimumLineSegments: 8)`); the change to the joint vertex
  has no switch.
- **Limits, which are OCCTSwiftPDF's, open there, and not fixed or measured again here.**
  Measured by OCCTSwiftPDF on 326 sheets that have a DXF of the same drawing (its 0.10.0 release
  notes), typed read with dash recovery off: fits went from 257,745 to 261,729, those matched
  to an arc or a circle of the DXF from 246,241 to 250,151 and unmatched ones from 3,662 to
  3,736. It adds 4,005 arcs of seven chords.
  - **Every one of those changes is on the sheets of one writer, Acrobat PDFWriter.** The
    seven-chord result is in effect one writer's and one family of sheets'.
  - **On three of those sheets, 27 arcs of 8 to 17 chords that 0.9.0 fitted whole are now a
    shorter arc of another radius**
    ([OCCTSwiftPDF#78](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/78)): for 15 of
    them one arc on nearly the same circle with a shorter sweep (153 degrees at radius 0.827 mm
    becomes 92 degrees at 0.854 mm in upstream's example), for 12 one to three arcs of other
    circles. Each has a radius of 0.70 to 0.93 mm. A read with `minimumLineSegments: 8`
    restores all 27, which this package does not offer.
  - **A quarter circle of seven chords cut at equal angles and rounded to a grid can be read as
    the wrong circle**
    ([OCCTSwiftPDF#76](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/76)): upstream's
    hand-built case reads as 68 degrees at radius 0.77 mm where it is 90 degrees at 0.59 mm. A
    chamfer drawn as a few short collinear pieces between two short lines could be taken for an
    arc the same way; no such chamfer was looked for.
  - **A short run that does not fit rules out a longer one**
    ([OCCTSwiftPDF#74](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/74)), which is
    false for a small circle on a coarse grid. 0.10.0 works round it for seven against eight;
    the property remains.
  - 71 of the 74 new unmatched arcs are on one sheet whose reference is misplaced
    ([OCCTSwiftPDF#75](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/75)).
- **Floor: OCCTSwiftPDF 0.10.0** (was 0.9.0). 0.10.0 adds no name this package calls, so this
  package compiles on 0.9.0; the floor is raised so that the documents and the tests describe
  one read.
- **Tests:** two new suites on hand-made pages, eight tests.
  `DrawingLoaderPDFSevenChordArcTests`, three: a quarter circle of 60 points cut into seven
  chords at equal angles, with every vertex on the circle, is one `.arc` with its centre and
  radius within 0.001 mm and its ends within 0.001 degrees, drawn either way round; six chords
  of it are a polyline of seven vertices; and the shapes path builds one arc edge of the seven
  chords and a line edge of the line beside it. `DrawingLoaderPDFJointVertexTests`, five: two
  lines after a curve, and two before one, with the joint written once or twice more, are a
  polyline of three vertices and the read of the path that writes the joint once; one line
  beside a curve is a `.line`; the shapes path has three edges of a curve and two lines and no
  warning of its own; and a vertex written twice inside the lines stays. With OCCTSwiftPDF
  pinned to 0.9.0, six of the eight fail (21 expectations): there the seven chords are a
  polyline and seven straight edges, the polylines have four and five vertices, one line beside
  a curve is a polyline, and the shapes path warns. The two that pass there are the six chords
  and the vertex inside the lines. The existing PDF suites pass on 0.10.0 with no expectation
  changed, and the nine pairs of `Fixtures/Pairs` give the same edge counts and the same shares
  on 0.9.0 and 0.10.0, so `SyntheticPairEdgeTests` and its floors are unchanged.
- **Not measured:** any real drawing through this package (the figures above are upstream's),
  what 0.10.0 adds to the time of a read, and the three limits above on pages of this
  package's own.

## v2.13.0 (2026-12-25)

One result field is new and additive, `DrawingResult.recoveredDashedEllipses`. The OCCTSwiftPDF
floor moves to 0.9.0, which changes what a PDF reads as in two ways: one for every PDF read,
and one for a PDF with a dashed ellipse drawn as strokes.

**A point a PDF path repeats is no entity, and a whole dashed ellipse drawn dash by dash is
listed.** v2.12.0 requires OCCTSwiftPDF `from: "0.8.0"`, so a fresh resolve of v2.12.0 already
takes 0.9.0 and reads as below, but for the list: the strokes of a dashed ellipse have one
`PDF_` line type there with no entry in `recoveredDashedLines` or `recoveredDashedArcs`, so
nothing says the name was inferred. This raises the floor, passes the report on and says what
is read.

- **New, additive: `DrawingResult.recoveredDashedEllipses`** (`[PDF.DashedEllipse]`,
  OCCTSwiftPDF's own type, as `recoveredDashedLines` and `recoveredDashedArcs` hold its
  `PDF.DashedLine` and `PDF.DashedArc`). Each entry is one whole dashed ellipse that the page
  drew as short solid strokes: `entities` is the range of its strokes in `drawing.entities`,
  `lineType` the one name on every one of them, `center`, `majorAxis`, `semiMajor` and
  `semiMinor` the ellipse fitted to the row, and `spacing` what the dashes and gaps were
  measured along. An ellipse is in this list alone. Empty for the other formats and for a PDF
  read with `Options.recoversPDFDashedLines` off. The initialiser takes it as a defaulted
  last parameter.
- **What changes for every PDF read, with the option on or off (the typed read of 0.9.0).**
  - A `lineto` to where the pen already is, in a subpath that draws more, gives no entity. It
    was a `.line` of no length. So `drawing.entities` can be shorter, every later index moves
    down, and the later pieces of that path are numbered one lower in their identities.
    Upstream counts 154 such lines gone over 326 paired drawings
    ([OCCTSwiftPDF#56](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/56)).
  - A chain of curves or an ellipse with such a point between two of its curves is one
    `.spline` or `.ellipse` where it was two entities
    ([OCCTSwiftPDF#62](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/62)).
  - A doubled vertex is one sample of an arc fit and no segment
    ([OCCTSwiftPDF#61](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/61)): the radius
    and centre of such a circle move by under a micron, and an arc of six or seven chords that
    reached the minimum only through a doubled vertex is a polyline again (55 matched arcs on
    three sheets of upstream's paired drawings,
    [OCCTSwiftPDF#65](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/65)).
  - A stroke of no length that is a path of its own is still a `.line` of no length.
  - On the shapes path a repeated point made no edge and was counted in a `.degenerate`
    warning; now there is no entity to count, so that warning's count falls or the warning
    goes, and where a chain is whole there is one B-spline edge where there were two.
- **What changes with `Options.recoversPDFDashedLines` on, which is the default, for a PDF with
  a dashed ellipse drawn as strokes.**
  - Dashes that go all the way round one ellipse are one entry of `recoveredDashedEllipses`,
    and every stroke has the entry's one `PDF_` line type.
  - The circular arcs and lines that were pieces of such an ellipse leave
    `recoveredDashedArcs` and `recoveredDashedLines`, and their strokes can change name.
  - A run that one circle fits within the tolerance but an ellipse fits markedly better is no
    longer an entry of `recoveredDashedArcs`. Its strokes keep the dashed line type and are
    **in no list**. Until now an entity with a `PDF_` line type in no list was stroked with
    that pattern in the file; for these strokes that no longer holds, and nothing in the
    result tells them from stated ones. A read with the option off does: a stated name is the
    same there and an inferred one is `Continuous`.
  - No stroke loses a line type. The entities, their order, count and identities are those of
    a read with the option off, as before (`.merged` is still not used).
- **No ellipse edge is built of a dashed ellipse.** Under `.marked` the strokes stay the lines
  and polylines they are, so `DXFLoader.shapes(of:)` makes a straight edge of each chord, as it
  did. The list says which strokes are one ellipse, and what ellipse; a caller who wants the
  curve builds it from the entry.
- **No option is added.** `DashRecovery.ellipses` and `minimumEllipseDashes` are left at
  OCCTSwiftPDF's defaults and are not exposed, as `arcs`, `zeroLengthStrokes` and the bounds
  are not. A caller who needs 0.8.0's dash read reads the page with OCCTSwiftPDF
  (`DashRecovery(mode: .marked, ellipses: false)`); the change to repeated points has no
  switch.
- **It is an inference, with limits.** Measured by OCCTSwiftPDF on 326 sheets that have a DXF
  of the same drawing (its 0.9.0 release notes), and not measured again here. With `.merged`,
  which this package does not use, 56 ellipses were recovered from 837 strokes, each confirmed
  by 36 chord ends of the DXF on it; the DXF holds each as short dashed lines, so it confirms
  the shape and not an `ELLIPSE` entity. Circles and arcs from dashes that match nothing fell
  from 87 to 35, and matched ones went from 2,153 to 2,150. With `.marked`, entities dashed on
  a dashed entity of the DXF rose from 137,951 to 138,398 and those dashed on a solid one
  stayed at 319. A net 6 centre marks of three dashes are lost
  ([OCCTSwiftPDF#64](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/64)). **All 56
  ellipses are from one family of sheets through one writer, Acrobat Distiller**, and the
  fixes found in review of the ellipse search are shown by hand-made PDFs only. Not recovered
  ([OCCTSwiftPDF#69](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/69)): dashes along
  an arc of an ellipse, five pieces of an ellipse that stay circular arcs, an ellipse with a
  semi-minor axis under three tolerances, and an ellipse between two dashed lines of its
  style. For the typed read with dash recovery off, upstream's fits went from 257,793 to
  257,745 and matched ones from 246,291 to 246,241.
- **Floor: OCCTSwiftPDF 0.9.0** (was 0.8.0). `PDF.DashedEllipse` and
  `PDF.FittedDrawing.dashedEllipses` do not exist on 0.8.0, so this package does not compile
  there.
- **Tests:** `DrawingLoaderPDFDashedEllipseTests`, on hand-made pages, eight tests. An ellipse
  of twelve polyline dashes has `PDF_7400_3700` on every stroke, with the entities and
  identities of a read with the option off; it is listed once, with its centre, axes and
  `spacing`, its range is its strokes and no others, and it is in neither other list; a dashed
  circle is still a circle among the arcs and no ellipse; a dashed line, circle and ellipse on
  one page are each in one list; six dashes of an arc of an ellipse that pass for a circle's
  are marked and in no list (the case above, held as it is); with the option off everything is
  `Continuous` and the three lists are empty; no PDF of the fixtures has an ellipse recovered;
  and the shapes path makes 62 straight edges of the page, 60 of them of the ellipse's
  strokes, none an ellipse, the same from the same entities with the option off.
  `DrawingLoaderPDFRepeatedPointTests`, four tests: a point repeated between two curves of a
  chain of three leaves one `.spline`, the one read without the point, and one edge; a point
  at either end of the chain is no entity; a point before or after a single curve gives no
  `.line` of no length and no `.degenerate` warning; and a stroke of no length that is a path
  of its own is still a `.line`. With OCCTSwiftPDF pinned to 0.8.0, and a stand-in for the
  type it lacks so that the tests compile, eight of the twelve fail (30 expectations): there
  the ellipse's strokes all read `Continuous`, the arc of an ellipse is listed as an arc, the
  chain is a spline, a line of no length and a spline, and the single curve has a line of no
  length beside it. The four that pass there are the circle, the option off, the stroke that
  is a path of its own and the fixtures (which the stand-in makes pass). The existing PDF
  suites pass on 0.9.0 with no expectation changed.
- **Not measured:** the recovery on real drawings through this package (no real drawing was
  read through `DrawingLoader` for this change), and what 0.9.0 adds to the time of a read.
  The rules are in
  [the DrawingLoader reference](reference/DrawingLoader.md#dashed-lines-drawn-as-strokes).

## v2.12.0 (2026-12-24)

No change to what `Sources` does (doc comments only), and no change to the API. The
OCCTSwiftPDF floor moves to 0.8.0, which changes what a PDF with dashes drawn as strokes reads
as on a kept `Package.resolved`.

**A stroke of no length beside the dashes of a PDF's line, circle or arc is part of the dashed
entity.** A writer that draws its dashes one by one also draws a move and a line to one point
where a dash is cut to nothing and where the dashed entity ends. OCCTSwiftPDF 0.7.0 ended the
row there and left each such stroke `Continuous` beside the recovered line or arc. OCCTSwiftPDF
0.8.0 takes a stroke of no length that follows a row into the row
(`PDF.DashRecovery.zeroLengthStrokes`, on by default within the mode `DrawingLoader` asks for,
and not set here;
[OCCTSwiftPDF#50](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/50)). v2.11.0 requires
OCCTSwiftPDF `from: "0.7.0"`, so a fresh resolve of v2.11.0 already takes 0.8.0, and its
documents describe the read of 0.7.0. This raises the floor and says what is read.

- **What a caller on v2.11.0 sees differently.** With v2.11.0 resolved to 0.8.0 (a fresh
  resolve): nothing. With v2.11.0 resolved to OCCTSwiftPDF 0.7.0 (a kept `Package.resolved`),
  for a PDF with such strokes and with `Options.recoversPDFDashedLines` on, which is the
  default:
  - a stroke of no length that follows a row of dashes has the row's `PDF_` line type in
    `drawing.entityLineTypes` where it had `Continuous`, and is in the `entities` range of the
    row's entry in `recoveredDashedLines` or `recoveredDashedArcs`, so the range is longer;
  - the entry's `end` can lie on that point, past the last dash, and its `length` and an
    arc's `sweepDeg` with it. For an arc that end is `endDeg`, or `startDeg` where the arc was
    drawn clockwise, since the two angles are given counter-clockwise. A point on the row's
    start ends the row and moves no end;
  - the entry's `strokes` can be longer than its `dashes`: a point on the end of the last
    dash, or one that ends the entity, is a stroke and no dash. A point one gap ahead of the
    last dash is a dash of length 0;
  - a line type name can carry a `0` (`PDF_2100_1100_0_1100`), with a dash of no length in its
    record in `drawing.lineTypes`, which a DXF's `LTYPE` reads as a dot;
  - two dashes and a point exactly one gap past them are a dashed line, where two strokes
    were none. A point starts no row, and a line still needs two strokes with length (a
    circle or arc four dashes with length);
  - some strokes with length are newly dashed and a few have another `PDF_` name (upstream's
    counts are below). None loses a line type.

  The entities, their order, their count and their identities do not move, as before: the
  point is still the `.line` of no length the file drew (`.merged` is still not used). A PDF
  with no such stroke, a PDF read with the option off, a DXF, a DWG and a JWW read as they
  did.
- **The edges of the shapes path do not change.** `DXFLoader.shapes(of:)` makes no edge of a
  `LINE` whose two ends are one point and counts it in a `.degenerate` warning; it did so when
  the stroke read `Continuous`, and it does now. The same edges, edge sources and warnings come
  out with the option on and off. What is new is that an entry's `entities` range can name an
  entity that has no edge.
- **No option is added.** `zeroLengthStrokes` is left at OCCTSwiftPDF's default and is not
  exposed, as `DashRecovery.arcs` and the bounds are not: it is part of the one inference
  `recoversPDFDashedLines` turns on and off. A caller who needs 0.7.0's read reads the page
  with OCCTSwiftPDF (`DashRecovery(mode: .marked, zeroLengthStrokes: false)`).
- **It is an inference, with limits.** Measured by OCCTSwiftPDF on 326 sheets that have a DXF
  of the same drawing (its 0.8.0 release notes), and not measured again here: those sheets
  have 4,314 strokes of no length, in 183 of them. With `.marked`, 1,281 are taken, 1,269 of
  them with a dashed entity of the DXF at the point; entities that read solid where the DXF
  has a dashed one fell from 29,188 to 28,923; 314 strokes with length are newly dashed and 6
  change name; circles and arcs from dashes rose from 2,230 to 2,240, and the ten new ones
  each match one of the DXF. 3,033 strokes of no length stay `Continuous`, 139 of them left by
  the typed read beside a fitted arc or curve and not drawn by the file
  ([OCCTSwiftPDF#56](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/56)). One new row of
  two strokes reads dashed on a solid line of the DXF, on a sheet whose DXF pairs poorly. A
  recovered arc's end is nearer the DXF's for 359 arcs and further for 11, four of them by
  more than 0.5 mm
  ([OCCTSwiftPDF#59](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/59)). **One family
  of sheets, and in effect one writer:** 1,206 of the 1,281 strokes taken are Acrobat
  Distiller's, and no other writer that draws dashes as strokes was measured.
- **Floor: OCCTSwiftPDF 0.8.0** (was 0.7.0). It adds no name this package calls: the package
  compiles on 0.7.0, and the floor is raised so that what is documented and tested is what is
  resolved.
- **Tests:** `DrawingLoaderPDFDashedPointTests`, on hand-made pages, eight tests. After a row
  of eight dashes, a point one gap past the last has the row's line type, is the last entity
  of the entry's range and a dash of length 0, and the entry ends on it; a point on the end of
  the last dash is marked and in the range, with nine strokes and eight dashes; a point half a
  gap past is marked and is where the entry ends; two dashes and a point a gap past are a
  dashed line, and a point drawn a gap before a row is not in it; dashes and points in turn
  are `PDF_2100_1100_0_1100`, with a 0 in the record; a point a gap past six dashes of an arc
  is in the arc's range, which ends on it at 210 degrees; with the option off everything is
  `Continuous` and both lists are empty; and the shapes path makes ten edges of the page with
  the row and a point, none of them of the point, with one `.degenerate` warning for one
  `LINE`, the same with the option on and off. With OCCTSwiftPDF pinned to 0.7.0 seven of the
  eight fail (28 expectations) and the option-off test passes; in the edge test only the
  point's line type fails there, so the edges and warnings are 0.7.0's. The existing suites
  pass unchanged on 0.8.0.
- **Not measured:** the recovery on real drawings through this package (no real drawing was
  read through `DrawingLoader` with this on), and what the pass adds to the time of a read.
  The rules are in
  [the DrawingLoader reference](reference/DrawingLoader.md#dashed-lines-drawn-as-strokes).

## v2.11.0 (2026-12-24)

One change to `Sources`, and it settles what a PDF reads as on a fresh resolve: the dashed
circles and arcs that OCCTSwiftPDF 0.7.0 marks are now listed. One result field is new and
additive.

**A dashed circle or arc that a PDF draws as short solid strokes is marked dashed, and listed
([#153](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/153)).** OCCTSwiftPDF 0.7.0 recovers
a dashed circle or arc drawn dash by dash under the option v2.10.0 already asks for
(`dashedLines`, mode `.marked`; its `DashRecovery.arcs` is on within the mode), and reports it
in `FittedDrawing.dashedArcs`, not in `dashedLines`. v2.10.0 requires OCCTSwiftPDF
`from: "0.6.0"`, so a fresh resolve of v2.10.0 already takes 0.7.0: the strokes of such an arc
have a `PDF_` line type there with no entry in `recoveredDashedLines`, so nothing says the name
was inferred, and its documents say arcs and circles are not recovered. This release raises the
floor and passes the report on.

- **New, additive: `DrawingResult.recoveredDashedArcs`** (`[PDF.DashedArc]`, OCCTSwiftPDF's
  report as given): each recovered circle or arc with the range of its strokes in
  `drawing.entities`, its line type, its `shape` (`.circle` or `.arc`), `center`, `radius`,
  `startDeg` and `endDeg`, the length of each dash along the circle and the gap. It is the last
  parameter of `DrawingResult.init`, with a default, so a call that compiled still does. Empty
  for the other formats and for a PDF read with the option off.
- **Read both lists.** A `PDF_` line type is an inference where its entity is in a range of
  `recoveredDashedLines` or of `recoveredDashedArcs`; a circle or an arc is never in the first.
- **What a caller on v2.10.0 sees differently.** With v2.10.0 resolved to OCCTSwiftPDF 0.6.0 (a
  kept `Package.resolved`): for a PDF with such rows, the strokes of a recognised dashed circle
  or arc have a `PDF_` name where they had `Continuous`, `drawing.lineTypes` has a record for
  each such name, and a row of straight dashes that was a piece of an arc is no longer in
  `recoveredDashedLines` (it is part of an entry of `recoveredDashedArcs`), and its strokes can
  have another `PDF_` name. With v2.10.0 resolved to 0.7.0 (a fresh resolve): the line types
  are the same as in this release, and the only difference is that the list exists. In both
  cases the entities, their order, their count and their identities do not move: the strokes of
  a dashed circle stay the lines and polylines they are, and no `CIRCLE` or `ARC` is put in
  their place (`.merged` is still not used). A PDF with no such row, a DXF, a DWG and a JWW
  read as they did.
- **`Options.recoversPDFDashedLines` governs lines, circles and arcs: one switch, by decision.**
  OCCTSwiftPDF has one mode for them, it is the same inference about the same writers, and a
  second switch would give only the read of 0.6.0, which a caller who needs it gets by reading
  the page with OCCTSwiftPDF (`DashRecovery(mode: .marked, arcs: false)`). The option keeps its
  name; `false` gives the line types as the file has them, and both lists empty.
- **It is an inference.** Measured by OCCTSwiftPDF on 326 sheets that have a DXF of the same
  drawing (its 0.7.0 release notes), and not measured again here: with `.marked`, entities that
  read solid where the DXF has a dashed one fell from 46,607 to 29,188; 2,230 circles and arcs
  were recovered from 21,508 strokes, of which 2,143 match a circle or an arc of the DXF in
  centre and radius and 1,959 also in shape and ends. **87 match no circle or arc of the DXF**:
  70 lie on dashed lines of the DXF (the line type agrees, the shape is unconfirmed), 7 are
  more than 0.5 mm off an arc, 3 are ambiguous and 7 are on two sheets whose DXF pairs poorly.
  A row taken only without its end dashes is unmatched about a third of the time (13 of 38,
  [OCCTSwiftPDF#54](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/54)). An arc whose
  opening is between one and two gaps is reported as a circle. 615 of the lines 0.6.0 recovered
  on those sheets were pieces of an arc and leave `recoveredDashedLines`. **One writer in
  effect:** every circle and arc recovered on the paired sheets comes from Acrobat Distiller,
  and 62 found in files from other writers are unchecked.
- **What is taken** is OCCTSwiftPDF's rule: consecutive lines and open polylines of one style
  round one circle, with equal gaps, at least four dashes and a radius error of at most 2 % of
  the radius. Still not recovered: a dashed ellipse or spline, a dash drawn as a curve, and a
  circle or an arc of fewer than four dashes.
- **Floor: OCCTSwiftPDF 0.7.0** (was 0.6.0), for `PDF.DashedArc` and
  `PDF.FittedDrawing.dashedArcs`.
- **Tests:** `DrawingLoaderPDFDashedArcTests`, on hand-made pages: a circle of twelve dashes,
  each an open polyline of chords, is marked on every stroke, has the entities and identities
  of a read with the option off, and is listed once in `recoveredDashedArcs` with its centre
  and radius and not in `recoveredDashedLines`; six dashes part of the way round are listed as
  an arc from 30 to 200 degrees; three dashes stay `Continuous` and four are taken; the option
  off gives `Continuous` and both lists empty; a straight row is listed as a line and not as an
  arc; a page with a dashed row and a dashed circle has each in its own list, no entity in
  both, and every name the file does not state on an entity of one list. A straight row that
  is a piece of an arc is not built by any test here. No PDF of the existing fixtures has a circle or an arc recovered, which the suite holds
  too, and the existing suites pass unchanged on 0.7.0.
- **Not measured:** what the pass adds to the time of a read (the figures in the reference's
  "What a read costs" are of 0.5.0 and earlier; neither 0.6.0 nor 0.7.0 was timed), and the
  recovery on real drawings through this package.
  The rules are in
  [the DrawingLoader reference](reference/DrawingLoader.md#dashed-lines-drawn-as-strokes).

## v2.10.0 (2026-12-24)

One change to `Sources`, and it changes what a PDF reads as: a dashed line that a PDF draws dash
by dash is marked dashed, by default. One option and one result field are new, both additive.

**A dashed line that a PDF draws as short solid strokes has the dashed line type on every stroke.**
Some writers (the Acrobat printer drivers, Distiller most of all) do not use the PDF dash
pattern: each dash of a hidden line is a short solid stroke of its own, which read as
`Continuous`, so the hidden lines of such a sheet were told from the visible ones by nothing.
`DrawingLoader` now asks OCCTSwiftPDF 0.6.0 to recognise a row of such strokes and mark it
(`PDF.ArcFitting.dashedLines`, mode `.marked`).

- **What a caller sees differently.** For a PDF with such rows, the strokes of a recognised row
  have a `PDF_` name in `drawing.entityLineTypes` where they had `Continuous`, and
  `drawing.lineTypes` has a record for each such name, so it is longer. **Nothing else moves**:
  the entities, their order, their count and their identities are those of v2.9.0, since
  `.marked` keeps every stroke as the entity it is (`.merged`, which puts one `LINE` in place of
  the strokes, is not used). The edges `DXFLoader.shapes(of:)` makes of the drawing are the same
  edges, and `effectiveLineType(ofEntityAt:)` of an edge's `edgeSources` entry is the marked
  name. A caller who filters by line type (drops what is not `Continuous`, or picks hidden lines
  out) gets more dashed entities than before. A PDF with no such row, a DXF, a DWG and a JWW
  read as they did.
- **New, additive: `DrawingResult.recoveredDashedLines`** (`[PDF.DashedLine]`, OCCTSwiftPDF's
  report as given): each recovered line with the range of its strokes in `drawing.entities`, its
  line type, its ends, the length of each dash and the gap. A `PDF_` line type on an entity in
  one of those ranges is an inference; on any other entity it is the dash pattern the file
  states. Empty for the other formats.
- **New, additive: `DrawingLoader.Options.recoversPDFDashedLines`**, `true` by default. `false`
  gives the line types as the file has them, which is what v2.9.0 read (OCCTSwiftPDF checked
  that 0.6.0 with the recovery off gives the fitted read of 0.5.0 over its 326 paired drawings,
  and the unfitted read over 953 files, which is not the read used here). It is a `Bool`
  and not OCCTSwiftPDF's `PDF.DashRecovery`, so that `.merged` and the bounds of the search are
  not part of this package's surface. It is the last parameter of `Options.init`, with a
  default, so a call that compiled still does.
- **It is an inference, and it is on by default by decision**, where OCCTSwiftPDF leaves it off.
  Measured by OCCTSwiftPDF on 326 sheets that have a DXF of the same drawing, and not measured
  again here: entities that read solid where the DXF has a dashed one fell from 164,889 to
  46,607 (36,401 lines recovered from 141,581 strokes). **False positives:** 315 strokes, in 124
  of the recovered lines, lie on a solid entity of the DXF; 262 of them are on three sheets
  whose DXF pairs poorly with the sheet, 37 are rows the DXF holds as separate short lines, and
  16 are in 7 lines where the two disagree. **Not recovered:** the dashes of a circle or an arc
  ([OCCTSwiftPDF#44](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/44), about 24,800 of
  the 46,607 left), a dashed line of one or two strokes, and one that other lines cross at its
  dashes. **Tuned on one family of sheets** from one drawing application; how it does on other
  writers' pages is not measured.
- **The name is the measured pattern to two significant figures** (`PDF_2100_1100`). These
  writers fit one period of a line type to each segment, so one sheet can have many names for
  one line type of its author's; the name does not say which line type it was.
- **Floor: OCCTSwiftPDF 0.6.0** (was 0.5.0), for `PDF.ArcFitting.dashedLines` and
  `PDF.FittedDrawing.dashedLines`.
- **Tests:** `DrawingLoaderPDFDashedLineTests`, on hand-made pages: a row of eight strokes is
  marked, listed and has the entities and identities of a read with the option off; two strokes
  and eight with unequal gaps stay `Continuous`; the option off gives `Continuous`; and each
  edge of the row names an entity with the marked line type. No PDF of the existing fixtures has
  a line recovered, which the suite holds too, and the existing suites pass unchanged.
- **Not measured:** what the pass adds to the time of a read (the figures in the reference's
  "What a read costs" are of 0.5.0 and earlier), and the recovery on real drawings through this
  package.
  The rules are in
  [the DrawingLoader reference](reference/DrawingLoader.md#dashed-lines-drawn-as-strokes).

## v2.9.0 (2026-12-24)

Three changes to `Sources`: a face bounded by an ellipse or a spline has that curve as its edge
(#136) and the `.fitted` warning kind (#135), which are the first two entries below, and the edge
sources of the shapes path (#143), under "An edge of a drawing's compound names the entity it
came from". The other entries are of tests, documents, measurements, one dependency floor and
the platform declaration, and change nothing in `Sources`.

**A face bounded by an ellipse or a spline has that curve as its edge ([#136](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/136)).**
`DXFLoader.loadContours` and `contourFaces(of:options:)` bounded every face with the lines and
circular arcs SwiftDXF fits to an ellipse or a spline, where the shapes path has built the curve
itself since v2.8.0. A face now has the same ellipse or B-spline edge, built by the same code
(`DXFLoader.trueEdges`), and its area is the curve's: a face that is one ellipse has one edge and
an area of `pi a b`, where the fit gave some twenty arcs and an area a few parts in 100,000 off.

- **How the curve is found.** SwiftDXF's contour segments do not name the entity they were fitted
  from. Each ellipse and spline is fitted again with SwiftDXF's `Entity.fitted(tolerance:)`, which
  gives the pieces its contour layer uses, and the pieces are looked for among the loops'
  segments: the same bulge to 1e-9 and ends within the join tolerance, which are the two
  quantities SwiftDXF's chainer itself joins and compares by. Pieces that follow one another
  along the fit and along a loop are replaced by the curve, either way about. No curve is placed
  by its shape alone.
- **A stretch of a curve.** Where a loop has some of the pieces and not all (another entity ends
  on the end of a piece, as where a spline runs a little past the corner it was drawn to), the
  curve is cut to the stretch, between two points OCCT finds on it within 1e-7 mm.
- **Ends.** A line or arc beside a curve is drawn to the end of the curve, since SwiftDXF may
  have moved the loop's own point within the join tolerance and OCCT joins only ends that meet.
  An ellipse that is a loop on its own and stops short of a whole turn by a rounding (`6.283185`
  for 2 pi) is the whole ellipse.
- **Every wire goes the way its loop does.** OCCT gives a wire the direction of its first edge.
  An edge that the loop goes against (a curve drawn the other way, and an arc that bulges
  clockwise, which is built counter-clockwise) is now added turned about, so `outerWire` is
  counter-clockwise as documented whatever its first edge is. Before this, and with no curve
  in it, a loop whose first segment was a clockwise arc gave a clockwise `outerWire`.
- **New, additive:** `DXFContourFace.trueCurves` (the identities of the entities that are edges of
  the face as themselves), `DXFContourFace.fittedCurves` and `DXFContourResult.fittedCurves`
  (each ellipse or spline found on a boundary and left as its fit, with `entityIndex` and a
  `reason`: `.partNotCut`, `.curveNotBuilt`, `.endsApart`, `.boundaryNotBuilt`). No run that was
  found keeps its fit without an entry. A face that is not valid with its curves, where the face
  of the fit is, is the face of the fit.
- **Unchanged, and now said:** `DXFContourFace.contour` is still SwiftDXF's fitted shape, `area`
  its analytic area, and `maxFitDeviation` and the `.fittedCurves` warning SwiftDXF's account of
  its fit; they bound how far `contour` is from the face. Measure a face with
  `Face.area(tolerance:)`: `Shape.surfaceArea` was 0.02 % out for a face under a B-spline of three
  spans.
- **Not covered:** two curves that meet within the join tolerance and not within 1e-7 mm are one
  curve and one fit (`.endsApart`); a stretch that ends at a point that is not on the curve keeps
  its fit (`.partNotCut`); a loop that has only a stretch from the middle of a curve, with neither
  of the curve's ends on it, has it as lines and arcs, and the curve is in neither `trueCurves`
  nor `fittedCurves`. [#149](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/149) holds the three, and the cost. The rules are in
  [the ShapeLoader reference](reference/ShapeLoader.md#faces-bounded-by-an-ellipse-or-a-spline).
- **On real drawings.** Thirteen DXF files that hold ellipses or splines (1,210 of them, most on
  no closed region): 225 are edges of a face as themselves, in 66 faces, and 30 found on a face
  kept a fit (22 `.endsApart`, 4 `.partNotCut`, 4 `.boundaryNotBuilt`). Eight of the 66 faces are
  not valid, and neither is the face of their fit; every outer wire of the 1,852 faces goes
  counter-clockwise. The area of each face with
  a curve was within 5 % of its boundary's length times `maxFitDeviation + 0.01` mm of the
  contour's. `contourFaces` took from as long to 5.5 times as long as it did with the fit alone
  (18.3 s against 9.3 s over the thirteen, of which SwiftDXF's `contours` is 8.1 s): each curve
  that reaches a loop is fitted twice, and each face that gets a curve is checked with
  `Shape.isValid`, which is most of it on a sheet whose one face has hundreds of holes (6.1 s
  against 1.1 s on the worst file, for 12 curves).

`DXFContourCurveTests` (18 tests, 19 cases) holds a whole ellipse, an ellipse as a hole, an
elliptical arc closed by a line, a spline as one side of a loop each way about, two splines end
to end, a drawing in inches, a layer that is not read, the first and the last stretch of a curve,
the rounded ellipse, the direction of the outer wire, and each reason a fit is kept, with the
area of each face against the curve's own.
`PlanarEdgeCharacterizationTests` pins the spline fixture as one B-spline edge and one line (it
was 22 arcs and a line) and the ellipse hole as one ellipse edge (20 arcs).

**An ellipse or a spline built as a fit is `.fitted`, and `.notBuilt` is again only what is not in
the compound (#135).** Where OCCT will not build an `ELLIPSE`'s or a `SPLINE`'s own curve, the
shapes path (`ShapeLoader`, `DXFLoader.load`, `DWGLoader`, `JWWLoader`) puts the lines and circular
arcs fitted to it in the compound and counts the entity. Since v2.8.0 that count was a `.notBuilt`
warning, the kind of geometry that made no edge, so a caller that read `.notBuilt` as "missing
from the compound" was wrong about these, and only the message said otherwise. It is now the new
`DrawingWarning.Kind.fitted`, with the same `type`, `layer`, `count` (entities) and message as
before. `.notBuilt` counts only what has a size and is not in the compound: an entity, a polyline's
segment or a fit's piece that OCCT made no edge of, and, with no `type`, edges that could not be
joined. An entity whose fit has no piece that OCCT builds is not `.fitted`: its pieces are
`.notBuilt`. A caller that looked for the fallback under `.notBuilt` must look under `.fitted`.
`DrawingLoader` gives neither, as before. Nothing else about the read changes: the same edges are
in the compound.

**New public API surface, so this release is a minor.** `DrawingWarning.Kind.fitted`.

**A source break for one kind of caller.** A `switch` over `DrawingWarning.Kind` with no `default`
stops compiling, because a case was added to a public enum, the same shape as the cases of v2.3.0,
v2.6.0 and v2.7.0. `Kind`'s doc comment has said since v2.3.0 that a case is added in a minor
release and that a `switch` over it takes a `default`. Nothing in this package's `Sources` switches
over `Kind`; whether any consumer does without a `default` was not checked.

**What was checked.** `ShapeFitTests`: a forced fallback of a spline and of an ellipse, and a spline
OCCT 8.0.2 itself refuses, each give one `.fitted` warning with the type, layer and count and no
`.notBuilt`; a new test reads an ellipse forced to its fit beside a line with an infinite
coordinate and finds the ellipse under `.fitted` alone and the line under `.notBuilt` alone.
`ShapeDroppedWarningTests` holds the tally's kind for the cause. The tests' list of the kinds only
the shapes path gives (`DrawingWarning.isShapesPathOnly`) and the pair fixtures' count of what was
not built as drawn (`PairEdges.unbuilt`) take in `.fitted`, so the pair suite still expects no
fallback in any file. Run serially (`OCCT_SERIAL=1 swift test --parallel --num-workers 1`) on a
fresh resolve (OCCTSwiftPDF 0.5.0), `OCCTSwiftIOTests` is 299 tests in 31 suites (the 298 of the
entry below and the new one) and `MeshIOTests` 20 in 3, all passing.

**OCCTSwiftPDF's floor is 0.5.0, and a PDF's entities come with their line types (#143, the entities only).**
`Package.swift` asks `from: "0.5.0"` (it was `from: "0.4.0"`). With
[OCCTSwiftPDF 0.5.0](https://github.com/SecondMouseAU/OCCTSwiftPDF/releases/tag/v0.5.0) the
drawing `DrawingLoader` gives for a PDF has `entityLineTypes`, index for index with `entities`,
and `lineTypes` records, where on 0.4.0 both were empty. A solid stroke is `Continuous`
(`PDF.continuousLineType`); a dashed one has the name `PDF.lineTypeName(ofDash:)` makes of its
pattern, `PDF_` and the lengths of one period, drawn then skipped, in whole micrometres on the
sheet (`PDF_1058_706` draws 1.058 mm and skips 0.706 mm); a text has none. `lineTypes` holds
`Continuous` and one record for each dashed name in use, with the pattern in millimetres (a dash
positive, a gap negative). `DrawingLoader` passes both on as read: no signature changes, no enum
gains a case, and nothing here names or maps a line type. What a caller sees change is that
`drawing.lineTypeName(ofEntityAt:)` and `drawing.effectiveLineType(ofEntityAt:)` now answer for
a PDF.

**The edges of a PDF's drawing say which of them were dashed, through the edge sources below.**
The shapes path builds an edge of each entity and keeps no line type on the edge itself, for a
drawing of any format; what it now keeps is the entity each edge came from. For a PDF a caller
passes `result.drawing` of the `DrawingLoader` read to `DXFLoader.shapes(of:)` and asks the
drawing for `effectiveLineType(ofEntityAt:)` of each edge's source.

`DrawingLoaderPDFLineTypeTests` (3 tests) reads one hand-made page through `DrawingLoader`: a
line and a circle of four Bezier curves stroked solid, a line and a circle stroked `[3 2] 0 d`,
a text, two lines under a second pattern `[6 1.5] 0 d` that is set with no `q` and `Q` round it,
and a line after `[] 0 d` takes it off. It asks for `Continuous` on the solid ones,
`PDF_1058_706` and `PDF_2117_529` on the dashed ones and no line type on the text; for the
records `Continuous`, `PDF_1058_706` and `PDF_2117_529`, in that order, the second with the
pattern 1.058 and -0.706 and a period of 1.764 mm and the third 2.117 and -0.529; and, of the
same page with no dash, for `Continuous` on every stroke and one record. `PDFFixture` gains
`dashed(_:on:off:)`; no file is added. With the dash operator taken out of `dashed` two of the
three tests fail (three expectations: the names on the entities, the list of records and the
dashed record), and the page with no dash still passes.

**No PDF of the pairs has a whole circle its DXF has not ([OCCTSwiftPDF#36](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/36)).**
OCCTSwiftPDF 0.5.0 joins arcs of one circle only where they are stroked alike. On
`lofted-freeform` from CoreGraphics, the circle of radius 22 that 0.4.0 gave whole, with a hidden
arc the page draws dashed joined to two solid ones, is two arcs: the solid ones as one arc of
312.35 degrees (`Continuous`) and the dashed one of 47.66 degrees (`PDF_3000_2000`). That PDF's
edges are 34 lines, 2 circles, 10 arcs, 3 elliptical arcs and 16 splines (3 circles and 8 arcs
on 0.4.0), and the chord PDF of the same drawing has 3 arcs (2 on 0.4.0); the edge counts of the
other seven PDFs and every share in `Fixtures/Pairs/README.md` measure as they did, to the three
places written there. `SyntheticPairEdgeTests` allowed that pair one circle beyond its DXF's
(`extraCircles: 1`); the allowance is removed, so every pair is held to none, and the suite
passes with no other change (7 tests, 59 cases). Its check of such a circle, that arcs of the
DXF cover its whole turn, now runs for no pair, so `PairEdgesCoverTests` (4 tests) holds the
measure itself on drawings made in the test: a whole turn, a quarter left bare inside and across
0 degrees, arcs that overlap, and arcs of another radius.

**What was checked.** Run serially on a fresh resolve (OCCTSwiftPDF 0.5.0, OCCTSwift 4.1.0,
SwiftDXF 0.7.1), `OCCTSwiftIOTests` is 298 tests in 31 suites and passes.

**An edge of a drawing's compound names the entity it came from
([#143](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/143)).** The shapes path (`ShapeLoader`
on a DXF, a DWG or a JWW) returned one compound of edges with nothing to say which entity an edge
was, so its layer, its identity and its line type were lost at that step, and a caller could not
tell a hidden line from a visible one. New public API, all additive:

- `ShapeLoadResult.edgeSources: [DrawingEdgeSource]`: one for each edge of the compound, in the
  order of `shapes[0].subShapes(ofType: .edge)`. `DrawingEdgeSource` has `entityIndex`, the index
  into the drawing's `entities`, and `piece`: the segment of a polyline (the index of the vertex
  it starts at), 1 for the line that closes a spline, the place of a fitted line or arc along an
  ellipse or a spline OCCT would not build as its own curve, and otherwise 0. `layer` is the
  entity's layer, which SwiftDXF's `DXF.Entity` does not offer in public.
- `ShapeLoadResult.drawing: DXF.Drawing?`: the drawing those indices are of, as the shapes path
  read it (block references expanded, attributes as `TEXT`). From a source a caller reaches
  `drawing.entities[i]`, `drawing.identities[i]` and
  `drawing.effectiveLineType(ofEntityAt: i)`.
- `DXFLoader.shapes(of:)` is public: the drawing-to-edges step the three loaders share, for a
  `DXF.Drawing` already read (by `DrawingLoader`, for one). It was internal, so a drawing in hand
  could not be turned into edges from outside the package. Its `curves:` parameter stays internal.

`ShapeLoadResult.init` gains `drawing:` and `edgeSources:` at the end, both defaulted, so every
existing call compiles unchanged. Both are `nil` and empty for STEP, IGES, STL, OBJ, BREP, a
manifest and `DXFContourResult.shapeLoadResult`. The compound itself is unchanged: the same
edges in the same order, and the same warnings.

What was decided, and what was not done. The issue offered a filter by line type in place of the
sources; the sources were chosen because a caller builds any filter from them (by line type, by
layer, by block) and a filter gives back no source. The vertex of a `POINT` is in the compound
and is not an edge, so it has no source. `DXFLoader.loadContours` is unchanged and still chains
a dashed line into a region: `DXF.Contour.Options` chooses by layer only, which is SwiftDXF's to
extend.

Checked by `ShapeEdgeSourceTests` (9 tests, no file outside the repository). One drawing holds
each entity in a band of x of its own (two lines, an arc, a circle, a polyline of four segments
with one of no length and one an arc, an ellipse, a spline closed by a line and an open one, a
line in a block, and a text, a point, a line of no length and a solid fill, which make no edge):
the sources are as many as the edges, each edge lies in the band of the entity its source names,
and the pieces are those listed above. The same holds with the fallback fit forced through
`curves:`. A DXF written for the test, with an `LTYPE` and a `LAYER` table, is loaded through
`ShapeLoader` and its dashed edges picked out by `effectiveLineType(ofEntityAt:)`: a line with
the line type on it, one that takes it from its layer, one in a block, a polyline's two segments
and a circle, and not the solid line. `PDFEdgeSourceTests` (1 test) does the same from a PDF
page of `PDFFixture`'s with a solid line and circle and a dashed line and circle: read by
`DrawingLoader`, passed to `DXFLoader.shapes(of:)`, and the two dashed edges picked out. The
forced fallback's warnings are `.fitted` and none is `.notBuilt` (#135). Run serially on a fresh
resolve (OCCTSwiftPDF 0.5.0), `OCCTSwiftIOTests` is 309 tests in 33 suites (the 299 of the `.fitted` entry and
these 10) and `MeshIOTests` 20 in 3, all passing.

Tests only: nothing in `Sources` changes.

**The entities a PDF gives are tested as entities (#134).** `SyntheticPairEdgeTests` holds a PDF's
BRep edges to its DXF's, so a change that still gave edges in the right places could pass it.
`DrawingLoaderPDFEntityTests` (5 tests) reads one hand-made page through `DrawingLoader`: a line,
an ellipse of four Bezier curves (semi-axes 120 and 60 points, turned 30 degrees) and one smooth
path of three Bezier curves that bends both ways. It asks for one `.line`, one `.ellipse` and ONE
`.spline`, in that order; for `:FITTED` at the end of the identity locator of the ellipse and the
spline and not of the line; for the line's two ends within 0.001 mm; for the ellipse's centre within 0.001 mm, its semi-axes within 0.03 %,
its major axis within 0.01 degrees and a whole turn; and for a spline of degree 3 whose ends are
the path's within 0.001 mm and which lies within 0.001 mm of the three curves as drawn, each way
(49 places on the curves against the spline, 241 on the spline against the curves). The page is
`PDFFixture`'s, which gains `ellipse(center:semiMajor:semiMinor:rotation:)` and `curves(from:_:)`;
no file is added. With the read switched to `page.drawing()`, which recovers nothing, the four
tests of the curves fail (five expectations: seven splines, no ellipse, no tag).

**Two of the pair fixtures are regenerated, and the figures v2.8.0 quotes from them move (#141).**
The generator of the synthetic PDF and DXF pairs wrote a circle or a circular arc that the
hidden-line projection returns as a B-spline as `SPLINE`. `revolved-spline-first-std-plain` and
`lofted-freeform-first-std-plain` in `Fixtures/Pairs` held such curves; their DXF, both PDFs and
both manifests are replaced with the regenerated ones, which type them `CIRCLE`, `ARC` and
`ELLIPSE`. The other three drawings held none: their DXFs and chord PDFs are byte for byte what
the generator writes now, and their CoreGraphics PDFs differ from it only in `/Producer`, so they
stay. In all four CoreGraphics PDFs `/Producer`, which named the build of macOS that wrote the
file, is overwritten with `Quartz PDFContext` and spaces to the same length; nothing read from
them changes, and the fixtures' README now lists the steps a file goes through before it is put
there. The edges of the two DXFs, before and after: 30 lines, 4 circles, 2 ellipses and 16 splines
are 30 lines, 8 circles, 2 ellipses and 12 splines; 34 lines, 2 circles, 4 arcs and 18 splines are
34 lines, 2 circles, 6 arcs, 6 elliptical arcs and 10 splines. No reader changed, so every
difference below is the truth getting better, not the read:

| Pair | Before | After |
| --- | --- | --- |
| `revolved-spline` / `coregraphics`, splines as the same curve | 0.394 | 0.634 |
| `revolved-spline` / `occtswift-0.01`, splines | 0.156 | 0.250 |
| `lofted-freeform` / `coregraphics`, arcs | 0.995 | 0.996 |
| `lofted-freeform` / `coregraphics`, elliptical arcs | none in the DXF | 0.754 |
| `lofted-freeform` / `coregraphics`, splines | 0.547 | 0.804 |
| `lofted-freeform` / `occtswift-0.01`, arcs | 0.584 | 0.935 |
| `lofted-freeform` / `occtswift-0.01`, elliptical arcs | none in the DXF | 0.754 |
| `lofted-freeform` / `occtswift-0.01`, splines | 0.264 | 0.573 |
| `lofted-freeform` / `occtswift-0.01`, curves that stay curves | 0.691 | 0.776 |
| whole circles a PDF has that its DXF has not, over the nine pairs | 8 (4, 3 and 1) | 1 |
| chords of no length, in the chord PDF of `lofted-freeform` | 19 | 0 |

So over the nine pairs the PDF holds as the same curve, by length, 0.94 to 1.00 of the DXF's arcs
(0.58 to 1.00 in v2.8.0's entry), 0.75 to 0.96 of its elliptical arcs (0.85 to 0.96) and 0.25 to
0.80 of its splines (0.16 to 0.66); from a writer of chords 0.68 to 0.99 of the curves' length is
still a curve, as before (`revolved-spline` is unchanged at 0.683). The pieces a writer of Bezier
curves leaves are as they were: the 12 splines of `revolved-spline` are 43 splines, 31 arcs and 3
elliptical arcs from CoreGraphics (44, 31 and 3 for the 16 it had). On OCCTSwiftPDF 0.4.0 one whole
circle was left beyond a DXF's, in the right place: three arcs of the DXF make one circle of radius
22, which CoreGraphics draws as three strokes and the PDF gave whole. One of the three is a hidden
arc that the page draws dashed, and the read joined it with the two solid ones; on 0.5.0 it does
not, as the entry above says
([OCCTSwiftPDF#36](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/36)).
The same DXF holds a second whole turn in three arcs, a circle of radius 18, which the PDF gives
as one arc of 356.09 degrees and a spline of 1.23 mm and not as a circle. The edge counts of each
PDF are in `Fixtures/Pairs/README.md`.

`SyntheticPairEdgeTests` is tightened to the new files, and 34 of its expectations fail on the old
ones: a PDF may hold no whole circle beyond its DXF's but that one (4 and 3 were allowed on
`revolved-spline`), and that one must lie on two or more arcs of the DXF that cover the whole turn
between them, with no stretch of more than 0.01 degrees left bare (the union of their spans about
the centre, so arcs that overlap do not hide a gap; 0.0000 is measured); no file may give a
`.degenerate` or `.notBuilt` warning (19 were allowed for one PDF); the spline floors are 0.61 and
0.23 for `revolved-spline` (0.37 and 0.13) and 0.78 and 0.55 for `lofted-freeform` (0.52 and 0.24),
whose arc floor from chords is 0.91 (0.55), whose curves must stay curves for 0.75 (0.66), and which
gains a floor of 0.73 for its elliptical arcs; and the spline limits of the two CoreGraphics PDFs
are 53 and 20 (55 and 21). The suite is still 7 tests and 59 cases.

**PDF and DXF reads timed in a release build (#138).** v2.8.0 gave two speed figures from debug
builds and said a release build was not measured. Both are now measured, as processor time, on a
machine that was busy throughout (a 1-minute load average of 40 to 181 on 10 cores), so the
seconds are an upper estimate and the ratios are the result. No source changes.

| Read | Files | Before | After | Ratio |
| --- | ---: | ---: | ---: | ---: |
| `DrawingLoader`, PDF, OCCTSwiftPDF 0.3.0 against 0.4.0 | 590 | 26.0 s (25.7 to 26.3) | 61.1 s (58.5 to 61.6) | 2.36 |
| the same, 0.3.0 against 0.5.0, the floor | 590 | 26.0 s | 61.7 s (60.1 to 62.3) | 2.38 |
| `ShapeLoader`, DXF with splines, v2.7.1 against v2.8.0 | 37 | 9.94 s (9.83 to 10.07) | 10.03 s (9.92 to 10.07) | 1.01 |

- **A PDF read is 2.4 times as long on OCCTSwiftPDF 0.4.0 and 0.5.0 as on 0.3.0, in a release
  build too.** The median of six passes of each version over 590 real PDFs (452 read, 137 refused
  as scanned, 1 that does not open), with the least and the greatest. The median file takes 2.0
  times as long and one in ten over 4.1 times; the longest read goes from 0.84 s to 1.42 s. A
  profile of three of the drawings puts 64 % of the read on 0.5.0 in the step 0.4.0 added, the
  typed recovery (the ellipse test alone 35 %), so what would shorten it is in OCCTSwiftPDF
  ([OCCTSwiftPDF#30](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/30)) and not here.
  **These are not the 85 files of the debug figure** (39 s and 143 s, 3.7 times): no record says
  which they were. The 84 files of the set outside its two largest folders take 4.2 s and 6.4 s,
  1.5 times.
- **A DXF with splines loads no slower that can be measured.** The 1.01 is inside the spread of
  seven passes. SwiftDXF's parse is 96 to 97 % of the load; what is left, the edges and warnings,
  is 285 ms on v2.7.1 and 317 ms on v2.8.0 over the 37 files (1.11 times, 32 ms), and on 7021N13,
  the drawing v2.8.0 quoted, 59 ms and 85 ms of a load of 1.78 s. So the debug figures there
  (0.62 s and 0.76 s) cannot be of the whole load, which takes longer in a release build; what
  they timed is not recorded.
- **Where it is.** `docs/reference/DrawingLoader.md` ("What a read costs", under PDF) and
  `docs/reference/ShapeLoader.md` ("What it costs", under "Ellipses and splines") have the files,
  the method, the figures by folder and by file, and the profile. The harness is a scratch
  executable and is not in the repository.
- **Not measured.** An idle machine, so the time a caller waits (the wall clock of the PDF
  passes was 49 to 574 s and says only how busy the machine was); DWG and JWW on the shapes
  path; memory.

**visionOS is no longer declared (#139). This removes a declared platform, and no caller could
have built for it.** `Package.swift` no longer declares `.visionOS(.v1)`; iOS 18 and macOS 15 are
unchanged, and no source changes. As declared, neither product built for visionOS (Xcode 27.3, a
fresh resolve: OCCTSwift 4.1.0, OCCTSwiftPDF 0.5.0, SwiftGLTF 1.0.7, with `xcodebuild build -scheme
<product> -destination 'generic/platform=visionOS'`): `OCCTSwiftIO` stops at `OCCT.xcframework`,
which has an iOS, an iOS Simulator and a macOS library and no other (four errors, all "no library
for this platform was found"), and `MeshIO` stops at "The package product 'SwiftGLTF-product'
requires minimum platform version 2.0 for the visionOS platform, but this target supports 1.0". So
the declaration promised a platform nothing here could be built for, as the tvOS one did until
v2.6.0. SwiftPM cannot rule a platform out, so this is the declaration going and nothing else.
With it gone `OCCTSwiftIO` fails for visionOS exactly as before, and `MeshIO`, which does not link
OCCT, builds: Xcode now compiles it for visionOS 2.0, the floor SwiftGLTF asks for. That is a side
effect and not support: nothing ran on visionOS, and CI does not build for it. visionOS comes
back when OCCTSwift ships an `OCCT.xcframework` with a visionOS library, and then as
`.visionOS(.v2)` or later
([OCCTSwift#978](https://github.com/SecondMouseAU/OCCTSwift/issues/978), where the missing library
was reported, is closed, and 4.1.0 still has none, so that issue does not track one). Both products still build for iOS (`generic/platform=iOS`, BUILD
SUCCEEDED, on OCCTSwiftPDF 0.5.0; `OCCTSwiftIO` also on 0.4.0, for #138) and for macOS.
`okf/references/platforms.md` has the measurements and what to do when the kernel has a library.

## v2.8.0 (2026-12-23)

What a drawing holds now reaches OCCT as the geometry it is. An ellipse is an ellipse edge, a
spline is a B-spline edge, and a circle, arc, ellipse or smooth curve a PDF drew as Bezier curves
or chords is a `.circle`, an `.arc`, an `.ellipse` or one `.spline` in `DrawingLoader`'s entities,
where each was lines and circular arcs fitted to the curve, or a spline for each Bezier curve, or
chords. OCCTSwiftPDF's floor is 0.4.0. No signature changes and no enum gains a case. What a caller of `ShapeLoader`, of
`DXFLoader.load`, of `DWGLoader`, of `JWWLoader` or of `DrawingLoader` on a PDF gets does change,
and what changes is listed first.

**Callers of the shapes path (`ShapeLoader`, `DXFLoader.load`, `DWGLoader`, `JWWLoader`) will
notice:**

- **An `ELLIPSE` is one ellipse edge** (`Edge.curveType == .ellipse`), with the major axis and
  parameter range the drawing gives it, where it was lines and circular arcs fitted within a
  tolerance. A JWW writes an elliptical arc as an `ELLIPSE`, and it is one ellipse arc edge, with
  its end points where the DXF says. A ratio of 1 is a circle edge, and a circle drawn as an
  ellipse is one circle edge where it was two half-turn arcs.
- **A `SPLINE` with control points is one B-spline edge** (`.bsplineCurve`) of its control points,
  knots, degree and weights, where it was lines and arcs within a tolerance, so a drawing with
  many splines has fewer edges: 7021N13, the drawing #75 was measured on, has 465 splines and went
  from 4,767 edges to 4,376, each spline one edge (435 B-spline edges, 30 that are exactly a line or
  an arc). Over 26 DXF and DWG files with 1,841 splines and 349 ellipses the compound went from
  57,202 edges to 56,194, and over 211 JWW and DXF files with 3,066 ellipses from 1,130,878 to
  1,127,846. The edge is within SwiftDXF's own evaluation of the spline, `DXF.Spline.point(at:)`,
  to a billionth of the control polygon: the build is checked against it, at the ends and in the
  middle of each span, and a spline that disagrees is a fallback (below). A spline with an
  unclamped knot vector, such as AutoCAD writes a periodic spline with, has the range of its
  knots from `knots[degree]` to `knots[n]`, as SwiftDXF gives it, and a closed periodic spline is
  one closed edge.
- **A spline that is exactly a line, one circle or one arc is still that edge** (what #75 kept),
  and now a whole circle is one circle edge and an arc of more than a half turn is one arc edge,
  where the fit gave pieces of at most a half turn.
- **A spline of fit points alone** (a DWG of R2013 or later can hold one, with no control points)
  is a B-spline through all of its fit points, which is OCCT's interpolation, a cubic that is
  closed on itself when the spline is closed. SwiftDXF flattens such a spline as a Catmull-Rom
  curve, so this differs from it between the fit points: by up to 49 of the old fit's tolerances
  on `TS1.dwg` and 13 on `carriage.dwg`, the two sample drawings that have them (both pass through
  every fit point). The file's end tangents are not read. `TS1.dwg` went from 45 edges to 17. Two
  fit points are a line.
- **A spline flagged closed whose curve does not end where it began** gets a line that closes it,
  as SwiftDXF's fit and flattening already closed it, so the compound is one closed loop of edges.
- **Where OCCT will not build the curve, or builds one that is not what SwiftDXF evaluates, the
  entity is the #75 fit and a `.notBuilt` warning counts it:** `N SPLINE entities on layer L could
  not be built by OCCT as the curve itself, so they are in the compound as lines and arcs fitted
  to them` (and `ELLIPSE`). The count is of entities and the geometry is in the compound, which
  `.notBuilt` did not say before, so its message and its documentation now do. No `Kind` was
  added, because a new case breaks a consumer's exhaustive `switch`. OCCT 8.0.2 does refuse one
  spline in a realistic form, a degree-2 spline whose interior knot repeats more than its degree
  (knots `0 0 0 1 1 1 2 2 2`), and a test holds it. None of the 2,961 splines and
  3,415 ellipses of the real drawings below fell back.
- **`.degenerate` now means no size for an ellipse or a spline too:** an ellipse with no major
  axis or no sweep, and a spline of one point or whose points are all the same, `have no size`,
  where it was "a fit with no pieces". The counts did not change on those drawings.
- **The contour layer is unchanged.** `DXFLoader.loadContours` chains and bounds faces with
  SwiftDXF's lines and bulge arcs, so an ellipse or spline that bounds a face is still a fit of
  lines and arcs there, within the tolerance in millimetres. A face bounded by a B-spline needs
  a different path, which this does not add. The DXF, DWG and JWW loaders share
  `DXFLoader.shapes(of:)` and agree: a JWW's ellipses are checked against the `ELLIPSE` entities
  of the same drawing as `DrawingLoader` reads it.
- **Speed.** The fit that decides whether a spline is exactly a line or a circle is still run for
  every spline, as it was, and the build and its check are added: in a debug build 7021N13 reads
  in 0.76 s where it read in 0.62 s, and the 211 JWW and DXF files in 3.1 s where they read in
  3.0 s. A release build is not measured.

The tolerance (one ten-thousandth of the drawing's diagonal, in the drawing's units) is still not
exposed. It now only decides which splines are exactly a line or an arc, and sizes the fallback.

**Callers of `DrawingLoader` on a PDF will notice:**

- **A circle or arc drawn as Bezier curves, or as short lines, is a `.circle` or an `.arc`**, where
  it was `.spline`s, usually four to a circle. `DrawingLoader` reads the page with OCCTSwiftPDF's
  `fittedDrawing()` and its default fitting, where it read `drawing()`. The `bracket.pdf` fixture
  is now `["LINE": 6, "POLYLINE": 2, "CIRCLE": 1, "TEXT": 1]`, the same entities as
  `bracket.dxf`, where it was four splines for the circle. Each such entity's identity locator
  ends in `:FITTED`, so what the page drew can be told from what was recovered. The fitting
  options are OCCTSwiftPDF's and are not passed on, so a change to its defaults is taken here.
- **An ellipse or an elliptical arc is an `.ellipse`, and a smooth curve is one `.spline`**
  (OCCTSwiftPDF 0.4.0, which `Package.swift` now asks for, `from: "0.4.0"`). Its release notes:
  `fittedDrawing()`'s default output changes, so that an ellipse or elliptical arc is `ELLIPSE`, a
  chain of smooth Bezier curves is one `SPLINE` where it was one for each curve, and a flattened
  curve that no conic fits is one spline where it was its chords; more arcs are taken from chords
  (chords a writer rounded to a coarse grid, and the odd chord at the end of a flattened arc). The
  API is source compatible, and `drawing()` is unchanged. Each of these entities is tagged
  `:FITTED` too, so **a `.spline` can now be a recovered one**; a `.spline` with no tag is one
  Bezier curve of the page. Through the shapes path (`DXFLoader.shapes(of:)` on the drawing; there
  is still no PDF in `ShapeLoader`) these are ellipse and B-spline edges, so a PDF's curves reach
  OCCT typed. A caller that counted a PDF's splines, or took every `.spline` for a curve the page
  drew, sees fewer and different ones.
- **The recovery is partial, and this is what was measured** on nine pairs of a synthetic drawing
  and its typed DXF (`SyntheticPairEdgeTests`, below; the tables are in
  `Tests/OCCTSwiftIOTests/Fixtures/Pairs/README.md`). Lines, whole circles and whole ellipses came
  back as themselves on every pair, and within 0.05 mm nothing was missing and nothing added. As
  the same curve, by length: arcs 0.58 to 1.00, elliptical arcs 0.85 to 0.96, splines 0.16 to
  0.66. A writer of Bezier curves (CoreGraphics, cairo) kept every curve a curve but in pieces,
  because a short Bezier curve of an ellipse or a spline can pass for an arc: 16 splines of one
  drawing were 44 splines, 31 arcs and 3 elliptical arcs, and the 12 elliptical arcs and 12
  splines of another were 8 elliptical arcs, 21 splines and 20 arcs. A writer of chords left
  chords: 0.68 to 0.99 of the curves' length was a curve, and the rest lines. Where the DXF holds a circle as a spline, the PDF gives
  the circle. OCCTSwiftPDF's own limits are in its 0.4.0 release notes: on synthetic drawings
  from cairo, CoreGraphics, Inkscape and LibreOffice 26 to 46 % of the length read as arc is
  truly arc, elliptical arcs are read as such for 67 % of their length and splines for 64 %;
  smoothing chords into a spline rounded a real corner in 6 of 2,847 runs over 326 paired
  drawings; two arcs of different radii that meet smoothly can be read as one elliptical arc; and
  recovery takes about 1.7 times as long over its corpus.

**What was checked.** Run serially against OCCTSwiftPDF 0.4.0, `OCCTSwiftIOTests` is 286 tests in
28 suites and `MeshIOTests` 20 in 3, all passing (259 and 20 before; 279 in 27 suites before
`SyntheticPairEdgeTests`; the other 279 pass on 0.4.0 with no change to them. Of its seven tests,
four need 0.4.0 and failed on 0.3.0: whole circles and ellipses, the same-curve shares, curves
that stay curves, and the spline limit. The test of the DXF alone and the test of lines passed on
0.3.0, as did the test of places in the form it then had, a share of length). Real drawings (26 files under `dwg-samples`,
`external-dxf-library`, `McMaster`, `librecad-parts`, `railway`, `curated` and `simple`, and 211 JWW
and DXF files) were read by the old fit and the new edges and compared: no entity fell back, the
`.degenerate` counts are identical, and over the files in `dwg-samples`, `McMaster`, `tecs-pairs`
and the JWW folder the old fit lies within 0.6 of a tolerance of the new edge for every ellipse and
every spline that has control points, as #75 measured. Existing tests that
changed, and why:

- `ShapeFitTests` asserted lines and arcs for an ellipse and a spline; it now asserts the curve
  (25 tests: ellipse and ellipse arc edges, the swapped axes of a ratio above 1, a rational, a
  clamped, an unclamped, a closed and a fit-point spline, a spline that is a line, an arc or a
  circle, the fallback and its count, and the one spline OCCT refuses).
- `PlanarEdgeCharacterizationTests` pinned an ellipse as the lines and arcs of the #75 fit (a
  circle-ratio ellipse as two half arcs); it pins the ellipse edge, from the formula and, for a JWW, from the
  `ELLIPSE` entities of the same drawing.
- `ShapeDroppedWarningTests`: the `.degenerate` wording is "have no size", and the tally has the
  new fallback entry.
- `DXFContourTests.legacyLoadFlattensSplines` is `legacyLoadKeepsSplines`: the fixture's spline is one
  B-spline edge, and with the line that closes it the legacy load has two edges, where it had more
  than two, chords then arcs.
- `DrawingLoaderPDFTests`: the paired DXF and the CoreGraphics writer expect a circle where they
  expected four splines, and three tests are new (a circle of four Bezier curves, half of one, and
  an S-shaped curve that stays a spline).

**A PDF's edges against the DXF of the same drawing.** `SyntheticPairEdgeTests` (7 tests, 59
cases) reads nine pairs of five made-up drawings in `Fixtures/Pairs`, each a DXF with typed
entities and the PDF of the same sheet from a producer of Bezier curves (CoreGraphics, cairo) or
of chords, through `DrawingLoader` and the shapes path, and compares the edges by OCCT's curve
type and by centre, radius, semi-axes and place on the sheet. Every line is a line, every whole
circle and whole ellipse of the DXF is one such edge of the PDF with its centre within 0.002 mm
and its size within 0.03 %, one to one, and each edge of either drawing lies within 0.05 mm of
an edge of the other at its two ends and at 16 points between them (asked of every edge, both
ways, so none is missing, added, cut short or run long by more than that; one PDF's 19 chords of
no length, where the file repeats a point, are counted and expected).
Arcs, elliptical arcs and splines are held to floors a little under what was measured, which
`Fixtures/Pairs/README.md` lists (arcs 0.58 to 1.00 of the DXF's length, elliptical arcs 0.85 to
0.96, splines 0.16 to 0.66). The ellipse and spline floors are what OCCTSwiftPDF 0.4.0 recovers,
and the floor is 0.4.0 for it: on 0.3.0 the suite failed with 24 issues (no ellipse edge, no
elliptical arc, one B-spline edge for each Bezier curve), which is kept as the record of what the
suite catches.

## v2.7.1 (2026-12-17)

`Package.swift` asks SwiftDXF `from: "0.7.1"`, OCCTSwiftPDF `from: "0.3.0"` and OCCTSwift
`from: "4.0.2"`. No source changes, and no switch in this package gains a case (OCCTSwiftPDF 0.3.0
adds `PDF.TextDecoding.ocr`, which nothing here switches over). A fresh resolve of 2.7.0 already took
the newest of each, because `from:` admits later releases; the floors are raised so that a consumer
whose `Package.resolved` is older takes them with an update of this package, and so that what the
docs describe is what the declared versions give. Two tests are new, one for each change below that
alters a result, so that a lower version no longer passes.

- **SwiftDXF 0.7.1: a rebuilt linear dimension's `defPoint2` and `defPoint3` are out along its
  extension lines** ([SwiftDXF#59](https://github.com/SecondMouseAU/SwiftDXF/issues/59)), as far as
  each line's far end, where 0.7.0 gave its arrow points on the dimension line. An end keeps its
  arrow point where its extension line is not clear. This is a change in what
  `Options.recoversDimensions` gives for a DXF or a DWG. `measurement`, `defPoint`, `textPosition`,
  `rotation`, `kind` and `pieces` are as before. SwiftDXF advises a caller that took the dimension
  line to run from `defPoint2` to `defPoint3` to take it through `defPoint`, along `rotation`
  (`.linear`) or parallel to that pair (`.aligned`). A JWW's dimensions are SwiftJWW's and are not changed.
- **OCCTSwiftPDF 0.3.0: a PDF reads as before, but for which layers are off.** `DrawingLoader` reads
  a page with `page.drawing()`, which 0.3.0 does not change. One change that its release notes do
  not list is in the source: a default configuration that says `/BaseState /OFF`, which OCCTSwiftPDF
  notes it should not, now turns off every optional content group that its `/ON` list leaves out,
  where 0.2.0 read the `/OFF` list alone and gave no layer off for it. So such a PDF's drawing has
  more layers with `isOff` set. What 0.3.0 adds (`PDF.Page.recoveringDimensions(_:)`, and the
  reading of text drawn as shapes with Apple Vision, which is opt-in) is not called, so
  `recoversDimensions` still does nothing to a PDF.
- **OCCTSwift 4.0.2 is fixes only**, with the same kernel as 4.0.1: calls that ended the process now
  return, and a fillet or chamfer builder builds again after `reset()`. Nothing here calls them.
  `OCCT.xcframework` still holds `ios-arm64`, `ios-arm64-simulator` and `macos-arm64` and no other
  library, so what builds where is as before (`okf/references/platforms.md`).

**What was checked.** Run serially, `OCCTSwiftIOTests` is 259 tests in 27 suites and `MeshIOTests`
20 in 3, all passing with the three newer releases resolved. The two new tests are
`definitionPointsFollowTheExtensionLines` (a chain of loose dimensions, whose definition points are
at the ends of its extension lines, where 0.7.0 gave the arrow points on the dimension line) and
`baseStateOff` (a PDF with `/BaseState /OFF`). With SwiftDXF pinned to 0.7.0 and OCCTSwiftPDF to
0.2.0, the first fails on all three dimensions and the second fails, and both pass with the floors
as released. Four tests were skipped for want of the files they name (three need `DWG_CORPUS`, one
`OCCTSWIFTIO_RECOVERY_DRAWING`), so no real DXF or DWG was rebuilt with SwiftDXF 0.7.1 here.
swift-format, SwiftLint and `okf validate --strict` pass.

## v2.7.0 (2026-12-16)

A JWW's line types reach the drawing, with their Japanese names as Unicode, and a string that could
not be decoded is warned of. A case is added to `DrawingWarning.Kind`, so a `switch` over it with no
`default` stops compiling. `Package.swift` asks SwiftJWW `from: "2.3.0"`.

- **Each entity of a JWW names its line type** ([SwiftJWW#56](https://github.com/SecondMouseAU/SwiftJWW/issues/56)),
  and `drawing.lineTypes` holds a record with its pattern for each one used. Before, every entity read
  as solid, so a centre line could not be told from an outline. The names of Jw_cad's own types are
  those of its DXF export (`CENTER1`); a type the file's header names keeps that name (`1点鎖線A`).
  A JWW's layer and group names still do not reach the drawing: SwiftDXF does not read the extended
  data SwiftJWW writes them as.
- **The DXF text a JWW is read through is R2007 (`AC1021`) and UTF-8**, so `drawing.version` is
  `AC1021`. Handles of a drawing with broken lines differ from those of a read with 2.2.0, so an
  entity handle stored from an earlier read may not name the same entity.
- **`DrawingWarning.Kind.undecodedText` is new** ([SwiftJWW#58](https://github.com/SecondMouseAU/SwiftJWW/issues/58)):
  strings of the file hold bytes that are not CP932. SwiftJWW now keeps every other character of such a
  string, where it lost all its Japanese, and reads a block's name as CP932, where it read it as UTF-8.

## v2.6.0 (2026-12-10)

`DrawingLoader` reads vector PDF, a DWG's source record says which SwiftDWG read it, and tvOS is no longer
declared. Because cases were added to public enums, a `switch` with no `default` over `DrawingFormat`,
`DrawingLoader.LoadError` or `DrawingWarning.Kind` stops compiling. The entries are newest first, and this release
ships with OCCTSwiftPDF 0.2.0: where a lower entry says 0.1.0, or says a `.raster` page needs images over half of it,
the entries above it are the ones that hold.

**`Options.pdfPage` reads the file once, and interprets only the page it names ([#123](https://github.com/SecondMouseAU/OCCTSwiftIO/pull/123) review).** A read of page N was two reads of the file, one with `maximumPages: 0` for the page count and one of the first N pages, so pages 1 to N-1 were interpreted to be thrown away. OCCTSwiftPDF 0.2.0 adds `PDF.read(contentsOf:pages:)` ([OCCTSwiftPDF#15](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/15), [#16](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/16)), which gives the page and the page count in one read and interprets no other page, so `DrawingLoader` uses it for the page asked for. What a caller sees is the same, but for the time and memory of the pages that are no longer interpreted:

- **A number that is no page still throws `LoadError.pageNotFound`**, with the file's own page count: zero, a negative number and one past the end each give a document with no page in it.
- **`source.page`, `source.pageCount`, the `pagesNotRead` warning, the layers and the scanned-page refusal are as before.** The page is the `PDF.Page` a read of the whole document gives for that number.
- **The search for the first page that is not empty is not changed.** It still reads the first 1, 2, 4 and so on pages, and interprets the earlier ones again each time. Reading only the new pages of each step with `pages:` would stop that, but the pages would then have to be gathered across the steps for the fallback (the first page with an image, else the first), so it is a change of its own and not made here.

No test was added: `missingPage` (-1, 0 and 3 of a file of 2 pages, with the page count in the error) and `chosenPage` (pages 2 and 3 of 3) already cover this path. With the number read as `max(requested, 1)` and the page taken as the first of the document, `missingPage` fails for -1 and 0. That no other page is interpreted is OCCTSwiftPDF's own guarantee, tested there; it cannot be seen from here. Run serially, `OCCTSwiftIOTests` is 255 tests in 27 suites (4 skipped for want of the files they name) and `MeshIOTests` 20 in 3, all passing with no known issue.

**OCCTSwiftPDF moves from 0.1.0 to 0.2.0, and `DrawingLoader` no longer works out which layer of a PDF is `0`.** `Package.swift` asks `from: "0.2.0"`. There is no `Package.resolved` in the repository, so a fresh resolve took 0.2.0 already, and with the requirement unchanged one test failed on it (`offGroupNamedZero`; the other 23 of `DrawingLoaderPDFTests` passed). What a caller of a PDF read sees:

- **Each optional content group is a layer of its own, and content in no group is layer `0`.** OCCTSwiftPDF 0.2.0 ([OCCTSwiftPDF#18](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/18)) never gives a group the name `0`: a group named `0` is `0_2`, a second group with a name already in use is `<name>_2`, and a group with no name is `unnamed`. So the layer names in `drawing.layers`, and on each entity, of a PDF with groups can differ from those of 0.1.0, which read two groups of one name as one layer. OCCTSwiftPDF's README ("Layers") has the whole of the naming.
- **`isOff` is set from `PDF.Document.layersOff` as it is.** The private special case that kept layer `0` on when the page also drew something in no group is gone, because no group is `0` any more. A file with a group named `0` that is off has layers `0` (on, with the content in no group) and `0_2` (off); it was one layer, `0`, off or on by that guess.
- **A page of images over at least a quarter of it with nothing drawn is `.raster` to OCCTSwiftPDF** ([OCCTSwiftPDF#17](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/17)); it was `.mixed` unless the images covered half of it. `isScan` is unchanged and is not expected to refuse or read a page differently: the `.mixed` branch already refused a page with no entities, and such a page is now `.raster`, which is refused. That follows from reading the two rules and was not run over the real PDFs again. `docs/reference/DrawingLoader.md` and `okf/components/pdf-drawings.md` now give OCCTSwiftPDF's rule for `.raster` and the layer naming, which they had out of date.
- **The floor is 0.2.0, not 0.1.0,** because on 0.1.0 the loader would take a group named `0` for the layer of content in no group, and the special case that told them apart is gone. The comment in `Package.swift` says so.

`offGroupNamedZero` now expects what 0.2.0 gives: layers `0` and `0_2` with only `0_2` off, and the one line of each layer on its own. With the `0_2` left out of the off layers it fails on both of its expectations. Run serially, `OCCTSwiftIOTests` is 255 tests in 27 suites, 4 of them skipped for want of the files they name (`DWG_CORPUS`, `OCCTSWIFTIO_RECOVERY_DRAWING`), and `MeshIOTests` 20 in 3; all pass, with no known issue.

**What `recoversDimensions` costs, re-timed in a release build on a near-idle machine ([#112](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/112)).** The figures v2.4.0 published were taken on a machine at a load average of 275 to 370 on 10 cores, on SwiftDXF 0.6.1 and SwiftDWG 0.2.0, over 14 DWGs none of which recovered a dimension. `docs/reference/DrawingLoader.md` ("What it costs", and the `recoversDimensions` row of its options table) now has the figures of a re-run, with the 2120 added. Docs only: no library source, no public API and no tests changed. What a reader should know:

- **The same 14 DWGs read in about half the time and cost the same in proportion.** With the option on, a read took 1.02 to 2.01 times as long and recovered nothing, as before: 1.85 times on `carriage.dwg` (24 ms without, 44 ms with; it was 1.90 times) and 2.01 on `gh44-error.dwg` (61 ms and 123 ms; it was 2.02), 1.13 to 1.17 on eight others and 1.02 to 1.04 on four. The most it added to any of the 14 was 62 ms. The entity counts are the ones the first run had (`carriage.dwg`'s approximate count of number texts is 53 here and was 52, the rule not having been kept exactly).
- **A drawing that holds loose dimension pieces is now timed: `2120_from_2120j.dxf`, which SwiftJWW wrote from the 2120 (Jw_cad did not).** The option recovered 29 dimensions at 1:80, none unexplained, and the read took 2.13 times as long (17.1 ms without, 36.4 ms with; rebuild alone 17.5 ms).
- **The hand-made drawings were re-timed** (the 100 by 60 cells of chains, the tiny lines spread or packed, and new: number texts with no lines). The ratios hold (2.5 times with 30 dimensions recovered, 11 times with 30,720) and the milliseconds are about half the earlier ones. Per recovered dimension the option adds 10 to 12 microseconds up to 480, 14 at 1,920, 23 at 7,680 and 60 at 30,720. A number text with no line near it adds 3.5 microseconds. 64,000 tiny lines packed into one corner add 2.2 s and spread over the area 0.19 s.
- **The method is the earlier one, with more reads:** `DrawingLoader.read(from:options:)` in a release build, a warm-up read, then 11 reads of each configuration alternating with the order swapped every other round, and the rebuild alone timed on the drawing already read, in a scratch executable that is not in the repository. It is 6 batches in fresh processes (66 reads of each configuration, median with least to greatest), started only when the 1-minute load average was under 6 and no compiler, linker or build-tool process was using more than a tenth of a core; `uptime` before and after each batch read 2.6 to 4.8. The backup and storage-management daemons were using up to about one core each at the batches' starts (the figures include their effect), and one batch started while a test helper and crash-reporting processes were busy (its medians were within 7% of the others', and it is kept).
- **Whether the option warrants more than a note: the figures say it does not.** No time budget, cancellation or change of default is asked for by anything measured; a caller who reads many drawings and does not want dimensions should leave it off (the default), because the cost does not depend on a dimension being found, and one reading a drawing much larger than these should time a read both ways first. The two ways the rebuild grows faster than the entity count (thousands of small shapes close together, thousands of recovered dimensions) are SwiftDXF's, and were reached only by hand-made drawings far larger than any real one timed.

**Not timed or not separated.** Jw_cad's own export of the 2120 does not exist yet ([#72](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/72)), so the one real drawing with loose pieces is SwiftJWW's DXF of it, which has no header and may cost differently from Jw_cad's. No other real DXF, and no real drawing with more than 29 recovered dimensions was timed. What SwiftDXF 0.7.0's piece roles add was not separated from the machine's load and the libraries' versions, which all differ between the two runs. The experiments under "What the cost depends on" that make parts of a drawing inert or moved, and its two profiles, were not repeated; the doc gives the experiments as fractions of their own baseline and says so. The machine was not idle (daemons, other background processes), and a trial pass at a load average of 27 to 34 read `carriage.dwg` in 70 ms and 172 ms, so the figures hold for a machine like this one and not for a loaded one.

**tvOS is no longer supported.** `Package.swift` no longer declares `.tvOS(.v18)`. The iOS, macOS and visionOS declarations are unchanged (visionOS is declared, and `OCCTSwiftIO` still does not build for it). No code changes. Neither product built for tvOS before this, measured with Xcode 27.2 and the dependency versions that resolve today: `OCCTSwiftIO` stops because OCCT's xcframework has no tvOS library, and `MeshIO` stops in its SwiftGLTF dependency (1.0.7), which uses RealityKit API that needs tvOS 26.0 or is not available on tvOS at all. Both were built for tvOS devices and the Simulator before and after the change, and each failed for the same reason every time. SwiftPM has no way to rule a platform out, so this changes what the package declares and not how it is built: with Xcode 27.2 its tvOS deployment target is still 18.0, following the iOS one.

**A drawing's source record says which release of SwiftDWG read a DWG ([#54](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/54)).** `DrawingSource.readerVersion` is SwiftDWG's `DWG.readerVersion` (new in SwiftDWG 0.3.0, [SwiftDWG#8](https://github.com/SecondMouseAU/SwiftDWG/issues/8)) for a DWG, and `DWGLoader.Conversion.readerVersion` says the same of its own read. Two releases can read one file differently, so a changed result can be traced to a changed reader. What a consumer should know:

- **`nil` for a DXF, a JWW and a PDF.** SwiftDXF 0.7.0, SwiftJWW 2.2.0 and OCCTSwiftPDF 0.1.0 have no version constant, and no number is taken from `Package.resolved` or written into this package in their place. Each would need a constant of its own, as SwiftDWG has.
- **One library, not everything that shapes a result.** SwiftDXF parses what SwiftDWG writes, and its release is not recorded for a DWG either, nor is this package's.
- **New public API, additive:** `DrawingSource.readerVersion`, a defaulted last parameter of its `init`, and `DWGLoader.Conversion.readerVersion`. `DrawingSource` is `Equatable` and compares the new field, so the record of a DWG read is no longer equal to one built by hand without it.

Two new tests and two new expectations in a third, which compare with `DWG.readerVersion` and not with a number. Three faults put into the source, each failed a test: the release set for every format, `Conversion` given an empty one, and `DrawingLoader` setting none. Run serially, `OCCTSwiftIOTests` is 255 tests in 27 suites and `MeshIOTests` 20 in 3, all passing apart from the 2 known issues of `DXFLoaderTests`.

**`DrawingLoader` reads a page of a vector PDF, through [OCCTSwiftPDF](https://github.com/SecondMouseAU/OCCTSwiftPDF) 0.1.0 ([#83](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/83)).** A PDF comes back as the same `DrawingResult` as a DXF, a DWG or a JWW: SwiftDXF's `DXF.Drawing`, a `DrawingSource` (now with `page` and `pageCount`; `version` is the header's, such as `1.7`) and `DrawingWarning`s. `docs/reference/DrawingLoader.md` has the rules; what a consumer should know:

- **One page.** `Options.pdfPage` (from 1), else the first page that is not empty, else the first with an image, else page 1. Other pages are a `pagesNotRead` warning.
- **At the size of the sheet, not at full size.** Lengths are millimetres on the paper. No scale is read or inferred, `recoversDimensions` does nothing to a PDF, and every PDF read has a `scaleNotStated` warning.
- **A PDF has no circle**, so one arrives as `.spline`s, usually four. OCCTSwiftPDF's circle recovery (`fittedDrawing()`) is not used.
- **A scanned page is refused** with `LoadError.scannedPDF`, whose message says it is a scanned (bitmap) image: a page that is `.raster` to OCCTSwiftPDF (images over at least half of it and fewer than 200 painted segments), a `.mixed` one that gives no entities but invisible text (an OCR layer) or none, or an `.empty` one holding an image. Any other `.mixed` page is read with a `mixedPage` warning. The classification is a heuristic on coverage and segment count, so a drawing of fewer than 200 segments over a bitmap of half the page is refused, and there is no option to override it.
- **What is not drawn** (filled-only paths, images, shadings, text with no characters, a frame on the page edge) is `skippedEntities`. Annotations are not read and not counted. A layer the PDF turns off is `isOff`.
- **`ShapeLoader` does not read PDF.**

**A PDF given to `DrawingLoader` before threw `unrecognizedFormat`**, or was handed to another reader because of its extension or because its first bytes passed the DXF test. It is now read, or refused as scanned. A file starting `%PDF-` and a version digit is a PDF whatever its extension; one with that header further into its first 1024 bytes is too, unless it passes for a DXF and is not named `.pdf`.

**New public API surface, so the next release is a minor.** `DrawingFormat.pdf`, `DrawingSource.page` and `.pageCount` (the last two, defaulted, parameters of its `init`), `DrawingLoader.Options.pdfPage` (likewise), `DrawingLoader.LoadError.scannedPDF` and `.pageNotFound`, `DrawingWarning.Kind.mixedPage` and `.pagesNotRead`. `import OCCTSwiftIO` now also brings OCCTSwiftPDF's `PDF` namespace into scope, so `PDF.Error` can be caught by name, as `DWG.Error` is.

**A source break for one kind of caller.** A `switch` with no `default` over `DrawingFormat`, `DrawingLoader.LoadError` or `DrawingWarning.Kind` stops compiling, because cases were added to public enums, the same shape as the `Piece.Kind` case of v2.4.0. `DrawingFormat.allCases` has a fourth member. `DrawingWarning.Kind` already said to switch with a `default`; `DrawingFormat` and `LoadError` say so from now. Whether any consumer switches over these without one was not checked.

**The dependency.** `Package.swift` asks OCCTSwiftPDF `from: "0.1.0"`, not the `exact:` pin #83 asked for: 0.1.0 is not a pre-release tag, and requirements here are `from:` on the latest tags with no minor cap (v2.5.0). It is a dependency of the `OCCTSwiftIO` target only; `MeshIO` does not gain it. As with SwiftDXF and SwiftDWG, a later 0.y that adds a `PDF.Kind` case stops this package compiling on a fresh resolve until the case is placed.

**What was checked.** 24 new tests in `DrawingLoaderPDFTests`, none of which needs a file outside the repository: `Fixtures/Drawing/bracket.pdf` and `bracket.dxf` are one made-up part written for the test, and the other PDFs are written by the tests (`Support/PDFFixture.swift`, and one by CoreGraphics). The paired test compares entity counts by type: 6 `LINE`, 2 `POLYLINE` and 1 `TEXT` in both, and the DXF's 1 `CIRCLE` is the PDF's 4 `SPLINE`s. Run serially, `OCCTSwiftIOTests` is 253 tests in 27 suites and `MeshIOTests` 20 in 3, all passing apart from the 2 known issues of `DXFLoaderTests`. Nine faults put into the source one at a time each failed a test: sniffing PDF after DXF, taking a header only at the first byte, taking any header over the DXF test, running dimension recovery on a PDF, not marking a layer that is off, marking layer `0` off over content in no group, never calling a `.mixed` or `.empty` page a scan, calling a `.mixed` one a scan only when it has no entity, and stopping the search for a first page short.

**Real PDFs.** 590 PDFs of the corpus OCCTSwiftPDF is measured on, kept outside the repository, were read in place by a temporary test that is not committed: 452 were read, 137 refused as scanned, 1 does not open, and none was returned as a drawing with no entities. 121 of the 137 are `.mixed` to OCCTSwiftPDF and not `.raster` (bitmap sheets of 71 image strips with 284 painted segments and no entity), so refusing `.raster` pages alone would have returned them as empty drawings. Of its 461 TECS sheets, 130 were refused and 1 does not open, the totals [OCCTSwiftPDF's survey](https://github.com/SecondMouseAU/OCCTSwiftPDF/blob/main/okf/experiments/option-1-spike.md) gives for scanned and unopenable sheets. The refusals also take in whole documents whose first page is a picture: a catalogue and a book whose second page is a vector one that `Options.pdfPage` can ask for, and two lecture documents whose first four pages are all `.raster`. 12 pages were read with `mixedPage`, CAD drawings over a full-page image among them. In a debug build, over two runs on a machine doing other work, the median read took 0.07 to 0.16 s and the slowest 1.3 to 2.7 s.

**Platforms.** The package builds for macOS, iOS and the iOS Simulator. For tvOS and visionOS, device and Simulator, it does not build, with this change or without it (v2.5.1 gives the same error): OCCT's xcframework has no library for them. The `Drawing` sources and OCCTSwiftPDF, compiled in a scratch package without the OCCT parts and with a stand-in for `DWGLoader`, build for iOS, tvOS and visionOS, device and Simulator, so the new dependency adds no break of its own.

**Not verified.** Nothing was run on iOS, tvOS or visionOS; the tests run on macOS. The geometry read from real PDFs was not compared with their DXFs here, so the evidence for that is OCCTSwiftPDF's own comparison. The survey checked whether each file was read or refused, not whether each refusal or reading was right by eye.

**The two `DXFLoaderTests` that read a real drawing can now fail ([#116](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/116)).** `realDrawingExtent` and `entityLevelReadKeepsTextAndLayers` wrapped their whole body in `withKnownIssue(isIntermittent: true)`. That stood in for a skip where `dd12.dxf` is absent, as in CI, and also recorded any failed expectation as a known issue, so neither test could fail on a drawing that was read wrongly. They are now gated by `.enabled(if: RealDrawing.isReadable(...))`, as the JWW real-drawing tests are: skipped, with the reason, where the file is absent or unreadable, and failing where it is read and an expectation does not hold. The two known issues the entry above counts are no longer reported. Tests only: no library source and no public API.

**The expectations held, and were then made stricter.** Run on the real drawing as plain tests, all of the old expectations hold. Two of them could pass on a wrong read. The extent was bounded only in X, widely enough to pass with every `ARC` drawn as its whole circle; it is now all four sides, to 0.01 of the extent of the file's own coordinates, worked out outside the package. The strings were said to be CP932-decoded and only checked to be non-empty; the file is SwiftJWW's DXF, pure ASCII with its Japanese written as `\U+XXXX`, so the test now checks that no escape or replacement character is left and that a CJK ideograph comes back.

**What was checked.** On a machine that can read the drawings, before this change (`aa7819a`), `JWWFullSizeTests`, `JWWLoaderTests`, `JWWRebuiltPiecesTests` and `DXFLoaderTests` ran 31 tests, all passing, none skipped and no known issue, which is also the run [#113](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/113) was left open for; they do the same with this change. Faults put into `DXFLoader` for one run each: with every `LINE` drawn twice as wide and every `TEXT` dropped from the entity read, the old tests passed with 3 known issues and the new ones fail; every `ARC` drawn as its whole circle, every `LINE` moved up one unit, and each `TEXT` returned as the file writes it also fail the new tests. With the home folder pointed at a stand-in, the two tests are skipped for an absent file and for one with permissions `000`, and fail on a readable file that is not the drawing. The whole suite, run serially, passes: 253 tests in 27 suites in `OCCTSwiftIOTests` and 20 in 3 in `MeshIOTests`, with no known issue and 4 tests skipped for want of an environment variable.

**Not verified.** The skip under a macOS access refusal (the case of #113) was not reproduced for these two tests; they ask the same `RealDrawing.isReadable` that was checked under it. The decoded strings are not compared with what the drawing says.

## v2.5.1 (2026-12-08)

**With `recoversDimensions`, a DXF's or a DWG's unexplained dimension values are one warning for each layer and reason, not one for each value ([#110](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/110)).** A title block full of numbers was a warning for each number. What a consumer sees differently:

- **Fewer `unexplainedDimensionValue` warnings, and `count` can be above 1.** A caller that counted these warnings to count values should add up `count`, or count `unexplainedDimensionValues`.
- **A warning of several values names none of them.** It says how many, on which layer and why. Read the values and their places from `unexplainedDimensionValues`, which is unchanged and still has every one. A warning of one value still names it and its place.
- **A layer whose values have different reasons has a warning for each reason**, so none claims one reason for all. `unexplainedDimensionValues` does not give a value's reason, so on such a layer the result no longer says which value has which.
- **One reason is worded differently, also in a warning of one value:** "on a layer group with too few values to infer a scale from" is now "on a layer group for which no scale was inferred". SwiftDXF gives that reason whenever it accepts no scale for the group, also when the values are many and do not agree, some of them on other layers of a Jw_cad group. The other five reasons read as before in a warning of one value.

On the three real DWGs the issue names, the 12 warnings of `carriage.dwg` become 2 (3 values on one layer, 9 on another), the 8 of `Arbor.dwg` become 1, and the 30 of `gh44-error.dwg` become 2 (29 values with no scale, and 1 in a unit other than millimetres). Which texts are values, and why each is unexplained, are still SwiftDXF's decisions: only how the warnings are said has changed. A JWW's warnings are not changed: one for each value.

OCCTSwift moves from `4.0.0` to `4.0.1` ([OCCTSwift#3577](https://github.com/SecondMouseAU/OCCTSwift/issues/3577)). The kernel downloads of earlier OCCTSwift releases carried the build machine's path and were deleted, so a lockfile on one of them no longer resolves. No source change here: 4.0.1 has the same sources as 4.0.0 and a rebuilt kernel.

## v2.5.0 (2026-12-07)

**SwiftDWG 0.3 is adopted, and the caps on SwiftDXF and SwiftDWG are off ([#118](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/118)).** `Package.swift` asks SwiftDWG `from: "0.3.0"` (it was `.upToNextMinor(from: "0.2.0")`) and SwiftDXF `from: "0.7.0"` (it was `.upToNextMinor(from: "0.7.0")`). Both are on their latest tags (SwiftDWG 0.3.0 at b44e1d8, SwiftDXF 0.7.0 at a70e8f9), and SwiftJWW `from: "2.2.0"` and OCCTSwift `from: "4.0.0"`, which were not capped, are on theirs too. The SwiftDWG floor is 0.3.0 because the code now uses `DWG.SkippedKind`, which 0.2.x does not have (nor `DWG.unreadablePrefix`, `DWG.notDecodedPrefix` and `DWG.unreadableTableTypes`, which it is made of). The SwiftDXF floor does not move: 0.7.0 is what `DrawingLoader` already needed (`Rebuilt.roles`, v2.4.0).

**The caps were taken off on purpose, and what that means for a fresh resolve.** `from:` on a 0.x package takes every later 0.y: a fresh resolve of this package, or of a consumer of it that has not locked them, takes the newest SwiftDXF and SwiftDWG minor with no review. The switches over `DXF.Entity` (`DXFLoader`, `NoEdgeTally`), `DXF.Dimension.Rebuilt.Role`, `DXF.DimensionRebuild.Reason` and its `Warning` cases, and `DWG.SkippedKind` still have no default, also on purpose, so a SwiftDXF or SwiftDWG minor that adds a case stops this package compiling on a fresh resolve until the case is placed. That is a consequence of the decision and not a defect: a case is placed by a decision, never dropped by a default. A release that changes what a file reads as and adds no case is not caught by the compiler; the suite is the check. A package that depends on this one and on SwiftDWG with an `exact:` or `upToNextMinor` requirement below 0.3.0 can no longer resolve both; one that asks `from: "0.2.0"` or later takes 0.3.0 or newer.

The DWG part is the list "To adopt a 0.3" under v2.0.1 below, each item decided on what was measured; what was measured then (SwiftDWG `main` at a23bfc0, SwiftDXF 0.6, v2.0.1) was measured again, because SwiftDXF is 0.7.0 here and the package was at v2.4.0.

**What a consumer sees, for a DWG.**

- **`DrawingWarning.layer` is the entity's layer for a DWG's `.skippedEntities`, where it was `nil`.** So a DWG gives one warning for each type and layer, as a DXF does, where it gave one for each type with the whole count. On the R2000 sample drawing, `MESH` was one warning of 2 and is two warnings of 1 (layers `0` and `Layer_color_80`); `VIEWPORT` in `AecObjects.dwg` was 3 with no layer and is 1 on `0` and 2 on `Defpoints`. A caller that told a DWG's skipped entities by `layer == nil` should not.
- **A DWG's viewport is a `VIEWPORT` warning, in `.skippedEntities` and in `.paperSpaceEntities`.** The type is the DXF's name; SwiftDWG 0.3 keys it `NOT_DECODED_VIEWPORT`, and a package that only added the layer would have given a warning of type `NOT_DECODED_VIEWPORT` in both kinds. The `.paperSpaceEntities` one is a leak the v2.0.1 entry did not list: a viewport is in paper space, so it is there as well as in `.skippedEntities`.
- **A DWG's attributes are read.** `drawing.references[i].attributes` has the values (4 on the R2000 sample) where 0.2 had none, a `ShapeLoader` read has them as `TEXT` (6 more `TEXT` on the same drawing, 34 to 40), and the `.noEdges` warning for `TEXT` counts them. `DrawingLoader` does not read them as `TEXT` (the item below), so `drawing.entities` is as before.
- **A DWG's tolerances and wipeout have their content.** On SwiftDWG 0.2.x a DWG's `TOLERANCE` and `WIPEOUT` were written as bare records, and SwiftDXF 0.6 and later read a bare record of a type it models as an entity with nothing in it: each of the 3 tolerances in the AutoCAD sample drawings had no text and sat at the origin, and the wipeout was a unit square. This is not what the v2.0.1 entry said ("recognised but not decoded", not measured); it was wrong on 0.2.x with SwiftDXF 0.7.0 and is right on 0.3. The counts did not change (3 and 1), so a `.noEdges` warning is the same either way.
- **`drawing.headerVariables` has 158 (R14) to 248 entries where it had 7 or 8,** because SwiftDWG 0.3 writes every header variable it decodes into its DXF text. `drawing.version` and `insUnits` are the same on all 27 drawings of the comparison below.
- **A DWG's `drawing.skipped`, `skippedByLayer` and `paperSpace` are keyed `NOT_DECODED_<type>`** for what SwiftDWG does not decode, where they were keyed `<type>`. A caller that reads those dictionaries and not the warnings has to take the prefix off, which `DWG.SkippedKind(typeName:)` does; `DrawingWarning`s never carry it.
- **`anonymous-names.dwg` no longer reads as empty on the shapes path:** `ShapeLoader` gives a `.noEdges` warning for 5 `TEXT` where it gave `.emptyDrawing`. `DrawingLoader` still says `.emptyDrawing` for it (see the corner below).

Nothing in the package's public API changes. `DrawingLoader.warnings(for:expandedBlocks:layersKnown:leftOutPaperSpace:)`, `DrawingLoader.skippedWarnings(for:layersKnown:)` and `DXFLoader.shapes(of:layersKnown:)` are internal and lose their `layersKnown` parameter, which only said that a DWG had no layers.

**The SwiftDWG 0.3 comparison, measured.** The same 27 drawings were read through `DWGLoader`, `DrawingLoader` and `ShapeLoader` on SwiftDWG 0.2.0 (this package at v2.4.0) and on SwiftDWG `main` at a255da9 (the six commits since a23bfc0 are CI and docs only; this package as changed here), with SwiftDXF 0.7.0: this package's five DWGs (`plate.dwg`, `loose-chain.dwg` and the three in `Fixtures/DWG/autocad`), `BLOCKPOINTPARAMETER.dwg` and `empty.dwg` from SwiftDWG's tests, and, for what those do not hold, ACadSharp's `samples/` at `0ff133f` (22 DWGs, the same two among them byte for byte; the seven `sample_AC10xx.dwg` from R14 to R2018 have AutoCAD's DXF of each beside them). Entity counts by type, `skipped`, `references`, block attribute definitions and each loader's warnings:

| Drawings | What differs |
| --- | --- |
| `plate.dwg`, `loose-chain.dwg`, `dimassoc-perpendicular.dwg`, `point_object_id.dwg`, `empty.dwg`, `geoloc.dwg` (6) | Nothing, but the header variables and, in `drawing.skipped`, the prefix. |
| `BLOCKPOINTPARAMETER.dwg`, the 9 other dynamic-block drawings, `export_sample.dwg` (11) | Only the layer: each `.skippedEntities` warning (`INSERT` with `expandBlocks: false`, `VIEWPORT`) says `layer 0` where it had no layer. |
| `anonymous-names.dwg` | Its 5 attributes: `references` hold 5 attribute values (0 before); the shapes path has 5 `TEXT` (a `.noEdges` warning, layer `0`) where it said `.emptyDrawing`. `DrawingLoader` says `.emptyDrawing` on both. This is the one test that failed on the pinned revision (below). |
| The 7 `sample_AC10xx.dwg` (R14 to R2018) and `sample_base.dwg` (8) | 4 attribute values (0 before); 6 more `TEXT` on the shapes path; 3 tolerances and 1 wipeout with content where they were empty; skipped types on their layers (`ACAD_TABLE` on `0` and `Layer1`, `MESH` on `0` and `Layer_color_80`, `MLINE` on `0` and `Layer_true_color`). |
| `AecObjects.dwg` | `AEC_DOOR`, `AEC_WALL`, `AEC_WINDOW` and `VIEWPORT` on their layers (`A-Door`, `A-Wall`, `A-Glaz`, `0` and `Defpoints`) where all were counted without one; the 87 `LTYPE`, 2 `BLOCK_RECORD` and 1 `STYLE` that could not be read are the same `.unreadable` warnings. |

On the R2000 and R2018 samples the skipped types, layers and counts equal those `DrawingLoader` gives for AutoCAD's DXF of the same drawing, but for `POLYFACE_MESH`, which a DXF holds as a `POLYLINE` (`DWGCorpusTests`).

**Item by item.**

- **Classify skipped records with `DWG.SkippedKind`: done.** `DrawingLoader+Skipped.swift` has no prefix and no table name any more; its `switch` over `DWG.SkippedKind` has no default, so a case SwiftDWG adds stops this package compiling. It classifies `skippedByLayer` (the warnings are made from it, as before), `paperSpace` and each block's `skippedByLayer` (for damage only, as before), which is where the v2.0.1 entry missed the `.paperSpaceEntities` leak above. An entity SwiftDWG does not decode inside a block definition read with `expandBlocks: false` is in no warning, as for a DXF. Checked on DXF text written the way SwiftDWG writes it (`DrawingUnreadableTests`: a type, layer, paper space, no layer, a block that is expanded, and `UNREADABLE_` beside `NOT_DECODED_` of the same type) and on the sample drawings (`DWGCorpusTests`). Both fail when the prefix is let through (checked by doing it).
- **Read the layer SwiftDWG writes: done, and `layersKnown` is gone.** Evidence: the layers equal AutoCAD's DXF of the same drawing (above), where 0.2 put every skipped entity on `0`. Not read would have been `nil` where the DXF says `Layer1`. The cost is that `0` can also mean unknown: SwiftDWG writes no layer where it could not read one, and SwiftDXF counts a record with no layer on `0`, so a skipped entity of a DWG that says `0` may be on another layer. That is rare (SwiftDWG's tests make one by cutting the entity's bytes) and a DXF read has the same ambiguity inside a block, where `0` floats to the layer of the `INSERT`. It is in `docs/reference/DWGLoader.md`.
- **The attribute-only corner: the test's expectation changed, and `DrawingLoader` does not read attributes.** `ShapeBlockTests` "the shapes path says what DrawingLoader says, and more" now expects the one difference there is, and fails if there is any other: a drawing whose only content is the attribute values of its references is `.emptyDrawing` to `DrawingLoader` and `.noEdges` for `TEXT` to the shapes path, and the test pins `anonymous-names.dwg` as the only file of its eight that is that. Rejected: `DrawingLoader` reading with `expandAttributes`, as the shapes path does. It changes what `drawing.entities` holds for every DXF and every DWG with attributes (on the R2000 sample 6 more `TEXT`, from the title-block kind of data), with `expandBlocks: false` as a special case because `expandAttributes` expands blocks too, to settle a warning about a drawing that has nothing else in it. The values are on `references[i].attributes` either way. If `DrawingLoader` should return attribute text as entities, that is a change to ask for on its own, with an option.
- **`TOLERANCE` and `WIPEOUT`: exercised, nothing to change.** The two `DXF.Entity` switches (`DXFLoader.shapes(of:)` and `NoEdgeTally.add`) already place both and have no default, and the package compiled on SwiftDWG 0.3 with no change to them. No fixture in this package or in SwiftDWG's `Tests/.../Fixtures` holds one; SwiftDWG's tests read them from ACadSharp's samples through `DWG_CORPUS`, and so does `DWGCorpusTests` here (skipped when it is unset). On the 8 sample drawings with 3 tolerances and 1 wipeout each, through the three loaders: `DWGLoader` and `DrawingLoader` return 3 `.tolerance` and 1 `.wipeout` entities, whose text equals AutoCAD's DXF's on the R2000 and R2018 samples (`DWGCorpusTests`) and whose insertions and boundary equal it to about 1e-15 on the R2000 sample, and `ShapeLoader` has a `.noEdges` warning for 3 `TOLERANCE` and 1 `WIPEOUT` on layer `0` and no edge from either.
- **Docs:** `CLAUDE.md`, `docs/reference/DWGLoader.md`, `docs/reference/DrawingLoader.md`, `okf/components/index.md` and the doc comment of `DrawingWarning.layer` say the above, and the "SwiftDWG is capped / `ATTRIB` is not decoded" statements, and the statements that SwiftDXF and SwiftDWG are capped (`Package.swift`, `CLAUDE.md`, `docs/reference/DWGLoader.md`, `okf/components/index.md`), are gone or say what is true now. The v2.0.1 entry is left as it was written.

**What was checked.** With `Package.swift` unchanged, the suite was 215 tests in 24 suites (and 20 in 3), run serially, all passing but the 2 known issues that a process that cannot read `~/Documents` has. With SwiftDWG pinned at a255da9 and no other change, exactly one test failed (the pinned run also carried a temporary comparison test, not committed, so it counts 216 in 25): `ShapeBlockTests` "the shapes path says what DrawingLoader says, and more", on `anonymous-names.dwg`, where `shapes.warnings` was `[the file declares no length unit]` and `drawing.warnings` was `[the file declares no length unit, the drawing has no entities]`. After the change: 222 tests in 25 suites (and 20 in 3), run serially with and without `DWG_CORPUS` set, passing but for the same 2 known issues. The 7 more tests are 4 in `DrawingUnreadableTests` and the 3 of `DWGCorpusTests`, which run for R2000 and R2018 each and are skipped when `DWG_CORPUS` is not set; `ShapeBlockTests` was changed, and the call sites that passed `layersKnown`. A mutation that let `NOT_DECODED_` through in both `skippedWarnings` and `paperSpaceWarnings` failed the 3 new tests in `DrawingUnreadableTests` and the corpus test; one that let it through in `paperSpaceWarnings` alone failed 2 of those 3 and the corpus test; one that counted a `NOT_DECODED_` name as damage in `unreadableWarnings` failed the 4th (`notDecodedIsNotDamageWhateverTheOptions`) and 2 of the others. On the tags, with the revision pin gone and the caps off: `swift package resolve` gives SwiftDWG 0.3.0 at b44e1d8fbe7395187bdd2ad65edaa88f4bcd0f75, SwiftDXF 0.7.0 at a70e8f9ec9fd93ba5de6895a8718eac7ff0c7f7d, SwiftJWW 2.2.0 and OCCTSwift 4.0.0 (nothing newer is tagged), and the suite is 222 tests in 25 suites (and 20 in 3), run serially with and without `DWG_CORPUS`, with the same 2 known issues. SwiftDWG's diff from a255da9 to the tag is its README, its `okf/` page and the value of `DWG.readerVersion`, which nothing here reads.

**Not verified.** The comparison table and the mutation checks were measured on SwiftDWG a255da9 and not repeated on the tag (the suite was, above). A consumer resolving this package alongside a SwiftDXF or SwiftDWG minor newer than 0.7.0 or 0.3.0 was not tried, because none is tagged. The ACadSharp samples were cloned at `0ff133f`, not the `5b01af2` SwiftDWG's README names, so only the two files that are the same bytes as SwiftDWG's (`BLOCKPOINTPARAMETER.dwg` and `empty.dwg`, checked by SHA-1) are known to be the files its tests read. The real drawings under `~/Documents/Modelling/2DFiles` could not be read in this session (the 5 real-drawing tests were skipped, and the 2 intermittent known issues recorded), so nothing was read on a drawing from the maintainer's own collection, and no R12 or earlier DWG, or a corrupt one beyond `DWGDamagedFileTests`, was tried on 0.3. A DWG with a `NOT_DECODED_` entity whose layer SwiftDWG could not read was not found in any real file; the `0` for it is SwiftDWG's and SwiftDXF's documented rule, shown on DXF text and not on a DWG. No fixture committed here holds an entity SwiftDWG does not decode, a tolerance or a wipeout, so CI runs the `NOT_DECODED_` tests on DXF text written the way SwiftDWG writes it, and the real DWGs that have them are read only under `DWG_CORPUS`, which CI does not set (the licence of those samples was not checked for committing them, so none was). Nothing ran on iOS, tvOS or visionOS.

## v2.4.0 (2026-12-06)

**Each piece of a DXF's or a DWG's recovered dimension has a kind, and it is SwiftDXF's role ([#111](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/111)).** v2.3.0 named a recovered dimension's pieces by entity identity and said nothing of what each was, because SwiftDXF's `Dimension.Rebuilt.pieces` gave no role and this package does not decide dimension line against extension line. SwiftDXF 0.7.0 gives one: `Dimension.Rebuilt.roles`, index aligned with `pieces` ([SwiftDXF#55](https://github.com/SecondMouseAU/SwiftDXF/issues/55), [#56](https://github.com/SecondMouseAU/SwiftDXF/pull/56)), the rebuilder's own choice at the point where it picks the piece. `RebuiltDimension.pieceKinds[i]` is now the kind of `pieceIdentities[i]`, mapped one to one by a `switch` over `Rebuilt.Role` with no default (`DrawingLoader+RecoveredDimensions.swift`), as the JWW route maps SwiftJWW's `Role`: `valueText`, `valueTextCopy`, `dimensionLine` and `extensionLine` to the same names, `endMark` to `.arrowPoint`, and `circle` (the `CIRCLE` or `ARC` a diameter or radius measures) to a new `Piece.Kind.circle`. A role SwiftDXF adds stops this package compiling until it is placed. Nothing here works out a role, a point, a layer or an element index: `pieceKinds` is empty when SwiftDXF gives no roles or not as many as pieces (a `Rebuilt` made by hand has none; its own rebuild always has one for each), and it is never guessed. `pieces` stays empty for a DXF or a DWG, and `pieceKinds` is empty for a JWW.

**New public API surface, so a minor release under this repo's rule; additive, with a defaulted parameter, and the SwiftDXF floor and cap move.** `DrawingResult.RebuiltDimension.pieceKinds` (and the last, defaulted parameter of its `init`) and `DrawingResult.RebuiltDimension.Piece.Kind.circle`. `Package.swift` asks SwiftDXF `.upToNextMinor(from: "0.7.0")`: **0.7.0 is the floor**, since `Rebuilt.roles` does not exist in 0.6.1, and **the cap is 0.7.x**, as the cap was 0.6.x, because `DXFLoader` and the three switches over SwiftDXF's rebuild (`Rebuilt.Role`, `DimensionRebuild.Reason` and `DimensionRebuild.Warning`) have no `default` on purpose, so a minor that adds a case does not compile on a fresh resolve until it is placed. A package that depends on this one and on SwiftDXF with an `exact:` or `upToNextMinor` requirement below 0.7.0 can no longer resolve both.

**A source break for one kind of caller.** A `switch` over `DrawingResult.RebuiltDimension.Piece.Kind` with no `default` stops compiling on this release, because a case was added to a public enum, the same shape as the `DrawingWarning.Kind` case of v2.3.0. At run time nothing changes for a caller that reads only `pieces`: `.circle` is given only to a DXF or a DWG read with `recoversDimensions` on, in `pieceKinds`, and never in a JWW's `pieces`. It is released as a minor and not a major for the reason v2.3.0 gave: a minor for new public API surface, and the enum is a list of what a read finds, which grows. `Kind`'s doc comment now says, as `DrawingWarning.Kind`'s does, that a case is added in a minor release and a `switch` over it takes a `default`, and that `circle` is the first case added since the type came with v2.0.0. Nothing in this package's `Sources` or `Tests` switches over `Piece.Kind` (the only `switch`es near it are over SwiftJWW's and SwiftDXF's `Role`, and they produce a `Kind`); whether any consumer does was not checked.

**The names are SwiftJWW's and the rules are not, so the two routes need not agree.** SwiftDXF calls a line an extension line when it touches or crosses the dimension line at an end at about 17 degrees or more to it and is not part of an end mark; SwiftJWW's ends on an arrow point at any angle but parallel. A short line across the dimension line is an end mark in SwiftDXF (a tick), so an `.arrowPoint`; the strokes of an open arrowhead are end marks only when the mark they make is the one taken for their end; a polyline drawn as the dimension line and both extension lines is one entity with one kind (the first of dimension line, end mark, extension line); and a neighbouring dimension's dimension line piece that starts where the span ends is among the pieces. A caller must not expect the same kind per piece of the same dimension from the two routes. The order differs too: a JWW's `pieces` are in file order, a DXF's are the value text, its copies, then the drawing's order, so compare the routes by kind and identity and not by position. The doc comments on `pieceKinds` and `Piece.Kind`, `docs/reference/DrawingLoader.md`, `CLAUDE.md` and the README say so. This supersedes v2.3.0's difference (2), "a recovered dimension names its pieces with no roles".

**Why `pieceKinds` and not `pieces`, and whether #111's acceptance is met as worded.** The issue asked for `pieces` filled for both routes. A `Piece` is a JWW element: `points` at full size, a `layer` the writer names and an `elementIndex` into the JWW file's elements. A DXF's piece is an entity of the drawing that is already there, named by its identity, and nothing in this package should invent those three for it (nor read them back out of the entity: that would be a second answer for what the identity already gives). So the roles are a parallel array to `pieceIdentities`, the shape SwiftDXF chose for `pieces` and `roles`, which cannot be paired wrongly when the counts agree and costs the caller a `zip` and a count check. The acceptance read "has `pieces` with a role for each": **`pieces` is not the field that carries them, so as worded it is not met**, and the PR says `Refs #111`. What it asked for in substance is: a role for each piece of a recovered dimension (`pieceKinds`), and a test that compares them with the roles of the same dimension through the JWW route (below).

**What changed when SwiftDXF moved from 0.6.1 to 0.7.0.** Nothing that a test caught: with only `Package.swift` changed, the package and its tests compiled with no source change (no switch over a SwiftDXF enum had to place a case: 0.7.0 adds no case to an enum that already existed, and the switch over its new `Rebuilt.Role` is this change's own) and the 208 tests that were there passed (208 in 24 suites in `OCCTSwiftIOTests`, with the same 2 known issues, and 20 in 3 in `MeshIOTests`; run serially, before the rest of this change was applied). One change to what a file reads as reaches this package's results, and a new test pins it (`DrawingLoaderTests.solidElevationOfAnOldFile`): **a `SOLID` of a file of R12 or earlier, or of a file with no `$ACADVER`, takes its elevation (group 38) as the z of a corner that has none**, and `DrawingResult.drawing` shows it (z 2.5 where 0.6.1 gave 0, by SwiftDXF's release notes; 0.6.1 was not run for this). A file of R2000 or later is read as before. `ShapeLoader` and `DXFLoader` do not read a `SOLID`'s z (they count it in a `.noEdges` warning), so the shapes path is unchanged. The other changes in 0.7.0 reach nothing here: `Wipeout.clipType`, `isClipping` and `isInverted` (a `WIPEOUT` is counted, not read, on the shapes path), `Dimension.blockName`, the unit of an angle (`DIMAUNIT`, `DIMADEC`), `Entity.typeName` and `Drawing.expandingBlockReferences`, which this package does not use (`DXF.read` with `expandBlocks` now calls it, with the same output, and the block tests pass).

**What was checked.** 7 new tests, none of which needs a file outside the repository, and 215 tests in 24 suites in `OCCTSwiftIOTests` (the 208 before and these 7) and 20 in 3 in `MeshIOTests`, run serially (`OCCT_SERIAL=1 swift test --parallel --num-workers 1`), all passing apart from the 2 known issues of `DXFLoaderTests` (as before) and the gated real-drawing tests, which are skipped. In `DrawingRecoveredDimensionsTests`: every piece of a linear chain has a kind, with the exact kinds by entity for each of three chained dimensions; the same for two diameters and for two radii (one from a `CIRCLE`, one from an `ARC`), with the circle or arc the piece of kind `circle`; the `loose-chain.dwg` fixture giving the same kinds as its DXF; every kind equal to the mapping of the role SwiftDXF gave the `.dimension` itself, with the value text first and alone; the mapping written out in the test and checked against every `Role` case; `pieceKinds(of:)` giving none for a `Rebuilt` with no roles and for one with fewer or more roles than pieces; a JWW ignoring the option and having no kinds; and the **comparison with the JWW route**: a JWW with Jw_cad's flags (`JWWFixture.chainedDimensions` and `turnedDimensions`, built as bytes) read as itself, and the same JWW written by SwiftJWW as loose pieces at drawn size with none of the flags and read with `recoversDimensions`, compared dimension by dimension on the element each piece is (the writer's entity `i` is the JWW's element `i`, which the test checks against the geometry) and not on position: the kinds are equal for all four dimensions, including the second copy of a value, the arrow points and the extension lines of a vertical and a slanted dimension. Changing the `endMark` mapping to `extensionLine` fails three tests (the mapping, the missing-roles check and the comparison with the JWW route), and removing the count check fails the test of it. `swift-format lint --strict` and `swiftlint lint --strict` are clean on the whole of `Sources` and `Tests`.

**Not verified.** **The roles on a real drawing, and so the comparison with the JWW route on the real 2120.** The comparison above is on two hand-built JWWs whose lines are square to the dimension line and whose ends are marked by points, where the two sets of rules agree; it is not Jw_cad's own export of the 2120, which this repository does not hold and which the session that made this could not read, and a drawing with ticks, open arrowheads or lines at a shallow angle is where SwiftDXF and SwiftJWW would differ and where it was not looked at. `DrawingRecoveredDimensionsTests.realExport` (gated on `OCCTSWIFTIO_RECOVERY_DRAWING` and `OCCTSWIFTIO_RECOVERY_JWW`) now also checks that every recovered dimension has a kind for each piece with the value text first and alone; that was added without being run, and what the two routes give on the 2120 is not asserted, because it has not been seen. SwiftDXF's 0.7.0 release notes say its roles were checked on hand-built pieces only, with no real drawing and not against SwiftJWW's roles for the same dimension. `docs/reference/DrawingLoader.md`'s cost figures were timed on SwiftDXF 0.6.1 and **not re-timed on 0.7.0**, whose rebuild also builds the roles. That a `switch` over `Piece.Kind` in a consumer gains a case is as above: not checked.

**What `recoversDimensions` costs, timed in a release build ([#112](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/112)).** v2.3.0 had only debug-build figures (reading took 2.2 to 2.4 times as long with the option, 2.2 s to 5.3 s on `carriage.dwg` and 5.9 s to 12.9 s on `gh44-error.dwg`) and said a release build was not timed. `docs/reference/DrawingLoader.md` now has a section, "What it costs", with the release-build timing of 14 DWGs (from a local folder of AutoCAD DWG samples, in which seven are LibreDWG test files and each stores real `DIMENSION` entities): 11 reads each with the option off and on, alternating, in one process, over 8 passes. The option added 43 ms to `carriage.dwg` (1.9 times the read) and 130 ms to `gh44-error.dwg` (2.0 times), the two where it costs most, and under 4 ms (1.0 to 1.2 times) to each of the other twelve, in which no dimension was recovered. On hand-made DXF text of loose dimension chains, where it did recover, a read took 2.4 to 3.1 times as long up to 1,920 dimensions, 4.8 times at 7,680 and 10.7 times at 30,720. The same two drawings that took 2.2 s and 5.9 s to read in the debug build took 47 ms and 128 ms without the option here. The cost is not the file's size. It is the number of lines and polylines and their vertices, the number of texts that start with a number (about 0.6 ms each beside dense linework in `carriage.dwg`), the grouping of small shapes that sit close together (4,263 of the 5,657 entities of `gh44-error.dwg` are that small, and a profile puts 92% of its rebuild in the grouping) and, above a few thousand, the number of dimensions recovered; the last two grow faster than their number, which the section shows on hand-made drawings (30,720 recovered dimensions add 4.0 s, 64,000 tiny lines packed into one corner add 4.7 s). Docs only: no library source and no public API of its own; it ships with the rest of this release.

**Not verified or not timed.** The machine was busy with unrelated builds throughout (a load average of 275 to 370 on 10 cores), so the milliseconds are probably higher than a quiet machine gives, and no pass of the whole set was made on one: a 5-run pass of the two costly drawings, started at a load average of about 16 (read from `uptime`; the pass did not record it), gave 27.7 ms without and 54.3 ms with on `carriage.dwg` and 71.6 ms without and 143.3 ms with on `gh44-error.dwg`, about 0.6 of the figures in the section, with the same ratio. Jw_cad's own export of the 2120 was not timed (the file was not readable where this was measured, and the DXFs SwiftJWW writes of its pieces need the 2120 JWW, which is not in the repository). `legacy-r11/ACEB10.dwg` was left out: SwiftDWG does not read it with the option off either. The option recovered no dimension in any of the 14 DWGs, so what recovering costs was seen only on hand-made DXF text. The 14 are the files in a local folder of AutoCAD DWG samples that read; #109 did not list its 15, so they are not known to be the same set. The timing harness, an executable in a scratch package that depends on this package by path, is not committed.

**The tests that read a real drawing are skipped where the file is there and the process cannot read it, and no longer fail ([#113](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/113)).** `dd12.dxf`, `dd12.jww` and `2120.jww` are read from `~/Documents/Modelling/2DFiles` on the maintainer's machine, and the tests skip where the file is absent, as in CI. They asked `FileManager.fileExists(atPath:)`, which says `true` for a file a process cannot open where macOS refuses it `~/Documents`, so a sandboxed session saw 5 tests fail with `NSCocoaErrorDomain Code=257`, a cause that says nothing about the code ([#107](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/107), [#109](https://github.com/SecondMouseAU/OCCTSwiftIO/pull/109)). They now ask `RealDrawing.isReadable(_:)` (`Tests/OCCTSwiftIOTests/Support/RealDrawing.swift`), which opens the file and reads one byte, in `JWWFullSizeTests.isLocal` (which `JWWRebuiltPiecesTests` uses too), in `JWWLoaderTests` and in `DXFLoaderTests`. No assertion changed, so a JWW test still fails on a file that can be read and is wrong (the two `DXFLoaderTests` are the exception, below). Tests only: no library source and no public API of its own; it ships with the rest of this release.

**`FileManager.isReadableFile(atPath:)` was tried, and does not do.** In the session where this was made, which cannot read `~/Documents`, `fileExists`, `isReadableFile(atPath:)` and `access(R_OK)` all said the file is there and readable, and `open(2)` and `Data(contentsOf:)` failed with `EPERM` ("Operation not permitted"). The first three ask the file's permission bits, and the refusal is not one of them. Gating on `isReadableFile` left the same 5 tests failing; only an open and a read see the refusal.

**What was checked.** In that session, the four suites that read a real drawing (`JWWFullSizeTests`, `JWWLoaderTests`, `JWWRebuiltPiecesTests`, `DXFLoaderTests`) had 5 of their 31 tests fail on `main` (`JWWFullSizeTests.the2120` and `dd12`, `JWWLoaderTests.realDrawingExtent`, `JWWRebuiltPiecesTests.the2120` and `linesAgreeWithTheRecovery`), and now all 5 are skipped, each with its reason. 6 new tests in `RealDrawingTests` check the gate on files made for the purpose: a readable file, an empty file (readable, so a test that reads it fails on what it finds), an absent file, a directory, a file that is there with permissions `000` (not run as root) and is readable again once they are put back, and the gate agreeing with a plain read of each real drawing on the machine it runs on. The gate is evaluated only for a test the run selects, so it opens a drawing only when a test is about to read it (a print in the gate, since removed: a run filtered to another suite evaluated it 0 times, and one filtered to `JWWLoaderTests` once, for `dd12.jww`). Gating on `fileExists` makes three of them fail, and gating on `isReadableFile` makes two of them fail and brings the 5 failures back. The whole suite, run serially (`OCCT_SERIAL=1 swift test --parallel --num-workers 1`), passes: 208 tests in 24 suites in `OCCTSwiftIOTests` (the 202 in 23 suites there before, and these 6 in one), with the 2 known issues of `DXFLoaderTests`, and 20 in 3 in `MeshIOTests`.

**Not verified.** The run path against the real files: this session could not read them, so the 5 tests above were not run on the drawings, only skipped, and that they run as before where the drawings can be read rests on the gate being `true` for a readable file (tested on files made for it). `DXFLoaderTests`' two real-drawing tests are not skipped, as before: they wrap their body in `withKnownIssue(isIntermittent: true)` and throw `CancellationError` when the gate says no, which reports a known issue and passes. That wrapper also records every issue in its body as known, including a failed expectation, so those two tests cannot fail on a file that is readable and wrong. That is unchanged here. The test of the 2120 export (`DrawingRecoveredDimensionsTests.realExport`) is gated on the `OCCTSWIFTIO_RECOVERY_DRAWING` environment variable, which is a request to run it, and is not changed.

## v2.3.0 (2026-12-05)

**`DrawingLoader` can recover the dimensions of a DXF or a DWG from their loose pieces, and offer the scale they imply ([#72](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/72)).** A Jw_cad export keeps a dimension's pieces (dimension line, extension lines, arrow points, value text) on the layer they were drawn on but loses Jw_cad's flags and the scale, so it reaches a consumer with no dimensions and at the size it was drawn at, with nothing that says so. `DrawingLoader.Options(recoversDimensions: true)`, off by default because it is an inference, runs SwiftDXF's `DXF.Drawing.rebuildingDimensions(_:)` (SwiftDXF 0.6.0, [SwiftDXF#37](https://github.com/SecondMouseAU/SwiftDXF/issues/37)) over the drawing it read and adds what it rebuilds with `DimensionRebuild.applied(to:)`. What is paired, which scale is inferred and what is unexplained are SwiftDXF's decisions: nothing in this package works out a dimension, a role or a scale, and `Package.swift` changes only a comment (0.6.1 is already the minimum). A JWW ignores the option: SwiftJWW rebuilds its dimensions from Jw_cad's own flags.

**New public API surface, so a minor release under this repo's rule; additive, with defaulted parameters.** `DrawingLoader.Options.recoversDimensions` and `.dimensionNumbers` (how the drawing writes a comma, passed to the rebuild; `nil` lets the geometry choose, and a Jw_cad export is `.commaSeparatesThousands`); `DrawingResult.inferredScales` (SwiftDXF's `ScaleEstimate`: layer group, scale, `supporting`, `contradicting`) and `DrawingResult.inferredScale`; `DrawingResult.RebuiltDimension.pieceIdentities`; and the new `DrawingWarning.Kind.dimensionSymbolDisagrees`.

**A source break for one kind of caller.** A `switch` over `DrawingWarning.Kind` with no `default` stops compiling on this release, because a case was added to a public enum. The case is only ever produced with `recoversDimensions` on, so such a caller's behaviour at run time does not change, but it must add a `default` or the case to build. It is released as a minor, not a major, because this repo's rule is a minor for new public API surface and the enum is a list of what a read reports, which grows; `Kind` and `docs/reference/DrawingLoader.md` now say so, and that a `switch` over it takes a `default`. This is the first case added since v2.0.0. Nothing in this package switches over `Kind` without a `default`; whether any consumer does was not checked.

**How the two routes agree, and where they differ on purpose.** A recovered dimension is marked as a JWW's are: its identity (`REBUILT:n`) is in `rebuiltDimensions`, so a `.dimension` not listed there was stored in the file; each value SwiftDXF could not explain is in `unexplainedDimensionValues` with an `unexplainedDimensionValue` warning giving its reason; SwiftDXF's `scalesDisagree` is the `mixedScales` warning (none averaged, `inferredScale` is `nil`) and its `symbolDisagrees` is `dimensionSymbolDisagrees`. The differences: **(1)** the scale is inferred and **not applied**, so the drawing's lengths stay as drawn and a consumer multiplies by `inferredScale` itself (a JWW is multiplied out and states `layerGroupScales`); `inferredScale` is the scale of the best supported group when SwiftDXF finds the groups in agreement (it allows 1%), and `nil` when it does not; **(2)** a recovered dimension names its pieces by entity identity, value text first, **with no roles**: SwiftDXF's `Dimension.Rebuilt.pieces` gives none, and this package does not decide dimension line against extension line, so `RebuiltDimension.pieces` (a JWW's, with `kind`) is empty for a DXF or a DWG and `pieceIdentities` is empty for a JWW. A consumer that needs the roles needs them in SwiftDXF.

**What was checked.** 17 new tests in `DrawingRecoveredDimensionsTests`, 16 of which run without extra files. They use hand-made DXF text (`Support/LooseDimensionDXF.swift`) and a synthetic DWG of the same chain (`Fixtures/DWG/loose-chain.dwg`, written by acadrust 0.6.8 from that DXF text as `plate.dwg` was): the option off by default and with it off nothing changes; a chain of three recovered, each marked and listed with its pieces, the scale 1:50 with 3 supporting and 0 contradicting, and the lengths unchanged; the DWG of that chain giving the same dimensions and scale as its DXF; an unexplained value with its warning, position and layer; two layer groups at 1:50 and 1:100 giving two scales, a `mixedScales` warning and no `inferredScale`, two at the same scale, and two 0.8% apart (no warning, the best supported group's scale); a radius symbol on a straight dimension; the number convention reaching the rebuild (a chain of `1,829` and `1,981` read as 1:1000, as 1:1 and not at all, by convention); a DXF with a real `DIMENSION` and no loose pieces, and the repo's DWG `plate.dwg` (three `DIMENSION`s), gaining nothing and with the warnings they had; a JWW ignoring the option, including a JWW with unflagged pieces whose DXF the rebuild does recover from; and the loose pieces of a JWW, written by SwiftJWW as a DXF at drawn size, giving the dimensions the JWW route gives. Removing the `format != .jww` guard, and dropping the number convention, each fail tests. The whole suite is run serially, `OCCT_SERIAL=1 swift test --parallel --num-workers 1`: 202 tests in 23 suites in `OCCTSwiftIOTests` (the 185 in 22 suites there before, and these 17 in one) and 20 in 3 in `MeshIOTests`; the 20 pass and 197 of the 202 pass. The other 5 are existing tests that read `2120.jww` or `dd12.jww` from `~/Documents/Modelling/2DFiles`, which could not be opened where this was run ("Operation not permitted"); every issue they record is that error, and they were not run against a clean `main`. The 2120 test of this change needs files that are not in the repository and is skipped without them.

**Also run, not committed.** The 2120 test (`OCCTSWIFTIO_RECOVERY_DRAWING`, `OCCTSWIFTIO_RECOVERY_JWW`) was run against two DXFs of the 2120's loose pieces written by SwiftJWW (`2120.swiftjww-2.1.0.dxf` and the older `2120.dxf`, whose layers are named by number alone), compared with the JWW read as itself: 29 dimensions, one scale of 80 with all 29 supporting and none contradicting, no unexplained value, and the same 29 values as the JWW route. These are SwiftJWW's output and not Jw_cad's own export. A one-off run over 15 real AutoCAD DWGs (14 read; `legacy-r11/ACEB10.dwg` does not read even with the option off): no dimension was added to any; 11 gained no warning; 3 gained `unexplainedDimensionValue` warnings (`carriage.dwg` 12, `Arbor.dwg` 8, `gh44-error.dwg` 30) for numbers on title-block layers, each with the reason that the layer group has too few values to infer a scale from. That is SwiftDXF's own behaviour on drawings that have real dimensions and also a number beside a line (its README reports it for 3 of 38 drawings with real dimensions), and the reason acceptance 3 of #72 is stated for drawings with no loose pieces.

**Not verified.** Acceptance 1 of #72, **Jw_cad's own `2120.dwg` giving 29 dimensions at 1:80 supported by all 29**, was NOT run: the file was not readable where the change was made and no copy was found, so what is above is the two SwiftJWW-written DXFs and a synthetic DWG, not that export. Run the 2120 test with `OCCTSWIFTIO_RECOVERY_DRAWING` set to the DWG and `OCCTSWIFTIO_RECOVERY_JWW` to the JWW. The cost of the rebuild was seen only in a debug build, on two DWGs, where reading with it took about 2.2 to 2.4 times as long (2.2 s to 5.3 s on `carriage.dwg`, 5.9 s to 12.9 s on `gh44-error.dwg`); a release build was not timed.

## v2.2.0 (2026-12-04)

**`DirectoryWatcher`'s gate now admits iOS, visionOS and tvOS as well as macOS ([#98](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/98)); only iOS was compiled, and nothing ran there.** The file and its tests were gated `#if os(macOS)` on the reasoning that kqueue is a Darwin primitive and the platform floor spans more than the Mac. iOS, visionOS and tvOS are Darwin too, and `DispatchSource.makeFileSystemObjectSource`, `O_EVTONLY`, `fstat` and `stat` are available on them, so the gate is now `#if canImport(Darwin)`. A consumer built for iOS no longer needs a stand-in for the type (ACADStudio's `UnwatchedDirectory`, which never fires, is the one this was filed for). No source line other than the gate and the comment above it changes, and nothing changes on macOS.

**New public API surface on three platforms, so a minor release under this repo's rule.**

**What was checked.** `xcodebuild -scheme OCCTSwiftIO -destination 'generic/platform=iOS Simulator' build` succeeds and `OCCTSwiftIO.o` holds the type's symbols (155 of them, arm64 and x86_64). `OCCTSwiftIO-Package` `build-for-testing` for the same destination succeeds with `ARCHS=arm64 ONLY_ACTIVE_ARCH=YES`, with `DirectoryWatcherTests` compiled in; without that setting it fails at the link of the x86_64 slice, on OCCT's own symbols (`vtable for ShapeAnalysis_TransferParameters` and others, which no file of this package defines); that was seen with this change applied and not on `main`. The suite on macOS is unchanged (see the pull request for its count).

**Not checked.** Nothing ran on iOS: no simulator runtime was installed, so that a watcher on an app's sandboxed container reports a change there is an expectation from the API's availability and not a result. The descriptor-leak test, which lists `/dev/fd` and resolves each entry with `F_GETPATH`, is gated `#if os(macOS)`: `F_GETPATH` compiles for the iOS Simulator SDK, but whether `/dev/fd` can be listed in an app's sandbox was not checked, and the test would fail on the `-1` its counter returns when it cannot. tvOS and visionOS were not compiled: building for their Simulator SDKs stops at `OCCT.xcframework` ("no library for this platform was found"), so the package as a whole does not build there, with or without this change.

## v2.1.0 (2026-12-04)

**A minor release, not a patch: `Package.swift` now asks SwiftJWW `from: "2.2.0"` where it asked `from: "2.0.0"`, and no Swift source changes.** v2.0.1's SwiftDWG cap was a patch because it excluded only versions that did not exist yet. This excludes SwiftJWW 2.0.0 and 2.1.0, which exist and which a consumer may have pinned.

**SwiftJWW 2.2.0 is the minimum.** The requirement moves from `from: "2.0.0"` to `from: "2.2.0"`, and the whole suite (205 tests, 185 in 22 suites and 20 in 3, run serially) passes on it, resolved at SwiftJWW 2.2.0, with no source change in this package.

**What 2.2.0 changes for this package: nothing it calls.** SwiftJWW 2.2.0 gives `JWW.Point`, `JWW.Drawing.Counts`, `JWW.BlockDef` and `JWW.Drawing` public initializers ([SwiftJWW#53](https://github.com/SecondMouseAU/SwiftJWW/issues/53)), so a package that imports it can build a small drawing in memory. Nothing in this package's `Sources` or tests calls them, and SwiftJWW's changelog says its reader, `DXFWriter` and `jww2dxf` are not edited (it measured the DXF from one real drawing byte for byte the same as in 2.1.0). The minimum is raised so that the combination a consumer resolves is the one the suite ran on, and so a test here can use the initializers.

**What a consumer sees.** A package that depends on this one and on SwiftJWW with an `exact:` or `upToNextMinor` requirement below 2.2.0 can no longer resolve both. A requirement of `from: "2.0.0"` or later takes 2.2.0 with or without this change.

**Not done.** The JWW tests still build their drawings as bytes (`JWWFixture`) and read them through `JWW.read`. With the initializers, the helpers in `DrawingLoader+JWW.swift` that take a `JWW.Drawing` (`scaleWarnings`, `skippedSolidWarning`, `unexplainedValues`, `rebuiltPieces`) could be tested on drawings built by hand; that is a change to the tests, and is not made here.

## v2.0.2 (2026-12-01)

**A patch release: it corrects the docs about a JWW's DXF version, which SwiftJWW 2.1.0 changed.** The only Swift changes are two comments (the doc comment on `readJWW` and one in a test), and no behaviour changes. `Package.swift` is as in v2.0.1: `from: "2.0.0"` took SwiftJWW 2.1.0 on any fresh resolve from the day it was tagged (a resolve that already has 2.0.0 stays on it until updated), so this release changes what the docs say, not what a consumer resolves. It is taken with `from: "2.0.0"` as before.

**What SwiftJWW 2.1.0 changed, and what a caller of this package sees.** SwiftJWW 2.1.0 writes its DXF text as R2000 where 2.0.0 wrote R12 ([SwiftJWW#46](https://github.com/SecondMouseAU/SwiftJWW/issues/46)). The docs said `$ACADVER` is `AC1009` in five places (`CLAUDE.md`, `docs/reference/DrawingLoader.md`, the doc comment on `readJWW`, a test comment, and the v2.0.0 entry below), and they now say `AC1015` from 2.1.0 and `AC1009` in 2.0.0. Four of this package's JWW fixtures (an empty drawing, the plate, the dimensioned plate and the chained dimensions) were read through `DrawingLoader` and `ShapeLoader` on SwiftJWW 2.0.0 and on 2.1.0, and compared:

| | 2.0.0 | 2.1.0 |
| --- | --- | --- |
| `drawing.version` | `AC1009` | `AC1015` |
| `source.version` | `351` or `700` | `351` or `700` |
| `drawing.insUnits`, `unitsNotDeclared` | 4, none | 4, none |
| layers, warnings, shape count | the same | the same |
| `drawing.blocks` | none, or the `*D<n>` blocks | `*Model_Space`, `*Paper_Space`, then the `*D<n>` blocks |

Every handle in SwiftJWW's DXF text moved in 2.1.0. This package matches a rebuilt dimension to the report of the same call and reads no handle's value, so nothing here changes with them: on 2.1.0 the dimensioned plate has 1 rebuilt dimension and the chained dimensions 2. A test still holds only that `drawing.version` starts with `AC`, so it passes on both versions. The whole suite (205 tests) passes on 2.1.0.

**Not verified:** that a DXF written by SwiftJWW 2.1.0 opens in AutoCAD, ODA, BricsCAD or eDrawings. This package reads that text with SwiftDXF and does not write it out.

## v2.0.1 (2026-11-30)

**A patch release: it caps SwiftDWG at 0.2.x and corrects one doc.** No Swift source changes, and a resolve that already has SwiftDWG 0.2.0 is unchanged. It is taken with `from: "2.0.0"` as before.

**SwiftDWG is capped below 0.3.0 for now.** The requirement was `from: "0.2.0"`, which SwiftPM resolves to the newest 0.x, so the day SwiftDWG tags 0.3.0 every fresh resolve of this package would take it with no review, as SwiftDXF 0.6 was taken (see v2.0.0-beta.11 below, [#91](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/91)). It is now `.upToNextMinor(from: "0.2.0")` (0.2.x). Nothing in the package's source changes, and a resolve that already has 0.2.0 is unchanged. The cap reaches a consumer with the release that carries it: v2.0.0 and earlier still ask `from: "0.2.0"`. Moving the cap is a change made on purpose, with the list below.

**What SwiftDWG `main` (a23bfc0, read on 2026-11-30, 22 commits past 0.2.0, its PRs #17 to #21) does here, measured.** `main` was built against and the whole suite run serially (205 tests); then the same six DWGs (this repo's four, and `BLOCKPOINTPARAMETER.dwg` and `empty.dwg` from SwiftDWG's tests) were read on 0.2.0 and on `main` through `DWGLoader`, `DrawingLoader` and `ShapeLoader`, and compared.

| What `main` changes | What it does here |
| --- | --- |
| `ATTRIB` is decoded (#19) | **The one test that fails**, `ShapeBlockTests` "the shapes path says what DrawingLoader says, and more: what it made no edge of". The five attributes in `anonymous-names.dwg` are now `TEXT` on the shapes path (a `.noEdges` warning for `TEXT` on layer `0`, count 5, where `ShapeLoader` said `.emptyDrawing`), and `DrawingLoader` still says `.emptyDrawing`, which is the corner under v2.0.0-beta.12 below (a drawing whose only content is attribute values), now reached by a real file. The other five DWGs read the same. |
| Skipped records are keyed `NOT_DECODED_<type>` and carry their layer (#20) | No fixture holds an entity of a type SwiftDWG does not decode, so no test sees it. `DrawingLoader+Skipped.swift` classifies only the `UNREADABLE_` prefix, so a DWG's `VIEWPORT` would be warned as `.skippedEntities` with type `NOT_DECODED_VIEWPORT` (it is `VIEWPORT` on 0.2.0), counted by type alone, with `layer` `nil`, though the layer is now there (checked on the mapping with a DXF written for it, not on a DWG). `DWG.SkippedKind`, `DWG.unreadablePrefix`, `DWG.notDecodedPrefix` and `DWG.unreadableTableTypes` are new and would replace the copy of the prefix and table names. |
| `TOLERANCE` and `WIPEOUT` are decoded (#21) | Not measured: no fixture holds one. They are recognised but not decoded on 0.2.0 and would be read as `.tolerance` and `.wipeout` entities with their content on `main`, which SwiftDXF 0.6 already models for a DXF. |
| Every decoded header variable is written into the DXF text (#18) | The DXF text of each DWG has 245 to 248 header variables where it had 8. `drawing.version`, `insUnits` and every entity count and warning of `DrawingLoader` and `DWGLoader` are the same on all six. |
| `DWG.readerVersion` (#17) | New, and not used here. |

Everything else read the same: entity counts by type, `skipped`, `references`, block attribute definitions, and `DrawingLoader`'s warnings on all six DWGs.

**A correction to the docs.** `docs/reference/DWGLoader.md` has said since v2.0.0-beta.12 that the attributes of an insert are read for a DWG. They are read for a DXF (SwiftDXF 0.6), not for a DWG on SwiftDWG 0.2.0, whose sources hold only the object-type names `ATTRIB` and `ATTDEF` and no decoder; that is why `anonymous-names.dwg` gives no `TEXT` on the shapes path. The page now says so, and that SwiftDWG `main` decodes them.

**To adopt a 0.3.** Classify skipped records with `DWG.SkippedKind` instead of the copied prefix and table names, and decide whether to read the layer SwiftDWG now writes on a DWG's skipped records (`DrawingLoader` passes `layersKnown: false` for a DWG); settle the attribute-only corner above (the test, or `DrawingLoader` reading attributes as the shapes path does); and update the DWG notes in `CLAUDE.md`, `docs/reference/DWGLoader.md` and `docs/reference/DrawingLoader.md`. The cap ships alone as v2.0.1: it changes nothing a consumer on a resolved 0.2.0 sees, and it keeps a fresh resolve from taking a 0.3.

## v2.0.0 (2026-11-28)

**Stable release of the v2.0.0 line.** Everything `v2.0.0-beta.1` to `v2.0.0-beta.12` added since v1.8.0 (entries below), and the one change that merged after beta.12 was tagged (SwiftJWW 2.0.0, [#90](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/90), below), is in it, and it is taken with `from: "2.0.0"`, no longer by naming a pre-release. It requires OCCTSwift 4.0.0 or later; the 1.x line, last released at v1.8.0, stays on OCCTSwift 3.

Moves the OCCTSwift dependency from `exact: "4.0.0-beta.6"` to `from: "4.0.0"`, the first stable 4.x release, so this line no longer needs a pre-release of OCCTSwift. Beyond `v2.0.0-beta.12` this release carries the SwiftJWW 2.0.0 change below, which merged after beta.12 was tagged; the repin itself changes no source. The package builds with no deprecation warning and all 205 tests, those for the SwiftJWW change included, pass unmodified against OCCTSwift v4.0.0 (OCCT 8.0.2), run serially (185 in 22 suites and 20 in 3). The behaviours that changed without a compile error (damaged BREP and OCAF input refused, `Shape.solid(from:)`, `Shape.analyze`, `Shape.circularPattern`, the OCCT 8.0.2 numerics) moved no test expectation here.

**SwiftJWW 2.0.0: each rebuilt dimension's piece roles come from SwiftJWW, and a JWW declares its length unit ([#90](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/90)).** The minimum moves from SwiftJWW 1.5.0 to 2.0.0, a major release (its `RecoveredDimension.elementIndices` is now computed and `DXFWriter.Report.init` loses its `recoveredDimensionElements:` parameter; this package sets neither, so nothing here breaks). The whole package and its tests compile against it with no other change.

- **Piece roles are SwiftJWW's decision.** `RebuiltDimension.pieces` takes each piece's `kind` from `DXFWriter.Report.recoveredDimensionPieces` (SwiftJWW#35), mapped one to one from SwiftJWW's `Role`, instead of working it out again. The 0.001 sine that told a dimension line from an extension line, a copy of SwiftJWW's own threshold, is gone, so the two cannot drift apart. The mapping names every role with no default, so a role SwiftJWW adds stops this package compiling until it is placed. Nothing a consumer sees changes: on the JNR 2120 the 29 rebuilt dimensions still list 174 pieces (29 value texts, one copy, 58 arrow points, 30 dimension lines, 56 extension lines), and on the 2120 and dd12 every piece has the role `recoveringDimensions()` gave it.
- **A JWW declares millimetres, so it no longer has the `unitsNotDeclared` warning.** SwiftJWW's DXF text now has `$INSUNITS` 4 (SwiftJWW#34), so `DrawingResult.drawing.insUnits` is 4 for a JWW and neither `DrawingLoader` nor `ShapeLoader` says the file declares no length unit. This is a change a consumer can see: a caller that treated that warning on a JWW as "assume millimetres" no longer gets it, and has the unit in the drawing. SwiftDXF's contour step reads millimetres from the drawing too, so `DXFLoader.contourFaces(of:)` on a JWW's drawing no longer has the `unitlessAssumed` warning. Nothing else in the JWW path adds a unit warning.
- **The DXF text's version is not the JWW's.** SwiftJWW's header also declares `$ACADVER` `AC1009` (SwiftJWW#34), so `DrawingResult.drawing.version` is `AC1009` for a JWW (it was empty). `DrawingResult.source.version` is still the JWW's own (`700`, `351`), which the JWW path has always taken from the file and not the drawing; a test now holds both. Nothing in the JWW path reads the DXF's version. *Added 2026-12-01: SwiftJWW 2.1.0 declares `AC1015` (R2000) in place of `AC1009` ([SwiftJWW#46](https://github.com/SecondMouseAU/SwiftJWW/issues/46)) and moves every handle in its DXF text. `from: "2.0.0"` takes it, so `drawing.version` is `AC1015` for a JWW on a fresh resolve. The suite (205 tests) passes on 2.1.0, the rebuilt dimensions included, which are still matched by handle. Read through `DrawingLoader` and `ShapeLoader` on 2.0.0 and on 2.1.0, four of this package's JWW fixtures (an empty drawing, the plate, the dimensioned plate and the chained dimensions) give the same layers, warnings and shape count. The one difference a caller sees besides the version is `drawing.blocks`, which now starts with `*Model_Space` and `*Paper_Space` (before, it held only the `*D<n>` dimension blocks, or none). The test holds only the `AC` prefix.*
- **Tests.** The JWW read in `DrawingLoaderTests` now expects no `unitsNotDeclared` and `insUnits` 4 where it expected the warning; new tests cover each `JWWFixture` file (thirteen, from the plain plate to a block at scale) on `DrawingLoader` (expanded or not) and on `ShapeLoader`, the JWW's `source.version` against the DXF's, and the contour step. `JWWRebuiltPiecesTests` holds the role mapping to a written table, a role that contradicts its element's geometry to be taken as given (so no role is worked out here), each piece's kind to the report's role for every element of three written drawings, and, on the 2120 and dd12 where they are on the machine, every piece to the role `recoveringDimensions()` gave it as well as the extension lines to its geometry. The 2120 and dd12 tests also check for no `unitsNotDeclared`.

## v2.0.0-beta.12 (2026-11-25)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.6.** A consumer only gets this by naming it; the stable line stays at v1.8.0.

**In this release.** SwiftDXF 0.6 is adopted (the cap moves from 0.5.x to 0.6.x, from 0.6.1), and `ShapeLoader` now says everything it leaves out of the compound it returns: `.noEdges` for the eight entity types that have no edge here (text, dimensions, hatches, leaders, tolerance frames, solid fills, wipeouts and 3D faces), `.degenerate` for geometry with no size, and `.notBuilt` for geometry OCCT would not build ([#91](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/91)). **Breaking in two ways:** the three new `DrawingWarning.Kind` cases break an exhaustive `switch` over `Kind`, and `ShapeLoadResult.warnings` is no longer empty for a drawing with text or a dimension. The compound is unchanged. A consumer that cannot resolve SwiftDXF 0.6.1 or later alongside this package cannot use it.

**SwiftDXF 0.6 is adopted, and the shapes path says what it read and made no edge of ([#91](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/91)).** The cap moves from 0.5.x to 0.6.x: the requirement is `.upToNextMinor(from: "0.6.1")` (0.6.1 is what this was measured against, and compares an attribute's tag with its definition's as written, which decides which constant attributes of a block are counted below), so that a later minor that adds an entity case does not break a fresh resolve again, as 0.4.0 and 0.6.0 did (#60, #91); it is adopted by raising the cap. SwiftDXF 0.6.0 adds the `DXF.Entity` cases `.tolerance`, `.solid`, `.wipeout` and `.face3D`, and reads `SOLID`, `WIPEOUT`, `3DFACE` and `TOLERANCE` as entities and a block's `ATTDEF`s onto the block (`Block.attributeDefinitions`), where 0.5 counted all of them as skipped. `DXFLoader` makes no edge of the four, as of a hatch or a leader, but it no longer drops any of them without a word.

- **A new warning, `DrawingWarning.Kind.noEdges`,** is given by the shapes path (`ShapeLoader`, `DXFLoader.load`, `DWGLoader` and `JWWLoader` when they build shapes) for each type and layer of entity it read and made no edge of: `TEXT` (which is `MTEXT` too), `DIMENSION`, `HATCH`, `LEADER`, `TOLERANCE`, `SOLID`, `WIPEOUT` and `3DFACE`. It has the type, the layer and the count, and an entity in a block that was expanded counts once for each reference. `DrawingLoader` never gives it: it returns the entities themselves, so nothing is left out there. **This is source-breaking for an exhaustive `switch` over `DrawingWarning.Kind`**, as `extrusionNotApplied` and `expansionTruncated` were in beta.6.
- **Two more, `.degenerate` and `.notBuilt`, for drawable geometry that makes no edge.** The shapes path dropped these without a word. `.degenerate` is geometry with no size: a `LINE` with equal end points in x and y (its z is not used), a `CIRCLE` or `ARC` with no positive radius, a polyline with no vertices or a segment between equal points (counted as a segment, not an entity; a closed polyline that repeats its first vertex is ordinary and not counted), and an `ELLIPSE` or `SPLINE` that SwiftDXF's fit gives no pieces for (its degenerate input, such as an ellipse of ratio 0 or a spline of one point). `.notBuilt` is geometry with a size that OCCT would not make an edge of, such as a `LINE` with an infinite coordinate, and, with no type, edges that were made and could not be joined into a compound, which loses all of them. Each has the type, the layer and the count, which is entities, or segments of a polyline, or pieces of a fit. Nothing is built differently: the same edges come out as before, and a drawing with none of this carries no new warning.
- **What a consumer of `ShapeLoader` sees.** `ShapeLoadResult.warnings` is no longer empty for a drawing that has text or a dimension: before, only the four that SwiftDXF 0.5 counted as skipped (`SOLID`, `WIPEOUT`, `3DFACE` and `TOLERANCE`) were warned about, as `.skippedEntities`, and a `TEXT`, `DIMENSION`, `HATCH` or `LEADER` never was. A caller that treats any warning as a problem should look at `kind`: `.noEdges` is information about the format's limit, not damage to the file, `.degenerate` is geometry with no size to lose, and `.notBuilt` is the one that may be a real loss. The compound is unchanged.
- **The shapes path reads attributes.** `shapeReadOptions` now sets `expandAttributes`, so the visible attributes of a block reference, and the constant attributes of its block, come through as `TEXT` and are counted. Without it SwiftDXF 0.6 keeps an `ATTRIB` on its reference and an `ATTDEF` on its block, and a drawing's drawn text would be counted short. `ShapeLoader` and `DrawingLoader` still agree on every warning but this new kind, except in one corner: a drawing whose only content is the attribute values of references to blocks with no entities is empty to `DrawingLoader` (`.emptyDrawing`) and holds text on the shapes path.
- **`DrawingLoader` and an `ATTDEF` or a `SOLID`.** They are no longer `.skippedEntities`: a `SOLID`, `WIPEOUT`, `3DFACE` and `TOLERANCE` are in `drawing.entities`, and an `ATTDEF` is on its block. A DXF with only unmodelled types (an `MLINE`, say) is still counted as skipped, by type and layer.
- **Tests.** `ShapeNoEdgeWarningTests`: each of the eight types gives one warning with its type, layer and count and no edge; counts by type and layer, in order, and once for each reference of a block; a visible constant attribute is counted as `TEXT` (and the test fails with `expandAttributes` off); a drawing of edges alone has none; `DrawingLoader` has none; a DWG's `DIMENSION` has its layer. Thirteen expectations in six tests that assumed 0.5's skipped-entity report now follow 0.6: the tests of skipped entities use an `MLINE`, a type SwiftDXF still does not model, in place of a `SOLID`, and a new `DrawingLoaderTests` test holds that a `SOLID`, `WIPEOUT`, `3DFACE` and `TOLERANCE` are entities with no warning. `ShapeDroppedWarningTests` (twelve tests): each degenerate cause, a polyline segment counted alone, a closed polyline that repeats its first vertex and a one-vertex polyline that are not counted, a line that differs only in z, an ellipse and a spline that fit to nothing, a `LINE` OCCT will not build, edges that cannot be joined into a compound, a drawing of valid geometry that carries none, `DrawingLoader` that has none, and the tally's order. The two tests that compared the shapes path's warnings with `DrawingLoader`'s now leave out the three kinds only the shapes path gives. No DWG fixture here has a skipped entity under 0.6, so the rule that a DWG's skipped entities have no layer is held by the DXF test that reads with `layersKnown: false`.

## v2.0.0-beta.11 (2026-11-25)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.6.** A consumer only gets this by naming it; the stable line stays at v1.8.0.

**In this release.** A fix for a `DirectoryWatcher` change that could be lost while the watcher attached ([#80](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/80)); the pieces of each rebuilt JWW dimension ([#77](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/77)) and solid fills in blocks in the `SOLID` warning ([#81](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/81)); and SwiftDXF held below 0.6.0 so a fresh resolve compiles ([#91](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/91)). Three changes have no effect on a consumer ([#30](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/30)): the planar vertex, line and arc edges `DXFLoader` builds now come from one internal helper, `MeshIO`'s OBJ and PLY readers share one weld initialiser, and the docs state the DWG limits, the formats table and the install line in one place each. `ecosystem.yml` now lists every package `Package.swift` depends on ([#84](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/84)).

**`DirectoryWatcher` no longer misses a change made while it is attaching ([#80](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/80)).** The watcher reads the watched path (opens it, snapshots a directory) and then registers the kevent that watches it, and registration is not synchronous with that read. kqueue reports only changes made after registration, so a file written into a directory in that gap was never reported, and neither was an intermediate directory created while the watcher sat on a missing ancestor: `mkdir` then an immediate write of the first file into it could be lost, about 3 times in 100 under CPU load. The watcher now reads the path again once its source is registered and reports the difference; it also re-resolves a fallback ancestor, and re-attaches to a path that was deleted or replaced in the gap. No API change and no change to what is reported in the ordinary case; a change landing in the gap is now reported where it was lost (and may rarely be reported twice, as one write can already produce more than one notification). The `DirectoryWatcher` tests that failed intermittently (`t_startsCleanlyWhenMultipleAncestorLevelsAreMissing`, `t_recoversWhenAFallbackAncestorIsDeletedAndRecreated`) were this race, not slow delivery: a failing run never fired, even given 15 s. Four new tests make a change at exactly that point through an internal `testHookBeforeArming` seam, so they do not depend on timing. `t_repeatedStartStopDoesNotLeakFileDescriptors` was a separate test-only flake (it counted the whole process's descriptors while other tests ran) and now counts only the descriptors under its own directory.

**Each rebuilt JWW dimension lists the pieces it was built from ([#77](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/77)).** `DrawingResult.RebuiltDimension` named each dimension SwiftJWW rebuilt from loose pieces by the identity of its `.dimension` alone, so a consumer could not see what the recovery had paired. It now has `pieces`: for each loose element the dimension was built from, its `kind` (`valueText`, `valueTextCopy`, `arrowPoint`, `dimensionLine` or `extensionLine`), its `points` at full size (both ends of a line, otherwise one point), its `layer` as written (`0-E`) and its `elementIndex` among the JWW file's top-level elements. The elements come from SwiftJWW 1.5.0's writer report (`DXFWriter.Report.recoveredDimensionElements`, SwiftJWW#22). A line parallel to the dimension (the angle between them under a thousandth of a radian, as SwiftJWW's recovery takes it) is a dimension line, and any other an extension line. A piece two dimensions share, such as the one dimension line of a chain, is listed under each.

- **Source compatible.** `RebuiltDimension.init(identity:pieces:)` defaults `pieces` to `[]`, so a call to `init(identity:)` still compiles. A rebuilt dimension read from a JWW now carries its pieces, so it no longer equals one made from its identity alone; compare `identity` for that. One existing test made that comparison and now compares identities.
- **The copies of the writer's scale rule and layer naming are gone.** The factor each layer group was multiplied by is the writer report's `appliedScales`, and layer names come from `DXFWriter.layerName`, so the internal `appliedScale` and `layerName` are removed, with the note to check them when moving SwiftJWW. A group's `scaleNotStated` warning now follows from what the writer did: it is given when the factor applied differs from the scale the group states. Nothing a consumer sees changes. `LayerGroupScale.layerNamePrefix` still forms its prefix itself, and a test holds it to `DXFWriter.layerName` for every group and layer. One number is copied from SwiftJWW instead: the 0.001 sine that tells a dimension line from an extension line, which its recovery uses; the writer's report does not say each piece's role, and a test on the real drawings checks the labels against the recovery.
- **Solid fills in blocks are reported ([#81](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/81)).** The `SOLID` warning counted only the fills at the top level, so a fill inside a block was never reported. SwiftJWW 1.5.0 counts them (SwiftJWW#24), and the warning now counts them as the `unreadable` warning counts: once for each placement of the block when blocks are expanded (the default, and the shapes path), and once in each block definition when they are not, when the message says how many are in block definitions as the `unreadable` message does. A drawing with fills only at the top level gets the same warning as before; one with fills in blocks gets a higher count, or a warning where it had none.
- **Tests.** `JWWRebuiltPiecesTests`: the dimensioned plate written in the test lists its six pieces exactly; two chained dimensions written in the test share their dimension line, an arrow point and an extension line, and a value stored twice is a `valueTextCopy`; a chain in layer group A at 1:5 is on layers `A-E` and multiplied by 5; a vertical and a slanted dimension label their dimension line and extension lines; the layer-name prefix agrees with the writer. On the JNR 2120, where it is on the machine, the 29 rebuilt dimensions list 174 pieces (29 value texts, one copy, 58 arrow points, 30 dimension lines and 56 extension lines), which together are exactly the 125 elements on layer `0-E`, and each dimension's two arrow points are its measured distance apart to within 1e-5; on the 2120 and on dd12 the lines labelled extension lines are exactly those SwiftJWW's recovery found. `JWWFullSizeTests` gains a solid fill in a block placed twice, beside one at the top level: 3 with blocks expanded, on both paths, and 2 without, one of them in a block definition. The test target now depends on SwiftJWW directly, to read the 2120's elements.

**SwiftDXF is capped below 0.6.0 for now ([#91](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/91)).** The requirement was `from: "0.5.0"`, which SwiftPM resolves to the newest 0.x, and SwiftDXF 0.6.0 (and 0.6.1) did not compile with `DXFLoader`: it adds the `DXF.Entity` cases `.tolerance`, `.solid`, `.wipeout` and `.face3D`, and it reads `SOLID`, `WIPEOUT`, `3DFACE`, `TOLERANCE` and a block's `ATTDEF`s instead of counting them as skipped, which six tests and the skipped-entity warnings assume. The requirement is now `.upToNextMinor(from: "0.5.0")` (0.5.x). Nothing in the package changes; adopting 0.6.x is tracked in #91.

## v2.0.0-beta.10 (2026-11-19)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.6.** A consumer only gets this by naming it; the stable line stays at v1.8.0.

**Newer readers underneath.** The minimum versions move to SwiftJWW 1.5.0, SwiftDXF 0.5.0 and SwiftDWG 0.2.0, and the full suite passes on them.

- **SwiftJWW 1.5.0.** An elliptical arc with a negative sweep is written as the part of the ellipse it covers, not the rest of it, so the known limit noted under #67 below is gone (SwiftJWW#23); an ellipse with a minor-to-major ratio above 1 is written as valid DXF (SwiftJWW#27). It also counts solid fills inside blocks (`Drawing.skippedSolidCount`, SwiftJWW#24) and its writer report names the pieces each rebuilt dimension was built from (SwiftJWW#22); this package does not use either yet: the `SOLID` warning still gives the top-level count, and recording the pieces is [#77](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/77).
- **SwiftDXF 0.5.0.** The `string` of a `.text` entity is the text as it reads: `%%c`, `%%d` and `%%p` become `⌀`, `°` and `±`, MTEXT formatting codes are removed, and stacked tolerances are kept as data in `Drawing.textContent(ofEntityAt:)` (SwiftDXF#32). This package never reads the string, so nothing here changes, but a caller of `DrawingLoader` gets decoded text for a DXF, a DWG and a JWW alike.
- **SwiftDWG 0.2.0.** R14 lightweight polylines and hatches are read instead of coming through empty, and one that cannot be read is counted as unreadable (SwiftDWG#12), so `DrawingLoader` gives their geometry and its warnings say what was lost.


**A JWW reads at full size, with its dimensions ([#67](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/67)).** `DrawingLoader` read a JWW at the size it is drawn on the sheet and with no dimensions. SwiftJWW's DXF writer wrote each element as drawn, so a part drawn at 1:80 came in at one eightieth of its size with nothing to say so, and it wrote each dimension as loose lines and text. SwiftJWW 1.4.0's writer can do both, and this package now asks it to.

- **Full size.** Each element is multiplied by the scale of its own layer group (`DXFWriter.Options(fullSize: true)`). `DrawingResult.layerGroupScales` states the scale of each layer group that holds part of the drawing. A group that states no usable scale is read at drawn size, with a `.scaleNotStated` warning. Groups at different scales give a `.mixedScales` warning: each is at its own full size, so they no longer sit relative to each other as on the sheet.
- **Rebuilt dimensions.** Many Jw_cad drawings keep a dimension as loose pieces (a dimension line, extension lines, two arrow points and the value) marked with Jw_cad's dimension flags. SwiftJWW pairs each value with the arrow points whose distance gives it and writes the pair as a `DIMENSION` (`recoversDimensions: true`). They come back as `.dimension` entities, and `DrawingResult.rebuiltDimensions` lists their identities, so a consumer can tell an inferred dimension from one stored in the file. A value it cannot explain (a radius, a diameter, an angle, or a value with no arrow points at the stated distance) stays a loose text, is listed in `DrawingResult.unexplainedDimensionValues` with its position at full size, and has an `.unexplainedDimensionValue` warning. A dimension stored as a record comes back as a `.dimension` when the file is version 4.20 or later; in an older file the record has no measured points, SwiftJWW writes it as a loose line and text, and its value is listed and warned about the same way. Which pieces each dimension was built from is not recorded yet ([SwiftJWW#22](https://github.com/SecondMouseAU/SwiftJWW/issues/22)).
- **`ShapeLoader` reads a JWW the same way.** `.jww` now goes through the same read and the same drawing-to-edges step as DXF and DWG, so the compound is at full size, block references are expanded, and `ShapeLoadResult.warnings` is what `DrawingLoader` gives for the file. A dimension written as a `DIMENSION`, stored or rebuilt, is annotation and has no edges, as for a DXF; the lines of one that is not (a value nothing explains, or a record from a file older than 4.20) stay lines. The old JWW-only mapping in `JWWLoader`, which drew every dimension's lines as edges and did not expand blocks, is removed.
- **Solid fills are reported.** SwiftJWW skips a JWW solid fill (`CDataSolid`) and only counts it. Both loaders now give a `.skippedEntities` warning for `SOLID` with that count and no layer, as a DXF `SOLID` gets one, where before nothing said so. A solid fill inside a block is dropped by SwiftJWW without being counted, so it is still not reported ([SwiftJWW#24](https://github.com/SecondMouseAU/SwiftJWW/issues/24)).
- **Breaking.**
  - Every JWW comes back at full size, which for a drawing at 1:80 is 80 times what it was. A consumer that scaled a JWW itself has to stop.
  - `ShapeLoader`'s compound for a JWW changes beyond its size: the geometry inside block references is now in it, and the lines of a dimension written as a `DIMENSION` are not.
  - JWW layers are named `<group>-<layer>` in hexadecimal (`0-E`), as Jw_cad names them in its own exports, not by the bare layer number (SwiftJWW 1.4.0). A consumer that matched the old names has to change.
  - `DrawingWarning.Kind` gains `scaleNotStated`, `mixedScales` and `unexplainedDimensionValue`, so an exhaustive `switch` over it needs them.
  - `DrawingResult` gains `rebuiltDimensions`, `unexplainedDimensionValues` and `layerGroupScales`. Its initialiser takes them as defaulted parameters, so existing calls compile.
- **SwiftJWW moves to `from: "1.4.0"`**, which has the writer options and `DXFWriter.output` with its report.
- **Known limits.** Loose dimension pieces inside a JWW block are not rebuilt, and an older dimension record inside a block is not listed (both are scanned at the top level only). An elliptical arc with a negative sweep may be drawn as the rest of its ellipse, because SwiftJWW's writer does not reorder its ends as it does for a circular arc ([SwiftJWW#23](https://github.com/SecondMouseAU/SwiftJWW/issues/23)); the removed JWW-only mapping drew it correctly on the shapes path, and `DrawingLoader` already had this before. None of the 24 ellipses in the three drawings checked has a negative sweep.
- **Tests.** `JWWFullSizeTests` writes JWW files in the test: a plate drawn at 1:10 with one dimension kept as loose pieces and a radius value nothing explains, the same width as a stored dimension record in a version 7.00 file and in a version 3.51 file, a block placed in a group at 1:10, a solid fill, two layer groups at different scales, and a group that states no scale, alone and beside a scaled one. Three JWW files join the test that holds the shapes path's warnings equal to `DrawingLoader`'s. Two real drawings are checked where they are on the machine: the JNR 2120 (1:80) gives 29 rebuilt dimensions and no unexplained value, each within one unit of its label's last digit, and dd12 (1:80) gives 14 with two unexplained values, `5,186.6` and `838.2φ`. Those tests, and the existing dd12 extent test, are skipped where the file is absent. The dd12 extent test used to wrap its expectations in a known issue, which turned a real failure into a pass; it now fails like any other test, and expects 80 times the extent it had.

**`ShapeLoader` fits a DXF or DWG spline or ellipse to lines and circular arcs, instead of flattening it to chords ([#75](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/75)).** A spline was flattened to a chain of straight edges, and an ellipse to a fixed 48 chords whatever its size or shape, with no stated tolerance. Both now go through SwiftDXF's `Entity.fitted(tolerance:)`, the fit `Drawing.contours` makes, and its pieces become edges by the same conversion `loadContours` uses. The tolerance is the one splines already had, one ten-thousandth of the drawing's diagonal in the drawing's own units. A spline that is exactly a line or an arc is one edge of that kind, and a circle drawn as an ellipse is two arcs.

**This changes what `ShapeLoader` returns for a DXF or DWG with a spline or an ellipse:** fewer edges, and arcs among them. A consumer that counts edges, or assumes every edge is straight, sees the difference. Measured:

- `spline.dxf` (in the repo): 105 edges, all lines, become 23: one line and 22 arcs.
- A third-party part drawing with 465 splines (not in the repo): 23,379 edges become 4,767. The splines go from 19,468 chords to 856 pieces, 30 of them exactly lines or arcs. The farthest a new edge lies from its spline, against a dense reference, is 0.027 where the tolerance is 0.055.
- Ellipses, major radius 1 to 1000 and ratio 0.1 to 1: the 48 chords strayed 7.6 to 10 times the tolerance. The fit takes 2 to 29 pieces and stays within 0.52 times it.

Decisions on the issue's five questions: the tolerance is unchanged; ellipses are fitted as well as splines; the tolerance is not exposed; a fit that misses its tolerance is not reported (a new `DrawingWarning` case would break an exhaustive `switch` in a consumer); it is the default, not an option. The JWW loader is unchanged and still samples an ellipse as 48 chords.

**The `OCCTSwiftIO` target no longer depends on `MeshIO` ([#29](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/29)).** Nothing under `Sources/OCCTSwiftIO` or `Tests/OCCTSwiftIOTests` imports `MeshIO`, so the dependency only made every consumer of the `OCCTSwiftIO` product compile the mesh-format stack behind it: ThreeMF (and so C++ `pugixml` and C++ interoperability), SwiftGLTF, SwiftPMX and SwiftX. The `MeshIO` product is unchanged and still available on its own. No source change for a consumer of either product; a consumer that relied on `OCCTSwiftIO` to bring `MeshIO` in must now name the `MeshIO` product itself. `README.md` and `docs/index.md` no longer say `OCCTSwiftIO` builds on `MeshIO`.

## v2.0.0-beta.9 (2026-11-16)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.6.** A consumer only gets this by naming it; the stable line stays at v1.8.0.

**`ShapeLoader` expands block references on a DXF and a DWG, and reports what it left out ([#70](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/70)).** The shapes path read a drawing without expanding its `INSERT`s and had nowhere to say so, so a drawing whose geometry sits in blocks came back looking complete and nearly empty. On four real DWGs (the measurements are in the issue) it lost 8 %, 39 %, 42 % and 44 % of the curves; on the railway drawing the part's own outline, an axle placed three times, was among them. Two changes, the issue's option 3:

- **Blocks are expanded.** DXF and DWG are read with `DXF.ReadOptions(expandBlocks: true)`, as `DrawingLoader` reads them, so the geometry inside a block reference is in the compound, placed as the reference places it. This changes what a DXF with blocks loads: it now has more edges, the ones it was missing. A DXF with no blocks is unchanged.
- **`ShapeLoadResult.warnings: [DrawingWarning]`.** New, defaulted to `[]`, so source compatible. For DXF and DWG it is `DrawingLoader.warnings(...)` for the same read: entities of a type with no entity form (`SOLID`, `ATTDEF`, ...) by type and layer, entities and records a DWG could not read, a block that is missing, cyclic or nested too deep, paper space, an undeclared unit, an empty drawing. The shapes path and `DrawingLoader` now say the same about a file, and a test holds them equal on every drawing it has. Other formats leave it empty; JWW does not report yet ([#67](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/67)). Text, dimensions, hatches and leaders are read but have no edges, by design, and are not warnings.

The tests use a DXF written in the test, with a block inserted three times and one that names no block. The DWG fixtures hold no curve in a block, so for a DWG the tests check that the references are expanded (the five `INSERT`s of `anonymous-names.dwg` are placed and their five `ATTDEF`s counted) and that its warnings equal `DrawingLoader`'s; a DWG with block geometry is not tested here. `docs/reference/CADFileFormat.md` listed neither `dxf` nor `dwg`; both are there now.

## v2.0.0-beta.8 (2026-11-15)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.6.** A consumer only gets this by naming it; the stable line stays at v1.8.0.

**`CADFileFormat.dwg`: `ShapeLoader` loads a DWG as one compound of edges ([#58](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/58), "also worth deciding").** `ShapeLoader.load(from:format: .dwg)` reads the DWG in process through SwiftDWG and builds the same compound of curve edges `DXFLoader` builds for a DXF (lines, arcs, circles, ellipses, polylines and splines in the z = 0 plane; text, dimensions, hatches and leaders have no edges). `CADFileFormat(fileExtension: "dwg")` now gives `.dwg`. The drawing-to-shapes step is shared with DXF (`DXFLoader.shapes(of:)`), so the two formats cannot drift apart, and the same plate read from a DWG and from a DXF gives the same edges and bounds. A bad file throws `DWG.Error`, as `DWGLoader` does.

- **Breaking, as the beta.6 entry said it would be: `CADFileFormat` gains a case**, so an exhaustive `switch` over it needs `.dwg`. This package has none outside `ShapeLoader`; a consumer's (OCCTSwiftTools, for one) needs the case. The OCCTSwift pin does not move, so this stays a pre-release.
- **Limit, the same as DXF's: block references are not expanded, and nothing is reported.** A `ShapeLoadResult` has nowhere for warnings, so an entity SwiftDWG could not read, or an `INSERT` left unexpanded, is not said anywhere on this path. A DWG whose geometry sits in blocks (the mechanical sheet in #56 has 132 references) loads close to empty. `DrawingLoader`, which expands blocks by default and reports what it left out, is the call for those. Expanding blocks on the shapes path, for DXF as well as DWG, would change DXF's behaviour and is not done here.

## v2.0.0-beta.7 (2026-11-15)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.6.** A consumer only gets this by naming it; the stable line stays at v1.8.0.

**A STEP assembly loads as its leaves, not as its root as well ([#41](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/41)).** `ShapeLoader` read a STEP file through `Document.shapesWithColors()`, which returns every node that has a shape. An assembly's root holds the compound of everything below it, so it came back beside the children that make it up: a three-solid assembly gave four bodies, one of them a compound of all three, and every triangle was drawn twice, picked twice and counted twice. The loader now walks the assembly tree and returns one entry per leaf, with the leaf's colour and its placement in the assembly. A component that is itself an assembly is split into its solids (the XCAF reference reports no children of its own, only the compound of its parts), and each takes the component's colour. An assembly whose children give no shape, and a compound that is the only thing in the file, are still loaded, as the model. The change affects STEP only; STL, OBJ, BREP and IGES were not affected. A caller that read the root as a body, to get the whole assembly as one shape, now gets its leaves.

## v2.0.0-beta.6 (2026-11-14)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.6.** A consumer only gets this by naming it; the stable line stays at v1.8.0.

**Builds on a fresh resolve again ([#60](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/60)).** v2.0.0-beta.5 asked for SwiftDXF `from: "0.3.0"`, which SwiftPM resolves to the newest 0.x, and SwiftDXF 0.4.0's new `DXF.Entity` cases (`.hatch`, `.leader`) made `DXFLoader`'s `switch` non-exhaustive, so beta.5 did not compile for a consumer that did not constrain SwiftDXF. The floor is now `from: "0.4.0"` and the loader handles the new cases. This release also adds `DrawingLoader` (DXF, DWG and JWW through one entry point) and reads DWG in process through the new SwiftDWG dependency, with no converter to build or find.

**One entry point for 2D drawing import: `DrawingLoader.read(from:options:)` ([#54](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/54)).** DXF, DWG and JWW come back as one `DrawingResult`: the SwiftDXF `DXF.Drawing`, a `DrawingSource` (file name, SHA-256, format and the format's own version) and `DrawingWarning`s as data (skipped entities by type and layer, entities and records a DWG could not read, paper space, missing or cyclic blocks, entities a non-uniform scale could not carry, undeclared units, an empty drawing). The format is told from the file's bytes (`DrawingFormat.sniff`), with the extension consulted only when the bytes say nothing. JWW is read by SwiftJWW and passed through its DXF writer, so a JWW insert expands like a DXF one. Block references are expanded by default (`Options.expandBlocks`), with the references recorded in each entity's identity. `DXFLoader.readEntities(from:options:)` and `DWGLoader.readEntities(from:options:)` take SwiftDXF's `DXF.ReadOptions`. The hash helper is shared (`FileDigest`).

**DWG tests on files AutoCAD wrote ([#58](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/58) item 3).** `Fixtures/DWG/autocad/` holds small drawings saved by AutoCAD (AC1027 and AC1032), including a DWG with the DXF AutoCAD wrote from the same drawing, taken unmodified from the acadrust repository, where they are published under MPL-2.0 (the licence and the origin are in that folder). They test the reader on files it did not write itself: the line end points, the linear dimension's definition points and rotation, the handles AutoCAD gave (`2C1`, `2C2`, `2C3`) and the names of anonymous blocks, each as the files' author documents them, and the DWG's tables against AutoCAD's own DXF of it. AC1009 to AC1024 still have no independent fixture here (SwiftDWG's own tests cover its releases).

**SwiftDXF moves to `from: "0.4.0"`.** 0.4.0 carries the work behind #55, #56, #57 and #59 (see its README): `DIMENSION` rotation, a computed measurement and `measurement` that is `nil` when group 42 is absent, zero or negative (it was `-1.0` for SolidWorks and McMaster files; use `computedMeasurement` for the value), the dimension style's precision and the text split into parts; `Drawing.identities` (the DXF handle, else the position); block references, the layer and line type tables and per-entity line types; `Entity.fitted(tolerance:)` for splines and ellipses; and the extrusion of arcs, circles and polylines applied. `DXF.Entity` gains `.hatch` and `.leader`, and `DXF.Warning` gains `.extrusionNotApplied` and `.expansionTruncated`, so an exhaustive `switch` over either needs the new cases: `DXFLoader` ignores hatches and leaders (no edges), and `DrawingWarning.Kind` gains `extrusionNotApplied` and `expansionTruncated`. HATCH and LEADER no longer appear in `skipped`. Identities no longer carry a `#` (`31`, `A1/C1`).

**Tests.** The same 100 x 60 plate is read from a DXF (`Fixtures/Drawing/plate.dxf`), the DWG and a JWW generated at test time (`Support/JWWFixture.swift`), and the three have the same lines and circle.

**DWG: Tools/dwg2dxf is gone, SwiftDWG reads it in process ([#58](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/58) item 1).** `DWGLoader.readEntities(from:options:)` returns a `DWGLoader.Conversion`: the drawing in the same SwiftDXF entity model `DXFLoader.readEntities` returns, the source's SHA-256 and DWG version code, and `warnings` (what the reader could not read, an empty result). It reads through [SwiftDWG](https://github.com/SecondMouseAU/SwiftDWG) (`from: "0.1.0"`, MIT, which needs SwiftDXF 0.4.0 or later), a Swift port of ACadSharp's DWG reader with the Open Design Alliance's specification. No subprocess, no Rust toolchain, no tool to find at run time, and not macOS-only. `Tools/dwg2dxf` (the Rust crate on acadrust), `OCCTSWIFTIO_DWG2DXF` and the cargo build and cache steps in `tests.yml` are removed, and the DWG tests, which took a known-issue path without the converter, run unconditionally. `import OCCTSwiftIO` re-exports SwiftDWG's `DWG` namespace, as it does SwiftDXF's `DXF`, because a bad DWG throws `DWG.Error`.

- **Breaking, against main; none of it was in a release.** `DWGLoader.readEntities(from:converter:options:)` loses `converter:`. Removed: `DWGLoader.locateConverter`, `DWGLoader.converterEnvironmentVariable`, `DWGLoader.DWGError` (catch `DWG.Error`: `.notADWG`, `.unsupportedVersion`, `.truncated`, `.invalid`) and `DWGLoader.Conversion.converter`.
- **Not breaking against main: `DrawingLoader.Options.converter`, `DrawingSource.converter` and `DrawingWarning.Kind.converter`.** They exist only in the unmerged DrawingLoader change (#61); this change removes them before they land, because with no converter there is nothing to record in them and a field that is always `nil` would only mislead. `DrawingSource` records the file, its hash, its format and the format's version.
- **The reader now runs in your process.** The subprocess contained whatever went wrong inside the converter. SwiftDWG 0.1.0 ends a corrupt file in a `DWG.Error` or in a drawing that counts what it lost, and is not meant to trap or never return; its README says that is checked by inverting sampled bytes of its committed drawings and of the AutoCAD samples, and not proved for every byte, so a file found to trap or hang is a bug to report. A pipeline that reads DWGs it does not trust can still run the reader out of process.
- **New: `DrawingWarning.Kind.unreadable`.** SwiftDWG leaves out an entity, table record or block it cannot read and counts it in `skipped` as `UNREADABLE_<type>`. `DrawingLoader` reports each type as `.unreadable` (`type` without the prefix, `OBJECT` when the object has no readable type) and no longer reports it as `.skippedEntities` or as paper space. Blocks that are not expanded (`expandBlocks: false`) are counted too. A file damaged in its structure, such as an unreadable layer, line type, text style, dimension style or block control object, throws `DWG.Error` and is not wrapped.
- **Changed: a DWG's skipped entities have no layer.** SwiftDWG writes the entities it does not model, and the ones it could not read, as bare records, so SwiftDXF counts them on layer `0` (on the layer of the `INSERT`, in a block that was expanded) whatever their layer was. `DrawingWarning.layer` is `nil` for a DWG, and there is one `.skippedEntities` warning per type.
- **Changed: releases read.** SwiftDWG reads R2000 to R2018, and R14 for simple entities. R12 and earlier throw `DWG.Error.unsupportedVersion`; the converter's documentation said AC1009 and later, though no fixture of those releases was ever tested.
- **Unchanged: `CADFileFormat` has no `.dwg` case** and `ShapeLoader` does not load DWG: it is an entity-level read through `DrawingLoader` and `DWGLoader`. Adding the case is source-breaking for an exhaustive `switch` and needs a shapes path for DWG (the DXF one reads a file, not a drawing); it is left to the maintainer ([#58](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/58), "also worth deciding").
- **Tests.** The two AutoCAD-written DWGs and the pair (`point_object_id.dwg` and the DXF AutoCAD wrote from it) from the previous entry now read through SwiftDWG, and the pair agrees on the layer, line type and dimension style tables, handles included. A truncated, damaged or newer-release file throws `DWG.Error` from both loaders, and a non-DWG does from `DWGLoader` (from `DrawingLoader` when the file is named `.dwg`), a sample of single inverted bytes of two DWGs ends in a drawing or a `DWG.Error` and never in a crash, and what SwiftDWG cannot read comes through as `.unreadable`.

## v2.0.0-beta.5 (2026-10-24)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.6.** Shipped without an entry here; this one is written afterwards from the tag (`0695776`). It does not compile on a fresh resolve, because of SwiftDXF 0.4.0 ([#60](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/60)); use v2.0.0-beta.6.

**DXF closed regions as planar faces, on SwiftDXF 0.3.0.** The SwiftDXF dependency moves from `from: "0.2.0"` to `from: "0.3.0"`, which adds `DXF.Entity.spline` (source-breaking for any exhaustive `switch` over `DXF.Entity`; this package's loader is updated) and the OCCT-free contour layer (`drawing.contours`). The OCCTSwift pin is unchanged.

- New `DXFLoader.loadContours(from:options:)` and `DXFLoader.contourFaces(of:options:)` return a `DXFContourResult`: one `DXFContourFace` (face, outer wire, hole wires, analytic area, source contour) per closed region, plus SwiftDXF's `warnings`, `openChains`, `unit`, `unitScale` and `maxFitDeviation` as data, and `shapeLoadResult` for `ShapeLoader` consumers. Chaining, nesting, unit conversion and ellipse/spline fitting stay in SwiftDXF; this package only builds OCCT edges, wires and faces. Arcs are true circular arcs, lines are lines.
- `DXFLoader.load(from:)` and `ShapeLoader` behave as before (one compound of edges). `SPLINE` now loads in that path, flattened to straight edges at one ten-thousandth of the drawing diagonal; ellipses are still polylined. Bulged polyline arcs now share the contour segment geometry.
- Tests copy ezdxf-generated fixtures from SwiftDXF's test suite into `Tests/OCCTSwiftIOTests/Fixtures/DXF`.

## v2.0.0-beta.4 (2026-10-17)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.6.** A consumer only gets this by naming it; the stable line stays at v1.8.0.

Moves the OCCTSwift dependency from `exact: "4.0.0-beta.5"` to `exact: "4.0.0-beta.6"`. No source change: the package builds and all tests pass unmodified against beta.6. Nothing in beta.6's breaks (`simd` removed from the public surface, `offsetWire` sign, `circularPattern` partial-angle stepping) reaches this package's call sites.

## v2.0.0-beta.3 (2026-10-10)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.5.** A consumer only gets this by naming it; the stable line stays at v1.8.0.

Moves the OCCTSwift dependency from `exact: "4.0.0-beta.4"` to `exact: "4.0.0-beta.5"`. No source change: the package builds and all tests pass unmodified against beta.5. Nothing in beta.5's three breaks (`Shape.isEmptyShape` removed, `Shape.analyze(tolerance:)` wire ordering, `Shape.solid(from:)` on an open body) reaches this package's call sites.

## v2.0.0-beta.2 (2026-09-30)

**Pre-release. Same code as v2.0.0-beta.1; use this tag instead.** v2.0.0-beta.1 was cut at `ccf49c3`, then
deleted and recreated at `39abfc9` to fix the OCCTSwift pin (see below). Moving a published tag changes the commit
a version resolves to, so a consumer who had already resolved beta.1 gets a SwiftPM fingerprint mismatch
("does not match previously recorded value") on their next resolve
([#46](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/46)). beta.2 carries the exact same tree as the
current beta.1 (`39abfc9`) under a tag that has only ever pointed at one commit. Published tags, pre-releases
included, are not moved or deleted from here on; a fix ships as the next number.

## v2.0.0-beta.1 (2026-09-29)

**Pre-release, pinned exactly to OCCTSwift 4.0.0-beta.4.** A consumer only gets this by naming it; the stable line stays at v1.8.0.

**`ShapeLoadResult`'s GD&T element types change (breaking).** OCCTSwift 4.0.0 replaces the untyped
`DimensionInfo`, `GeomToleranceInfo` and `DatumInfo` with the typed `Document.Dimension`,
`Document.GeomTolerance` and `Document.Datum` ([OCCTSwift#996](https://github.com/SecondMouseAU/OCCTSwift/issues/996)).
`ShapeLoadResult.dimensions`, `.geomTolerances` and `.datums`, and their initializer parameters, now use the
new types, so the major version moves. `Document.Dimension.value` is `Double?` and a range dimension reports
its bounds through `.bounds`, so code that read the old flat fields needs to switch on `bounds`.

**Dep bump:** `OCCTSwift from: "3.0.0"` to `exact: "4.0.0-beta.4"`. Exact, not `from:`, because `v4.0.0-kernel.N` tags are pre-releases of the same package that sort above every beta, so `from: "4.0.0-beta.4"` resolves to the newest kernel tag (main's source) rather than the beta. The other OCCTSwift 4.0.0 breaks
(`docs/SEMVER.md#v400`) have no call sites in this repo. Verified: `swift build --build-tests` clean and the
full suite passes against the real beta.4 checkout.

## v1.8.0 (2026-08-21)

**New public type: `DirectoryWatcher`.** Watches a file or directory for create/modify events
and invokes a caller-supplied closure, backed by kqueue. Closes [#42](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/42).

The agent-viewport selection bridge (`SecondMouseAU/ecosystem#53`) needs both an interactive
host and an MCP tool to notice a changed sidecar JSON file without polling on a fixed timer. The
only existing implementation of this technique in the ecosystem was `ScriptWatcher.swift`
(kqueue-based, macOS-only), living in `OCCTSwiftViewport`'s demo app rather than as a public
library component. `DirectoryWatcher` ports that proven approach into a standalone type with no
Viewport dependency, so `OCCTMCP`, `OCCTSwiftInteraction`, and (transitively) `OCCTSwiftUX` can
all depend on it without a new dependency edge.

Two behaviors go beyond a bare kqueue wrapper:

- Starting on a path that does not exist yet is not an error: the watcher falls back to
  watching the nearest existing ancestor directory, then switches to watching the target
  directly once it is created.
- When the watched path is a directory, dotfile entries (names starting with `.`) are ignored,
  so a write-to-hidden-temp-name-then-rename-into-place sequence (`.incoming-x.json` renamed to
  `x.json`) produces exactly one notification, for the final name.

macOS-only: kqueue is a Darwin primitive, and this package's platform floor also spans
iOS/visionOS/tvOS, so the whole file is gated `#if os(macOS)`. `Package.swift`'s platform floor
is unchanged; the type is simply absent on the other three platforms.

## v1.7.8 (2026-08-19)

**Repin OCCTSwift floor to 3.0.0.** OCCTSwift's v3.0.0 ([`docs/SEMVER.md#v300`](https://github.com/SecondMouseAU/OCCTSwift/blob/v3.0.0/docs/SEMVER.md#v300)) is a Rule 2 major on a much smaller surface than v2.0.0. OCCT itself does not move: the kernel stays at 8.0.1, rebuilt as `v3.0.0-kernel.1` to carry two patches the v2.0.0 asset was missing ([#905](https://github.com/SecondMouseAU/OCCTSwift/issues/905)/[#913](https://github.com/SecondMouseAU/OCCTSwift/issues/913)). Three breaks, all compile errors, audited against every call site here ([#38](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/38)):

- `Selector.SubShapeType.compsolid` renamed `.compSolid`, and `Shape.ShapeFilterType.RawValue` moving from `Int32` to `Int` as `ShapeFilterType` becomes a `ShapeType` typealias (both [#844](https://github.com/SecondMouseAU/OCCTSwift/issues/844)): zero hits in this repo.
- `Shape.bounds`/`size`/`center`, `Wire.bounds`, `Edge.bounds` and `Face.bounds`/`exactBounds` became Optional ([#943](https://github.com/SecondMouseAU/OCCTSwift/issues/943)), so a void bounding box stops fabricating `(0,0,0)-(0,0,0)`. This one bit, in the **test target only**: `DXFLoaderTests` (two sites) and `JWWLoaderTests` (one) read `shape.bounds` on a loaded compound. Each now unwraps through the `try #require` it already sat behind, deliberately not `?? .zero`, because a void bounding box has to fail the assertion rather than read as a zero-size drawing at the world origin.

Worth recording for the rest of the fanout: `swift build` alone reports this repin clean, because it does not compile test targets. The break only surfaces under `swift build --build-tests` or `swift test`.

`Sources/` never reads any of the six accessors, so the shipped library is unchanged: no public API or behaviour change here, and consumers need no migration.

## v1.7.7 — 2026-08-10

**Repin OCCTSwift floor to 2.0.0.** OCCTSwift's v2.0.0 ([`docs/SEMVER.md#v200`](https://github.com/SecondMouseAU/OCCTSwift/blob/main/docs/SEMVER.md#v200)) is a correctness major (Pass 1a/1b duplication+bug-fix audit, [#377](https://github.com/SecondMouseAU/OCCTSwift/issues/377)/[#669](https://github.com/SecondMouseAU/OCCTSwift/issues/669); OCCT absorbed to 8.0.1), 17 breaking API changes (12 compile errors, 5 silent value changes). Audited this package's call sites against the full break table, including the sub-shape-enumeration (#541/#568/#613/#502) and AAG (#642/#699) families a first-pass grep at issue-filing time hadn't covered: zero hits anywhere. `Sources/OCCTSwiftIO/ShapeLoader.swift`'s `subShapes(ofType: .solid)` was already `TopExp::MapShapes`-backed and deduplicated before this release, the exact convention #502 generalized elsewhere, not something that changed under it. Ecosystem-wide floor bump; no API or behaviour change here.

## v1.7.6 — 2026-07-30

**Repin OCCTSwift floor to 1.17.0.** Picks up Pass 1a of OCCTSwift's [#377/#380](https://github.com/SecondMouseAU/OCCTSwift/issues/377) duplication/bug-fix audit: nine duplicated continuity enums consolidated into two (source-compatible via deprecated-alias shims), several dedup cleanups, and edge-case bug fixes (arc-length failure sentinels, `Surface.normal` at singularities, `Curve2D.circle` at radius zero). One real API break — `Surface.drawMesh`/`evaluateGrid` now return a `SurfaceGrid` struct instead of `[[SIMD3<Double>]]` — is unused in this repo (grep-verified). Ecosystem-wide floor bump; no API or behaviour change here.

## v1.7.5 — 2026-07-20

**Migrate off deprecated `TopologyGraph` → `BRepGraph`.** OCCTSwift renamed its core graph class from `TopologyGraph` to `BRepGraph` in [OCCTSwift#335](https://github.com/SecondMouseAU/OCCTSwift/pull/335) (v1.15.0), keeping a deprecated `typealias TopologyGraph = BRepGraph` for source compatibility. Closes [#27](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/27).

`Sources/OCCTSwiftIO/MLExport.swift`'s `extension TopologyGraph { ... }` (the `exportForML()` / `exportJSON()` / `GraphExport` ML export layer) now reads `extension BRepGraph`, plus the matching test suite (`BRepGraphMLExportTests`) and docs. No public API or behaviour change: `TopologyGraph` remains callable (deprecated, with a compiler warning) since it names the same underlying type; this just stops OCCTSwiftIO's own source from routing through the deprecated name.

Also fixed a pre-existing doc bug in `docs/guides/cookbook/ml-export.md` and `docs/reference/GraphExport.md`: both called a `shape.topologyGraph()` convenience method that has never existed on `Shape` in OCCTSwift (the same bug was independently caught and fixed upstream in OCCTSwift's own docs the same day, commit `cf57630`). Examples now use the real, failable `BRepGraph(shape:)` initializer.

OCCTSwift dependency floor (`from: "1.12.9"`) already permits 1.15.0 as an open semver range — no `Package.swift` change needed. Verified building and testing against OCCTSwift 1.15.0 via a refreshed `Package.resolved`.

## v1.7.4 — 2026-07-20

**Repin OCCTSwift floor to 1.12.9.** OCCTSwift v1.12.8 added kernel patch 0006 (a `BRepGProp_EdgeTool` null-curve-on-surface guard, [OCCTSwift#318](https://github.com/SecondMouseAU/OCCTSwift/issues/318)) and v1.12.9 added patches 0007 through 0009 (free-bounds `lwire` reset, boolean-path BSpline O(1) periodic normalization, and STEP-writer oversized-string split; [OCCTSwift#323](https://github.com/SecondMouseAU/OCCTSwift/issues/323)), on top of the earlier fillet, free-bounds, and ShapeFix_Face patches. Ecosystem-wide floor bump; no API or behaviour change.

## v1.7.3 — 2026-07-19

**Repin OCCTSwift floor to 1.12.7.** OCCTSwift v1.12.7 carries OCCT kernel patch 0005: `ShapeFix_Face::FixPeriodicDegenerated` guards a null `Context()`, fixing the SIGSEGV in [OCCTSwift#317](https://github.com/SecondMouseAU/OCCTSwift/issues/317) (upstream [OCCT#1380](https://github.com/Open-Cascade-SAS/OCCT/pull/1380)), on top of the free-bounds (#310) and thread-safe-fillet (#298) patches. Ecosystem-wide floor bump so no consumer transitively resolves a pre-fix OCCTSwift. No API or behaviour change.

## v1.7.2 — 2026-07-19

**Repin OCCTSwift floor to 1.12.6.** OCCTSwift v1.12.6 carries OCCT kernel patch 0004 — `ShapeAnalysis_FreeBounds` no longer returns a null `owires` on empty input, fixing the uncatchable free-bounds SIGSEGV ([OCCTSwift#310](https://github.com/SecondMouseAU/OCCTSwift/issues/310), upstream [OCCT#1377](https://github.com/Open-Cascade-SAS/OCCT/pull/1377)) — on top of the thread-safe-fillet patch 0003 (#298). Ecosystem-wide floor bump so no consumer transitively resolves a pre-fix OCCTSwift. No API or behaviour change.

## v1.7.1 — 2026-07-18

**Repin OCCTSwift floor to 1.12.3.** OCCTSwift v1.12.3 fixes non-reentrant 3D fillet/chamfer statics in the OCCT kernel (carried patch 0003 — [OCCTSwift#298](https://github.com/SecondMouseAU/OCCTSwift/issues/298) / upstream [OCCT#1374](https://github.com/Open-Cascade-SAS/OCCT/pull/1374)): concurrent fillet builds no longer corrupt each other into wrong-but-plausible solids. Ecosystem-wide floor bump so no consumer of this package can transitively resolve a pre-fix OCCTSwift. No API or behaviour change here.

## v1.7.0 — 2026-07-18

**`ShapeLoader` splits a multibody file into one entry per body.** Closes [#21](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/21).

OCCTSwift v1.11.3 fixed a silent data-loss bug in the robust importers: before it, `loadSTLRobust`
(and `loadRobust` / `loadWithDiagnostics`) dropped every body after the first, so a 10-body file came
back as 1 solid ([OCCTSwift#302](https://github.com/SecondMouseAU/OCCTSwift/issues/302)). It now returns
a **compound of solids** for a multibody file, a plain **solid** for a single-body one.

`ShapeLoader`'s STL / OBJ / BREP / IGES paths wrapped whatever they got in a **single** `shapesWithColors`
entry, so post-fix they lumped a whole compound-of-solids into one entry — inconsistent with the STEP
path, which has always returned one entry per body via `Document.shapesWithColors()`. A consumer got N
bodies from a STEP assembly but 1 lumped body from the equivalent STL, collapsing per-body selection,
colour and metadata.

**Change:** these paths now return **one entry per body**. A `.solid` result stays a single entry; a
compound is split into its solids; a result with no solids (a raw-mesh STL that loaded as loose faces)
stays a single entry. No API change — same `shapesWithColors` shape, more entries.

Minimum OCCTSwift bumped to **1.11.3** (the split has nothing to split without the #302 fix).

## v1.6.0 — 2026-07-16

**`MeshIO.Mesh` carries PMX material groups.** Closes [#17](https://github.com/gsdali/OCCTSwiftIO/issues/17).

Previously `MeshIO`'s PMX adapter discarded SwiftPMX 1.1.0's `Mesh.submeshes` — the material section's
per-material index ranges — so a consumer had no way to isolate one part of a whole-model PMX (e.g. a
vehicle's carbody skin out of the full fused mesh) without bypassing `MeshIO` and consuming `SwiftPMX`
directly.

**New public API** (additive; existing consumers unaffected):

- `struct Submesh` — `indexOffset` / `indexCount` / `materialIndex`, one per source-file material.
- `Mesh.submeshes: [Submesh]` — empty for formats/files with no such grouping; populated for PMX.

**Dependencies:** `SwiftPMX` bumped `from: "1.0.0"` → `from: "1.1.0"` (the release that added
`Mesh.submeshes`).

Out of scope (noted, not requested): `SwiftX` (`.x`) has the same structural gap — it fuses every
`Mesh` block in a file into one buffer with no per-block grouping exposed — but no `.x` model in the
corpus needed a sub-part isolated yet, so `MeshIO`'s `.x` adapter is unchanged.

## v1.5.0 — 2026-06-26

**New format: DXF (AutoCAD Drawing Interchange Format)** — entity-level read (geometry + TEXT + layers), alongside the existing JWW path. Closes [#11](https://github.com/gsdali/OCCTSwiftIO/issues/11).

**Entity model (primary).** `import OCCTSwiftIO` now re-exports [SwiftDXF](https://github.com/SecondMouseAU/SwiftDXF), so the neutral `DXF.Drawing` / `DXF.Entity` model is in scope directly. `DXFLoader.readEntities(from:)` returns it. The model preserves what DXF actually carries — geometry (`LINE`/`CIRCLE`/`ARC`/`ELLIPSE`/`LWPOLYLINE`/`POLYLINE` with per-vertex bulge), `TEXT`/`MTEXT` (insertion point **and** string), **per-entity layer name**, and header essentials (`$INSUNITS`, `$EXTMIN`/`$EXTMAX`).

**OCCT `Shape` convenience.** `CADFileFormat.dxf` (extension `dxf`); `ShapeLoader` also builds a compound of OCCT edges in the Z=0 plane (lines/circles/arcs/ellipses/bulged-polylines → edges; points → vertices; text skipped) — same shape as the JWW path. No B-Rep solid; the entity model, not the `Shape`, is the source of truth for DXF.

**Reader.** Pure-Swift SwiftDXF (MIT), validated bit-exact against the MIT-licensed `ezdxf` reference reader — entity counts and every coordinate scalar — across an 11-file / ~62k-entity corpus.

## v1.0.0 — 2026-05-08

OCCTSwift dependency bumped to **`from: "1.0.1"`** (OCCT 8.0.0 GA pin). No public API changes in this package — pure dep bump to graduate alongside [OCCTSwift v1.0.0](https://github.com/gsdali/OCCTSwift/releases/tag/v1.0.0). SemVer-stable from this tag.

Closes [#3](https://github.com/gsdali/OCCTSwiftIO/issues/3).

## v0.2.0 — 2026-05-07

ML-export hoist from OCCTSwift per [OCCTSwiftIO#1](https://github.com/gsdali/OCCTSwiftIO/issues/1) (supersedes [OCCTSwift#71](https://github.com/gsdali/OCCTSwift/issues/71)). The consumption-side ML repacking layer added to OCCTSwift in v0.136.0 — pure batch / headless workflow, no Viewport — fits this package's charter, so it lives here now.

**New public API** (extension on `OCCTSwift.TopologyGraph`):

- `struct GraphExport` — flat vertex positions + per-edge boundary/manifold flags + COO-format face/edge/vertex incidence + face-to-face adjacency.
- `func exportForML() -> GraphExport` — build the export from a `TopologyGraph`.
- `func exportJSON() -> Data?` — JSON serialization for ML pipelines.

**What did not move** (and why):

- `FaceGridSample` / `sampleFaceUVGrid(faceIndex:uSamples:vSamples:)` stay in OCCTSwift. Their implementation calls `OCCTBRepGraphSampleFaceUVGrid` on `TopologyGraph.handle`, which is `internal` to the OCCTSwift module — lifting them would require widening kernel visibility, which the partial-lift decision on issue #1 rules out as out-of-scope.
- `sampleEdgeCurve(edgeIndex:count:)` similarly stays — same `handle` constraint.

**Breaking change for OCCTSwift consumers:** the `TopologyGraph.exportForML / exportJSON` symbols have been deleted from OCCTSwift (kernel release coordinated separately). Direct callers must now `import OCCTSwiftIO` in addition to `import OCCTSwift`. Symbol resolution otherwise unchanged. Known callers swept: `OCCTSwiftScripts/Sources/occtkit/Commands/GraphML.swift`, `OCCTSwiftScripts/Sources/GraphML/main.swift`.

**Dependencies:** `OCCTSwift` ≥ `0.171.0` (the kernel release that ships the matching deletion).

## v0.1.0 — 2026-05-06

Initial release. Spin-out of file-I/O concerns from [OCCTSwiftTools](https://github.com/gsdali/OCCTSwiftTools) per [OCCTSwiftTools#12](https://github.com/gsdali/OCCTSwiftTools/issues/12) so headless consumers (Scripts, PadCAM CLI, batch pipelines) don't drag in `OCCTSwiftViewport` transitively just to load a STEP file.

**Public API:**

- `enum ShapeLoader` — `load(from:format:progress:)`, `loadRobust(...)`, `loadFromManifest(at:)`. Returns `ShapeLoadResult { shapesWithColors, dimensions, geomTolerances, datums, manifest }`.
- `enum CADFileFormat` — `.step`, `.stl`, `.obj`, `.brep`, `.iges` (lifted from OCCTSwiftTools).
- `enum ExportManager` + `enum ExportFormat` — OBJ / PLY / STEP / BREP / glTF / GLB writers (lifted from OCCTSwiftTools).
- `struct CADBodyMetadata` — pure-data per-body picking metadata (face / edge / vertex indices). Produced by `OCCTSwiftTools.CADFileLoader.shapeToBodyAndMetadata`; lives here so the type itself doesn't carry a Viewport dep.
- `struct ScriptManifest` — Codable manifest format for the script harness (lifted from OCCTSwiftTools).
- `final class ImportProgressClosure` — closure-backed `OCCTSwift.ImportProgress` adapter (lifted from OCCTSwiftTools).

**What's not here:**

- `ViewportBody` production. That's `OCCTSwiftTools.CADFileLoader.shapeToBodyAndMetadata` — one floor up — and is the entire reason this package exists separately.
- `CADLoadResult { bodies: [ViewportBody], ... }`. Stays in OCCTSwiftTools where the Viewport dep already lives.

**Dependencies:**

- `OCCTSwift` ≥ `0.170.1`.

**Platform floor:** iOS 18 / macOS 15 / visionOS 1 / tvOS 18 — matches OCCTSwiftTools so consumers using both don't have to reconcile floors.

**Test invocation:** `OCCT_SERIAL=1 swift test --parallel --num-workers 1`. The env var + serial workers are required, not optional, due to a known NCollection container-overflow race in OCCT on arm64 macOS.
