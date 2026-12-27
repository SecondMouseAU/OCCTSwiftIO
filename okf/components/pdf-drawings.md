---
type: component
title: PDF drawings in DrawingLoader
resource: https://github.com/SecondMouseAU/OCCTSwiftIO/blob/main/Sources/OCCTSwiftIO/Drawing/DrawingLoader%2BPDF.swift
tags: [pdf, drawing, import]
description: How DrawingLoader reads a page of a vector PDF, what it refuses, and what to keep in mind when changing it.
timestamp: 2026-12-26
---

# PDF drawings

A PDF is one page, at the size of the sheet, and a scan is refused
([#83](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/83)). The rules a caller sees are in
`docs/reference/DrawingLoader.md`.

`DrawingLoader+PDF.swift` reads it with
[OCCTSwiftPDF](https://github.com/SecondMouseAU/OCCTSwiftPDF) (`from: "0.22.0"`; `@_exported`, so
`PDF.Error` can be named) and `page.fittedDrawing(_:).drawing` with its default fitting but for
`dashedLines` (below), which types
what it recognises: a circle or arc drawn as Bezier curves or short lines is a `.circle` or an
`.arc`, an ellipse or an elliptical arc is an `.ellipse`, a chain of smooth Bezier curves is one
`.spline` (0.3.0 gave one for each curve), and a flattened curve that no conic fits is one
`.spline` (0.3.0 gave its chords). Each such entity's identity locator ends in `:FITTED`, so a
`.spline` can be a recovered one too. What it does not recognise is `page.drawing()`'s: a single
Bezier curve is a `.spline` with no tag, and a real polyline stays lines. A point a subpath repeats (a `lineto` to where the pen
already is, where the subpath draws more) is no entity from 0.9.0, takes no piece number in
the identities and does not end a chain of curves or an ellipse; on 0.8.0 it was a `.line` of
no length, and the curves either side of it were two entities. A stroke of no length that is a
path of its own is still a `.line`. `DrawingLoaderPDFRepeatedPointTests` holds both, and fails
on 0.8.0. **An arc of chords has seven or more (0.10.0, which is why the floor was 0.10.0).**
`PDF.ArcFitting.minimumLineSegments` is 7 by default there, where it was 8, and `readPDF` does
not set it, so an arc a page draws as seven chords is an `.arc` and one arc edge of the shapes
path, where it was a polyline and seven straight edges; six chords are still a polyline.
**Where lines meet a curve or a recovered entity at a point the path writes twice, their
polyline has that vertex once (0.10.0)**, and a run left with two vertices is a `.line`; on
0.9.0 the polyline held the vertex twice, and the shapes path counted its piece of no length
in a `.degenerate` warning. A vertex written twice inside a polyline that is not fitted stays.
`DrawingLoaderPDFSevenChordArcTests` and `DrawingLoaderPDFJointVertexTests` hold these, and
six of their eight tests fail on 0.9.0. 0.10.0 adds no name this package calls and no source
here changed for it; the floor was raised because `from: "0.9.0"` took 0.10.0 on a fresh
resolve. No option was added for the least number of chords: it would be new API for an older
read, and a caller who needs eight reads the page with OCCTSwiftPDF. **A run of seven takes
no chord that a longer arc needs (0.10.1, which is why the floor was 0.10.1).** On 0.10.0, 27
arcs of 8 to 17 chords on three of upstream's paired sheets were a shorter arc of another
radius ([OCCTSwiftPDF#78](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/78)); 0.10.1
finds the arcs of eight chords or more first and a run of seven only in the chords none of
them took. `DrawingLoaderPDFLongerArcTests` holds two such strokes, which follow upstream's
own test, and both of its tests fail on 0.10.0. 0.10.1 adds no name this package calls and no
source here changed for it; the floor was raised because `from: "0.10.0"` took 0.10.1 on a
fresh resolve. **A circle drawn as one closed stroke of chords is one `.circle` (0.12.0,
which is why the floor was 0.12.0).** A stroke of chords alone that ends where it starts, on a
grid of 0.04 to 0.09 mm, is put whole to upstream's calibrated test, and is one circle where
it has 15 chords or more and three statistics of the whole turn pass; up to 0.11.0 such a
stroke was two or three arcs, one arc with a chord or two left over, or nothing but its
chords ([OCCTSwiftPDF#80](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/80)). Under
ten grid steps of radius the search could not read it whole at all, and above that it could
start at the wrong chord, so it is not small circles alone that change: upstream's new
circles have 15 to 224 chords and 4.5 to 71 grid steps of radius (0.38 to 6.0 mm). A
stroke the rule refuses is read as before, and `readPDF` sets no option for it (there is
none). `DrawingLoaderPDFClosedChordCircleTests` holds two circles of thirty chords and a small
rounded square whose read is pinned as it was; the strokes follow upstream's own tests, and the
circle tests fail on 0.11.0. 0.12.0 adds no name this package calls and no source here
changed for it but a comment; the floor was raised because `from: "0.11.0"` took 0.12.0 on a
fresh resolve. Upstream measured it on three sheets of one writer and one family of drawings
(64 new circles, of which 39 replace 69 arcs and 25 had no arc at all), and nothing was
measured here. **A circle drawn as two half-circle strokes of chords is one `.circle`
(0.13.0, which is why the floor was 0.13.0).** Each half is found a chord short and takes the
long chord at its end back in; up to 0.12.1 the join of the two asked the step ratio of
every chord and refused, so the circle was two arcs
([OCCTSwiftPDF#88](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/88)). From 0.13.0
the join asks first what it asked before, and where that fails asks the ratio of the chords
the arcs did not take in, where at least one took a chord in: a run 0.12.1 joined is still
joined. The join's other conditions are as they were and all must hold (upstream's
`ArcJoining`): strokes of one style (layer, colour and dash pattern), one arc ending where
the other starts with circles that agree, each within twice the fitting tolerance, one such
neighbour at that end and no more, and one circle that fits the whole run within the
tolerance, going one way and no further than once round, with no chord over the greatest
step. Two arcs of chords that pass all of it are one circle or one longer arc where they
were two; a red half and a black half stay two arcs. One entity stands where two did, so entity counts, later indices
and the `:FITTED` identities on those strokes change. `readPDF` sets no option for it (there
is none). `DrawingLoaderPDFHalfCircleTests` holds the two strokes of upstream's own test in
five orders and directions, and two negatives that pass on both versions: the same two moved
ten grid steps apart (no neighbours) and the same two with one stroked in red (two styles)
stay two arcs; its circle tests fail on 0.12.1. 0.13.0 adds no name this package calls (the rest of it is upstream's
scoring against a reference drawing, `PDF.compareArcs`, which this package does not call)
and no source here changed for it but a comment; the floor was raised because
`from: "0.12.0"` took 0.13.0 on a fresh resolve. Upstream measured it on 16 sheets of one
writer and one family of drawings (23 circles in place of 46 arcs, and one arc of 180
degrees in place of two of 89), and nothing was measured here. **A whole turn of chords is a
circle where its vertices are those of a circle a driver cut (0.14.0), and from 0.18.0 only
in chords of 3 grid steps or under: a turn in longer chords is a polygon, below.** The closed stroke above is asked one question where 0.12.0 and 0.13.0 asked
three statistics: whether some circle, stepped round by one angle, has a place within half a
grid step, in x and in y, of each vertex in turn. The statistics take the errors of rounding
as independent, and round a circle centred on a grid point or half a step from one they
repeat with the grid's symmetry, so a true circle was refused up to 4 times in 10 and read as
arcs of its pieces or as its chords
([OCCTSwiftPDF#94](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/94)); from 0.14.0 it
is one `.circle` where it was cut in equal steps (from 0.18.0, in chords of 3 grid steps or under). A run of chords that the test's older search finds going all the way round
is asked the same where its circle has 1.41 grid steps or more of circumference to a chord,
so fewer small closed ovals, and squares or hexagons with rounded corners, are read as a
`.circle`: upstream's oval of 8 by 7.6 grid steps in 25 chords at 7 of 40 placements where it
was at 33, the others being their chords or the arcs the read finds of their pieces
([OCCTSwiftPDF#89](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/89), which stays
open). It is not one way: in a probe here that was not kept, one placement of that oval of 40
tried was a polyline on 0.13.0 and is a `.circle` on 0.14.0. A small circle in such chords
that was not cut in equal steps, under ten grid steps of radius, is refused with the ovals,
since the question asks for one angle of step: where 0.13.0 read it as a `.circle`, 0.14.0
gives its chords or arcs (upstream's README). That is a known cost, reported upstream as
[OCCTSwiftPDF#105](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/105): in a probe
here that was not kept, of 480 hand-built true circles of 7 to 9 grid steps of radius in 22
to 28 chords of unequal steps, 242 were a `.circle` on 0.13.0 and 4 are on 0.14.0. One entity stands where several did, or the reverse, so entity counts, later indices
and the `:FITTED` identities on those strokes change. `readPDF` sets no option for it (there
is none). `DrawingLoaderPDFWholeTurnTests` holds three circles cut in equal steps that 0.13.0
refused (two centred on a grid point, one half a step from one) and an oval of 8 by 7.6 grid
steps in 25 chords at three placements; of the oval it asserts that no `.circle` is read,
that every vertex is within a step of what was read and that no edge is closed, and not how
the stroke is split. Its nine cases fail on 0.13.0. No test holds the oval where it is still
a `.circle`, nor the circle cut in unequal steps that is one no longer, since a later
upstream release may change either and the dependency is a `from:` range. The strokes
follow upstream's own tests. 0.14.0 adds no name this package calls and no source here changed for it but a
comment; the floor was raised because `from: "0.13.0"` took 0.14.0 on a fresh resolve.
Upstream measured it on hand-built strokes (true circles refused go from up to 39.75 per cent
to 0 of 9,600; the oval above is a `CIRCLE` at 7 of 40 placements where it was at 33) and on
its 326 paired sheets, where one entity differs from 0.13.0; nothing was measured here but
the cases of the tests. **A closed stroke of 7 to 14 chords is a circle where it is a turn a
driver cut (0.15.0).** Up to 0.14.0 a closed stroke was
asked the question above only where its mean step was 24 degrees or less, so a small circle
of fewer than 15 chords stayed a `.polyline`
([OCCTSwiftPDF#90](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/90)). The question cannot
tell a circle from a regular polygon, so a stroke of 7 to 14 chords is asked it only where
two marks of a driver's cut are present: its first vertex is written twice (`m P`, then
`l P` to the same point), and its chord on the fitted circle is 1.5 to 3 grid steps
(upstream's `gridMinimumChord` and `gridMaximumChord`, not set here). Where it then passes
the question it is one
`.circle` and one closed circular edge, so entity counts and the `:FITTED` identities
change on a drawing with such circles. `readPDF` sets no option for it (there is none).
`DrawingLoaderPDFFewChordCircleTests` holds six such strokes of 7 to 14 chords (upstream's
three as a driver cut them, and three cut here the same way from known circles), which
fail on 0.14.0, where each is a `.polyline`, and a negative that passes on both versions:
an octagon as a CAD draws it at
the size of a symbol (four tests, 17 cases). The page helper writes each vertex it is given and merges none, and
the suite asserts that the content begins `m` and then `l` to the same point. No test
holds a limit of upstream's, since a later release may change it and the dependency is a
`from:` range. 0.15.0 adds no name this package calls and no source here changed for it
but a comment; the floor was raised because `from: "0.14.0"` took 0.15.0 on a fresh
resolve. Upstream measured it on its 326 paired sheets (360 more circles on three sheets,
of 0.175 to 0.375 mm, each paired with a `CIRCLE` of the reference, and no fit gone or
changed) and on hand-built strokes; nothing was measured here but the cases of the tests.
Its limits: the doubled first vertex was found by looking for what set those 360 circles
apart from 15 strokes of one symbol, so the paired sheets do not test it independently
(one application, one driver, one family of sheets), and another driver may not write it,
its small circles then staying chords, which no test holds; a polygon, an oval or a
rounded square inside the band of chords that
carries the mark can be read as a `.circle` (a rounded square of 2.5 to 4 grid steps of half-side, an octagon of 2.6 grid steps of radius at 40 of 40
placements, an oval of 4.5 by 4.0 grid steps at 22 of 40); a regular polygon of 15 sides or
more on a coarse grid is read as a `.circle` with or without the mark where its sides are 3
grid steps or under, and was one in longer sides up to 0.17.1
([#108](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/108), below); circles of 3 to 6 chords
on the coarse grid and closed strokes of six chords on finer grids stay unread
([#107](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/107),
[#106](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/106)). **A closed stroke of Bezier
curves that the tolerances cut into arcs is asked whole (0.17.0).** Up to 0.16.0 a circle a writer drew as one closed stroke of curves was cut by
the tolerances in two cases ([OCCTSwiftPDF#98](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/98)).
A small circle rounded to a coarse grid could lie further from its circle than they allow:
upstream counts two arcs of two circles, and through `DrawingLoader` the symbol of the
tests, four grid steps in radius, was two `.arc`s and a `.spline`, the curve of one step
between them (three edges). A circle of any size whose stroke starts on a curve too short
to be an arc was one arc of 355 to 360 degrees and that curve as a `.spline` (two edges;
upstream's is 1.38 mm in radius). From 0.17.0 a subpath of curves only that ends on its
start point, of which the tolerances took arcs that are not a whole circle, is one
`.circle` and one closed circular edge where it passes upstream's test: every sample is
within the tolerance, or 3.5 times the noise of the file's coordinates where that is more,
of the fitted circle, the stroke goes once round without backing up, and (where the noise
is the wider of the two) its distance from the circle shows no second to sixth harmonic.
On a grid finer than 0.0099 mm at the default tolerances, or for a circle of more than
2,526 grid steps in radius, the harmonics are not asked and the tolerance alone decides, as
for any run of arc recovery: the rule is not one of small circles on coarse grids alone.
Entity kinds, counts and the `:FITTED` identities change on a drawing with such
circles. The rule is upstream's `PDF.ArcFitting.closedCurveCircles`, on by default, and
`readPDF` passes the default: `DrawingLoader.Options` has no switch for it, as for every
other rule that reads a circle, and a caller that needs the read of 0.16.0 calls OCCTSwiftPDF
itself with `closedCurveCircles: false`. The one fitting option here,
`recoversPDFDashedLines`, exists because `DrawingLoader` turns on what upstream leaves off;
this rule is on upstream. `DrawingLoaderPDFClosedCurveCircleTests` holds upstream's symbol, a
circle of four grid steps in six curves on a grid of 0.06 points, from two of its joints,
and its circle of 65 steps that starts on the short curve: each is one `.circle` within
half a step of the stroke's middle and radius, and one closed circular edge, where 0.15.0
gives two arcs and a spline, or one arc and a spline (those six cases fail on 0.15.0).
It also asserts that the page content is curves alone that end on the start point, that
OCCTSwiftPDF with `closedCurveCircles: false` reads the same page as arcs and no circle,
and negatives that pass on 0.15.0 too and that upstream's own tests assert are refused,
with these margins there. Two are near a circle and inside the bound of the noise (1.01
grid steps), and the harmonics refuse them: a square of ten grid steps with corners of
three, 0.543 of a step from its best circle (nearer than the symbol is to its own, 0.64),
at 99.6 where the limit is 23.21, and an obround of ten steps by thirteen, 0.79 of a step
from its own, at over five times the limit. An obround of eight by thirteen is outside the
bound of the noise, and the circle's stroke stopped a curve short of its start is not
closed and not asked (six tests, 14 cases). No test holds a limit of upstream's. 0.16.0 changed only upstream's scoring of a
read against a reference, which this package does not call. 0.17.0 adds no name the
library calls and no source here changed for it but a comment; the floor was raised because
`from: "0.15.0"` took 0.17.0 on a fresh resolve. Upstream measured it on its 326 paired
drawings (422 circles in place of 828 arcs on 13 sheets of one writer, Acrobat Distiller,
each on a circle of the reference and none doubling a circle the read already had; 406 of
the 422 are one small symbol on three sheets; the other 313 sheets read the same, row for
row) and on hand-built strokes; nothing was measured here but the cases of the tests and
the ten PDFs of `Fixtures`, none of which reads differently with the rule on or off. Its
limits: a closed shape of curves close to a circle can be read as a `.circle`, most of
all under 3 grid steps of half-width (6 across) on a coarse grid, and on a file of finer
numbers a rounded square that is within the tolerance of a circle all the way round is one
([#125](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/125), open: of 960 hand-built
strokes of each shape on a grid of 0.085 mm, rounded squares 1 on 0.16.0 and 280 on 0.17.0,
rounded hexagons 0 and 285, rounded triangles 0 and 65, obrounds 25 and 237, and an obround
of 4 by 5 grid steps that was read rightly as two arcs is a `CIRCLE`; none of these shapes
is on upstream's paired drawings); the level of the test of harmonics is nominal and errs
towards refusing, so it leaves 6 to 66 per cent of hand-built true circles of 6 to 32
curves the arcs they were; the evidence is one writer and, for 406 of the 422 circles, one
symbol; the radius read of that symbol is 9.6 per cent under the reference's, as the arcs
before it were ([#118](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/118), open). The
closed strokes of six chords of #106 are, by upstream's study for 0.17.0, hexagon symbols
round a circle the read already has and no circles left as chords; #106 is closed. **A whole circle that a
driver starts half a device unit along is a circle (0.19.0).** Acrobat PDFWriter 3.0J writes the `m` of a stroke as a whole number of device
units (0.24 point at 300 to the inch, 0.12 at 600) and draws a circle as four Bezier curves
that end on a half unit, so the stroke ends 0.042 or 0.021 mm from its start. Up to 0.18.1
the closing test (359 degrees, and ends within 0.02 mm) read that as an arc of 341 to 359.7
degrees ([OCCTSwiftPDF#138](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/138)), and
the shapes path built an open circular edge with that gap, which is the opposite of what
this route is for: a circle of the drawing that reaches OCCTSwift as a closed circular
edge. From 0.19.0 a fitted arc is one `.circle` and one closed circular edge where the page
shows a device grid (the start of every stroked subpath and the end of every `l` is a whole
number of one step, with at least 32 such positions), the arc is the whole of its subpath
and every segment of it a curve, its ends are within 0.51 of a step of each other as a
distance, and the sweep it lacks is no more than 1.1 times what that gap subtends on its
circle, nor than 20 degrees. The circle is at the arc's index with the arc's `:FITTED`
identity, centre and radius, so the kind and the counts by kind change, no entity is added
or removed, and the edge that was open is closed. A page that shows no grid reads as
before. The rule is upstream's `PDF.ArcFitting.gridGapCircles`, on by default, and `readPDF`
passes the default: `DrawingLoader.Options` has no switch for it, and a caller that needs
the read of 0.18.1 calls OCCTSwiftPDF itself with `gridGapCircles: false`.
`DrawingLoaderPDFGridGapCircleTests` (five tests, 13 cases) holds upstream's two strokes
of the driver, a circle in a box of 13 units of 0.24 point and one in a box of 9 units of
0.12 point, each on a page of twenty lines on that grid, read with
`recoversPDFDashedLines` on and off: each is one `.circle` within
0.002 mm of the middle and the half width of the stroke's box, and one closed circular
edge with an edge for each line and no other, where 0.17.0 gives an arc of 355.6 and of
353.6 degrees and an open edge whose ends are 0.0424 and 0.0212 mm apart (those eight cases
fail on 0.17.0). It also asserts that each stroke is one `m` on the grid and four curves
that end half a unit from it, and that a ring open by one whole unit, and by two, is an
`.arc` and an open edge (so on 0.17.0 too). No test reads a page that shows no grid, and
none names `gridGapCircles`: that the rule does nothing on such a page, and the 32
positions it asks for, are upstream's limits
([#144](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/144)), and a test of either,
even by equality with the read with the option off, would turn red on an upstream fix. Upstream measured the rule on its 326 paired drawings
(18,394 arcs on 82 sheets of the one driver become circles and nothing else changes; of
the 17,575 that are matched with the reference, 17,573 are on a reference `CIRCLE`) and on
hand-built rings; nothing was measured here but the cases of the tests and the ten PDFs of
`Fixtures`, none of which reads differently with the rule on or off. Its limits: one
driver and one family of sheets; a real ring open by half a grid step or less and by 20
degrees or less on a page with a grid reads as a `.circle`, and upstream found none on its
paired drawings; one stray pen position off the grid turns the rule off for that page, or
leaves a finer grid; the drawn radius on these sheets is 0.5 to 1.5 device units under the
reference's, because the driver dropped the fraction, so the file holds the smaller circle
([#140](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/140)). **The driver's circle
of one device unit is a circle (0.20.0).** The driver's
smallest circle is four Bezier curves in a box of one unit, at a radius of half a unit,
0.0423 mm at 300 to the inch and 0.0212 mm at 600, and the `m` it rounds to a whole unit is
a whole radius off the circle, at the corner of the box. Up to 0.19.0 the stroke as written
was no circle within the tolerances
([#139](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/139)): at 300 to the inch an
`.arc` of two of the curves (107.8 degrees at 0.0557 mm) and a `.spline` of the other two,
and on the shapes path an open circular edge and an open B-spline edge; at 600 one
`.spline` and one open B-spline edge whose ends are 0.0212 mm apart. From 0.20.0, on a page
that shows a device grid, a stroked subpath of four curves and nothing else whose start is
no more than 0.51 of a step from where its last curve ends is read from where it ends, and
is one `.circle` where the four curves then go once round and close and the box is a whole
number of steps across. The circle has the identity `p1:op<n>:0:FITTED`. At 300 to the inch
two entities become one, so the counts of `.arc` and `.spline` fall, later entities and
edges are at lower indices, and later pieces of the same painted path are numbered one
lower; at 600 the entity keeps its index and identity. The rule runs under the same
`gridGapCircles`, so `gridGapCircles: false`, through OCCTSwiftPDF, gives the read of
0.18.1 for both. **The radius is under upstream's `minimumRadius` (0.05 mm by default, not
set here)**, which this one rule sets aside while it is at its default, so a `FITTED`
circle of a PDF can be 0.0212 mm. **The shapes path makes a closed, valid edge of it.**
`DXFLoader.shapes(of:)` asks of a `CIRCLE` only that its radius is over zero and gives it
to `Shape.edgeFromCircle`: there is no least radius or length, and the fit tolerance and
the 1e-7 and 1e-6 limits of `DXFLoader+Curves.swift` are for ellipses and splines. Measured
on five such circles on each of two pages: each is one circular edge, closed, with one
vertex, valid by OCCT's checker as is the compound, of 0.13299 mm (600 to the inch) or
0.26598 mm (300) in length, with the radius by its curvature 0.0000007 or 0.0000014 mm
under half a unit; no `.degenerate`, `.notBuilt` or `.fitted` warning is raised; and two
circles three units apart are two edges. `DXFLoader.contourFaces(of:)` at its default
tolerances built a valid face of each (measured once, no test holds it).
`DrawingLoaderPDFGridStartCircleTests` (three tests, 9 cases) holds upstream's two strokes,
each with four copies moved by whole units on a page of twenty lines on its grid, read with
`recoversPDFDashedLines` on and off: each is one `.circle` with its radius within 0.0001 mm
of half a unit and its centre within 0.0001 mm of the middle of its box, and one closed,
valid circular edge of that length, radius and centre, in a valid compound with an edge for
each entity and no warning of the shapes path (those eight cases fail on 0.19.0), and a
control of the strokes passes on both. No test reads a stroke the rule refuses or a page
with no grid, and none names an option of upstream's. Upstream measured the rule on its 326
paired drawings (6,204 strokes on 41 of them become circles, 1,907 at 300 to the inch and
4,297 at 600, 6,128 of them on a `CIRCLE` of the paired drawing; no fit is gone and no
other changes) and on hand-built small shapes, which read as on 0.19.0; nothing was
measured here but the cases of the tests. Its limits: one driver and one family of sheets;
a real stroke of four quarter curves round a circle of whole grid steps whose `m` stands up
to half a step off its end is read as that circle; a circle of one unit with anything else
in its subpath, in more or fewer than four curves, or in a box of no whole number of steps
is left as it was, as is a stroke of which an arc is joined with a neighbour's and every
stroke on a page that shows no grid; and the radius is the file's, half a unit, where the
paired drawing has one to two units. **A circle in two half strokes that meet is a circle
(0.22.0, which is why the floor is 0.22.0).** Acrobat Distiller lays a page out on steps of
0.06 point and draws some circles as two strokes of half a turn each that meet exactly, one
of them with a `c` one step long at each end whose control points lie on the line of its
ends. Up to 0.21.0 the two strokes were joined into one arc that took in one of the two
pieces and not the other
([#148](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/148)). Measured here on 0.20.0
on upstream's four rings, of 0.55 to 1.33 mm in radius: a `.spline` of the one piece,
0.0212 mm from end to end, then an `.arc` of 357.8 to 359.1 degrees whose ends are 0.0211 to
0.0213 mm apart, and on the shapes path an edge of the piece (a straight edge of 0.0212 mm;
a B-spline edge 0.0387 mm long where the piece has a control point past its end) and an
open circular edge. From 0.22.0, on a page that shows a device grid, an arc of curves whose
subpaths close one ring in the file, short of the turn by a single straight `c` piece of at
most one grid step that joins its two ends, is one `.circle` with the centre and the radius
the arc had, and one closed circular edge with one vertex. Two entities become one: the
counts of `.arc` and `.spline` fall by one each, later entities and edges are at an index
one lower for each ring, the circle has the piece number the spline had
(`p1:op<n>:0:FITTED`, where the arc was `:1:FITTED`), and later pieces of the same painted
path are numbered one lower. The rule is upstream's `PDF.ArcFitting.bridgedCircles`, on by
default and not set here; `bridgedCircles = false`, through OCCTSwiftPDF, gives the read of
0.20.0 of these rings on every page upstream measured (its account, not run here), and does
not undo the grid that follows. **From 0.22.0 the grid of a Distiller page is
found, behind no option**
([#147](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/147)): its grid is half a
thousandth of a point off along y, so a file of three decimals has two remainders of the
step there, a thousandth apart, and up to 0.21.0 such a page showed no grid. Upstream
reports that no entity, fit or identity changed by that alone on the 2,426 pages it
measured. On a page it did not measure the two rules above, which ask for a grid, can now
read a `.circle`: measured once here on a hand-built page with such a grid, a stroke of
four curves that ends half a step from its start is an `.arc` of 353.6 degrees on 0.20.0
and a `.circle` on 0.22.0 (no test holds it; `gridGapCircles: false` gives the older read).
`DrawingLoaderPDFBridgedCircleTests` (three tests, 17 cases) holds four of upstream's rings
on four pages, two of them with a grid of that kind, read with `recoversPDFDashedLines` on
and off: each ring is one `.circle` with its radius and its centre within 0.01 mm of the
half width and the middle of its box, and one closed, valid circular edge, in a valid
compound with an edge for each entity and no warning of the shapes path (those sixteen
cases fail on 0.20.0), and a control of the strokes passes on both. No test reads a ring
the rule refuses or a page with no grid, and none names an option of upstream's. Upstream
measured the rule on its 326 paired drawings (19 fits on 7 of Distiller's sheets become
circles, each on a circle the paired drawing has as two arcs of 180 degrees; no other fit
changes); nothing was measured here but the cases of the tests and the one stroke above.
Its limits: one family of sheets and in effect one writer; a real flat of one grid step
drawn as a `c` curve between the arc's ends is read as part of the circle; a ring whose
piece is two steps or more, bends off the line of its ends or is a straight segment, a
notch or a spur of several pieces, a ring whose strokes do not meet in the file, one so
small that a step is over 20 degrees of it, and every ring on a page that shows no grid are
not taken by this rule (read as on 0.20.0 on every page upstream measured; on a page that
gains a grid the two older grid rules still read what they take, as above);
and a short flat drawn with a line inside a stroke of curves is taken into a circle by arc
recovery itself, as before
([#153](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/153)). **A whole turn of
chords longer than a driver cuts is a polygon (0.18.0).** A driver cuts a circle of any
size into chords of about two grid steps, and the sides of a polygon grow with its size.
From 0.18.0 a whole turn of chords on a coarse grid whose chord, on its fitted circle, is
over `gridMaximumChord` grid steps (an option that was there before, default 3, not set
here) is a polygon and stays its chords
([OCCTSwiftPDF#108](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/108)): one
`.polyline` and a straight edge for each side, where up to 0.17.1 it was one `.circle` and
one closed circular edge, so the kind, the `:FITTED` identity and the number of edges
change on such a stroke. The same test file holds a closed stroke of twenty chords of five
steps of a grid of 0.24 point, with the recovery of dashes on and off (a `.circle` of
1.350 mm on 0.17.0, where the two cases fail);
the circle in chords of about two steps that 0.18.0 must keep is
`DrawingLoaderPDFClosedChordCircleTests`'s, thirty chords of 1.97 steps, and is not tested
twice. A caller that needs the read of 0.17.1 calls OCCTSwiftPDF with
`gridMaximumChord: .infinity`. Its limits, upstream's: a polygon whose sides are 3 grid
steps or under is still a `.circle`; a true circle cut into equal chords of over 3 grid
steps is now a `.polyline`, since nothing in the stroke tells it from its polygon; on
finer grids and at full precision a polygon of 16 sides or more is still a circle by the
tolerances ([#130](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/130),
[#131](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/131)); and no real drawing of
upstream's has a polygon of 15 sides or more, so the refusal is shown on hand-built
strokes only. 0.17.1 and 0.18.1 changed only upstream's scoring, which this package does
not call. 0.19.0 adds no name the library calls and no source here changed for it but a
comment; the floor was raised because `from: "0.17.0"` took 0.19.0 on a fresh resolve. The
same holds for 0.20.0, which `from: "0.19.0"` took, and for 0.22.0, which
`from: "0.20.0"` took; 0.21.0 changed only upstream's scoring. No
test holds a limit of upstream's. Keep in
mind that the limits
left are open upstream and reach this package as they are: under 1.41 grid steps of
circumference to a chord the whole-turn question is not asked of a run of the search, so a
finely cut oval or rounded shape reads as on 0.13.0 (upstream's oval of 8 by 7.6 grid steps
in 36 chords is a `CIRCLE` at 31 of 40 placements;
[#89](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/89)), and in coarser chords it is
still a `CIRCLE` where its rounded vertices are those of a circle; every figure for ovals and
rounded squares is from hand-built strokes, since upstream's paired drawings hold no such
shape; how many real circles that were not cut in equal steps, under ten grid steps of
radius, the question refuses is not known; the cut in equal steps is read off three sheets of one writer;
the circles the tolerances find, of ten grid steps of radius and more, are not asked and read
large ovals as circles ([#102](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/102));
the limit on the step ratio of the join is
fragile near a chord of 2.4 grid steps
([#97](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/97)), a closed circle of 7 to 14
chords that does not carry a driver's marks stays unread (above; [#90](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/90) is closed), a hexagon
rounded to within 0.13 of a grid step of a circle passed the rule of 0.12.0, since the grid cannot
tell it from one (upstream's notes for 0.14.0 do not say whether it still does, and it was
not tried here), a quarter circle
of seven chords cut at equal angles and rounded to a grid can be read as the wrong circle
([#76](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/76)), and the search for arcs of
eight chords or more can rule out a longer run from a first eight that do not fit
([#74](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/74)). The recovery is partial
and its limits are OCCTSwiftPDF's (its 0.4.0 release notes, and the shares measured here in
`Fixtures/Pairs/README.md`): a short Bezier curve of an ellipse or a spline can pass for an arc, a
run can come back in several pieces, and a chord writer's curves are in part still chords. The
options are OCCTSwiftPDF's to change, not passed on from here, but for the one below.
Line types (OCCTSwiftPDF 0.5.0, which is why the floor was 0.5.0): the drawing comes with
`entityLineTypes`, index for index with `entities`, and `lineTypes` records, and
`DrawingLoader` passes both on as read. A solid stroke is `PDF.continuousLineType`
(`Continuous`), a dashed one the name `PDF.lineTypeName(ofDash:)` makes of its pattern (`PDF_`
and the lengths of one period in micrometres on the sheet, `PDF_1058_706`), and a text has none.
Nothing here names, maps or scales a line type; whether `PDF_1058_706` is a hidden line is the
caller's to decide. `DrawingLoaderPDFLineTypeTests` holds this on one `PDFFixture` page with a
solid and a dashed line and circle (`PDFFixture.dashed`), and fails when the dash is taken off
the page. **An edge does not carry it, and its source does**: for a PDF a caller passes
`result.drawing` to `DXFLoader.shapes(of:)`, whose result has `edgeSources`, the entity of each
edge in the order of the compound's edges, and asks the drawing for
`effectiveLineType(ofEntityAt:)`
([#143](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/143); `PDFEdgeSourceTests`).

**Dashed lines, circles, arcs and whole ellipses drawn as strokes are marked (lines since
OCCTSwiftPDF 0.6.0, circles and arcs since 0.7.0, the strokes of no length beside them since
0.8.0, and whole ellipses since 0.9.0, which is why the floor was 0.9.0).** `readPDF` passes `PDF.ArcFitting(dashedLines:)`: `.marked` when
`Options.recoversPDFDashedLines` is on, which is the default, and `.off` otherwise. It is the
one fitting option this package sets, and the one place it departs from OCCTSwiftPDF's own
default (off there, because of the false positives). `.marked` and not `.merged` by decision: a
marked read has the entities and identities of an unmarked one, so nothing that indexes
`entities` moves, and an entity is always something the file drew. `PDFRead.dashedLines` carries
`FittedDrawing.dashedLines` to `DrawingResult.recoveredDashedLines` as it is, and
`PDFRead.dashedArcs` carries `FittedDrawing.dashedArcs` to `DrawingResult.recoveredDashedArcs`
(#153): OCCTSwiftPDF reports a circle or an arc there and never among the lines.
`PDFRead.dashedEllipses` carries `FittedDrawing.dashedEllipses` to
`DrawingResult.recoveredDashedEllipses` the same way (0.9.0): a whole ellipse is there and in
neither of the other two. `PDFRead.dashedStrokes` carries `FittedDrawing.dashedStrokes` to
`DrawingResult.recoveredDashedStrokes` the same way (0.11.0): a run that was marked and given
no shape. One option governs all of them, by decision: OCCTSwiftPDF has one
mode for them (`DashRecovery.arcs` and `DashRecovery.ellipses` are on within it and are left at
their defaults, as `minimumEllipseDashes` is), it is one inference about the same writers, and
a second switch would give only an older read. The floor was raised, and not left to float, because
`from: "0.6.0"` took 0.7.0 on a fresh resolve: the strokes of an arc were then marked with no
entry in any list here. **A stroke of no length is part of the run it follows (0.8.0).** A
writer that draws its dashes one by one draws a move and a line to one point where a dash is cut
to nothing and where the dashed entity ends. OCCTSwiftPDF's `DashRecovery.zeroLengthStrokes` is
on within the mode and is left at its default, as `arcs` is, so such a stroke has the run's line
type and is in the `entities` range of the run's report; on 0.7.0 it ended the run and stayed
`Continuous` beside it. A report's `end` (for an arc `endDeg`, or `startDeg` where it was drawn clockwise) can then
lie on the point, past the last dash, its `strokes` can be more than its `dashes`, a name can have a `0` in it
(`PDF_2100_1100_0_1100`), and two dashes and a point one gap past them are a dashed line. A point
starts no run. 0.8.0 adds no name this package calls and no source here changed for it; the
floor was raised for the same reason as before, since `from: "0.7.0"` took 0.8.0 on a fresh
resolve. The entity is a `.line` whose two ends are one point, as it was, and
`DXFLoader.shapes(of:)` makes no edge of it and counts it in a `.degenerate` warning, with the
option on or off (`DrawingLoaderPDFDashedPointTests`). **A whole dashed ellipse is one report,
and its strokes stay strokes (0.9.0).** Dashes all the way round one ellipse have one line type
and one `PDF.DashedEllipse` (centre, major axis, semi-axes, and `spacing`, which says whether
the pattern was measured round the circle the ellipse is a squashed copy of or along the
strokes). Under `.marked` no `.ellipse` is put in `entities`, so `DXFLoader.shapes(of:)` makes
straight edges of the strokes (one for each chord) and no ellipse edge: the list is what says
which strokes are one ellipse. The pieces of such an ellipse that 0.8.0 reported as circular
arcs or lines are no longer in those lists. **A run that is refused as an arc is a report with
no shape (0.11.0, which is why the floor was 0.11.0).** A run that a circle fits within the
tolerance and an ellipse fits markedly better (an arc of a dashed ellipse, as a rule) is
refused as a `DashedArc`, and its strokes keep the dashed line type. From 0.9.0 to 0.10.1
nothing reported it, so for those strokes an inferred `PDF_` name could not be told from a
stated one in the result. 0.11.0 reports the run as one `PDF.DashedStrokes`
([OCCTSwiftPDF#72](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/72)): the range of its
entities, their identities, the line type, the `reason` (`.ellipseFitsBetter`, the one case
there is) and the circle that was refused, which its dashes and gap are measured along. It
has no curve, and nothing here gives it one: the list is carried as it is, and no edge,
warning or entity is made of an entry. So every entity whose line type the option changes is
in exactly one range of the four lists. `DrawingLoaderPDFDashedEllipseTests` holds all of
this, and the test `refusedArc` holds that rule on such a run, against a read with the option
off. 0.9.0 added `PDF.DashedEllipse` and `FittedDrawing.dashedEllipses`, and 0.11.0 adds
`PDF.DashedStrokes` and `FittedDrawing.dashedStrokes`, so this package does not compile on
0.10.1. Nothing here finds
a run, names a pattern or bounds one, and `PDF.DashRecovery`'s bounds are not exposed (a caller
who needs them reads the page with OCCTSwiftPDF). Keep in mind when changing it: the four lists
are the only thing in the result that tells an inferred `PDF_` name from a stated one, so do
not drop any, and a report OCCTSwiftPDF adds beside them has to be passed on in the same
release that takes it (the dashed ellipse was, in the release that took 0.9.0, and the runs
with no shape in the one that took 0.11.0); `PDF.DashedStrokes.Reason` is an enum that can
gain a case, and nothing here switches over it; an option
that exposed `.merged` would change entity counts and identities under a caller; and the limits
(315 strokes of 124 lines on a solid reference entity over 326 paired sheets, measured on
0.6.0; 87 of 2,230 circles and arcs matching no reference circle or arc, and every one of them
from one writer, on 0.7.0; 1,281 of 4,314 strokes of no length taken, 1,206 of them one
writer's, on 0.8.0; 56 ellipses from 837 strokes under `.merged`, all from one family of sheets
through one writer, on 0.9.0; no dashes of an arc of an ellipse or of a spline; bounds chosen
on one family of sheets) are OCCTSwiftPDF's measurements, stated in
`docs/reference/DrawingLoader.md` and not measured again here. `DrawingLoaderPDFDashedLineTests`
holds it on `PDFFixture` pages: a row of eight strokes is marked and listed, with the entities
and identities of a read with the option off; two strokes and eight with unequal gaps are not;
and the edges `DXFLoader.shapes(of:)` makes of the row name entities with the marked line type.
`DrawingLoaderPDFDashedArcTests` holds the circles and arcs the same way: a circle of twelve
polyline dashes is marked and listed with its centre and radius, and not among the lines, with
the entities and identities of a read with the option off; six dashes part of the way round
are an arc from the first to the last; three dashes are not taken and four are.
`DrawingLoaderPDFDashedEllipseTests` holds the ellipses: an ellipse of twelve polyline dashes
is marked with one name and listed once with its centre and axes, in neither other list, with
the entities and identities of a read with the option off; a dashed circle is still a circle
among the arcs; a line, a circle and an ellipse on one page are each in one list; six dashes
along the flat side of an ellipse are one entry of `recoveredDashedStrokes` and of no other
list, and with the option off are in none; and the
shapes path makes 62 straight edges of the page, 60 of them of the ellipse's strokes.
No file of `Fixtures/Pairs` has a line recovered, which the suite holds too, so
`SyntheticPairEdgeTests` is unchanged.
Page: `Options.pdfPage`, else the first whose `PDF.Page.kind` is not `.empty`, else the first with
an image, else page 1. `pdfPage: N` is one `PDF.read(contentsOf:pages: [N])`, which gives the page
and `pageCount` and interprets no other page (a number outside the file gives no page, so
`pageNotFound`). The search for a first page is `PDF.read(contentsOf:maximumPages:)` in doubling
steps (1, 2, 4), which interprets the first pages again each time. Refused (`LoadError.scannedPDF`):
`.raster`; `.mixed` with no entities but invisible text (an OCR layer); `.empty` with an image
(`isScan`, a `switch` with no default over `PDF.Kind`). `.raster` is images over at least a quarter
of the page with nothing drawn, or over at least half of it and under 200 painted segments, so it is
a heuristic that can refuse a small drawing over a background bitmap; do not override it here, that
is OCCTSwiftPDF's to change. A `.mixed` page always has an entity, so the `.mixed` branch of
`isScan` is for an OCR layer's text. Other `.mixed` pages warn `.mixedPage`. Millimetres on the
sheet, `insUnits` 4, **never scaled**: every PDF read warns `.scaleNotStated`, and
`recoversDimensions` is not run on one (OCCTSwiftPDF 0.3.0 has its own rebuild and scale inference,
`PDF.Page.recoveringDimensions(_:)`, which this package does not call). `source.version` is the
header's (`1.7`); `drawing.version` is the word `PDF`. Layers in the document's `/D /OFF`, or left
out of its `/ON` when it says `/BaseState /OFF` (0.3.0; 0.2.0 read `/OFF` alone), are set `isOff`
by name, from `PDF.Document.layersOff` as it is: each
group is a layer of its own, `0` is content in no group and no group is ever `0` (a group named `0`
is `0_2`), so nothing here decides which of two meanings a name has. What is not drawn comes from
`drawing.skipped` through the same warnings as a DXF's (`FILL`, `IMAGE`, `TEXT`, `PAGE BORDER`),
plus `SHADING` here, which the drawing does not count. The format sniff tests for `%PDF-` and a
digit **before** the DXF test, which a small PDF can pass; a header after byte 0 (within 1024) loses
to the DXF test unless the file is named `.pdf`.
`ShapeLoader` has no PDF. Test fixtures: `Fixtures/Drawing/bracket.pdf` with `bracket.dxf` (one
made-up part), and `Support/PDFFixture.swift`. `DrawingLoaderPDFEntityTests` holds the entities
themselves on one `PDFFixture` page: one `.ellipse` for an ellipse of four Bezier curves and ONE
`.spline` for a smooth path of three, by kind, count, place and the `:FITTED` tag
([#134](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/134)); it fails when the page is read
with `page.drawing()`.

`DXFLoader.shapes(of:)` does take the drawing `DrawingLoader` read from a PDF, and
`SyntheticPairEdgeTests` holds the edges that come out to the edges of the DXF of the same sheet:
nine pairs of five made-up drawings in `Fixtures/Pairs`, from two producers of Bezier curves and
one of chords, compared by OCCT's curve type and by centre, radius, semi-axes and place on the
sheet (`Support/PairEdge.swift`, `Support/PairFixture.swift`). What each pair holds, the
registration and the measured shares are in `Fixtures/Pairs/README.md`. Its floors are what
OCCTSwiftPDF 0.4.0's recovery of ellipses and of one spline for each smooth run reaches, which
is why the floor in `Package.swift` was 0.4.0 before it was 0.5.0 (on 0.3.0 the suite failed
with 24 issues): change a
floor of the suite only with a measurement, and write the new share in that README. The truth is
the DXF, so a fault in it reads as a fault of the PDF path: two of the drawings were regenerated
for [#141](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/141) because their DXF held
circles and circular arcs as `SPLINE`, which had shown as eight whole circles the PDFs had and
the DXFs had not and as low spline shares (0.16 to 0.66 over the pairs, now 0.25 to 0.80). One
such circle was left on OCCTSwiftPDF 0.4.0 (three arcs of the DXF that make one circle, one of
them a hidden arc the page draws dashed, which the read joined with the solid ones:
[OCCTSwiftPDF#36](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/36)). 0.5.0 joins arcs of
one circle only where they are stroked alike, so that circle is a solid arc and a dashed one,
and the suite allows no whole circle beyond a DXF's (`extraCircles` is 0 for every pair) and no
`.degenerate`, `.notBuilt` or `.fitted` warning for any file.

**The recovery is most of a read, and it is OCCTSwiftPDF's.** In a release build a read over 590
real PDFs uses 2.4 times the processor time on OCCTSwiftPDF 0.4.0 and 0.5.0 that it used on 0.3.0
(61 s against 26 s; 0.6.0, 0.7.0, 0.8.0, 0.9.0, 0.10.0, 0.10.1, 0.11.0, 0.12.0, 0.13.0, 0.14.0, 0.15.0, 0.17.0, 0.19.0, 0.20.0, 0.22.0 and the marking of dashed lines, circles, arcs and ellipses were not timed), and the step that types ellipses and splines is where the difference is
([#138](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/138); the files, the method and the
profile are in `docs/reference/DrawingLoader.md`, "What a read costs"). `DrawingLoader` passes no
fitting option for these recoveries, so nothing here can turn one of them off for a caller who
does not want it: making
the recovery cheaper is
[OCCTSwiftPDF#30](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/30), and an option here
would be new API. Time a change of OCCTSwiftPDF's floor on that corpus before taking it, and
compare processor time, not the wall clock, when the machine is doing anything else.
