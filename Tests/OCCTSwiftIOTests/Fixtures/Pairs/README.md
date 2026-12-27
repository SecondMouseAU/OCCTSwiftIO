# Drawing pairs

Five drawings from a synthetic pair generator, each kept twice: as `drawing.dxf`, with typed
entities, and as the PDF of the same sheet. `SyntheticPairEdgeTests` reads both through
`DrawingLoader` and the shapes path and holds the PDF's edges to the DXF's. The solids are made up
for the generator (a sphere with a flat and a bore, an elliptical boss, a revolved spline profile,
a lofted shape, a cylinder with a cross hole), so no file here is a third party's drawing.

## Layout

```
<solid>-<sheet>/drawing.dxf       the drawing, A3, in millimetres on the sheet
<solid>-<sheet>/<producer>.pdf    the same sheet, written by that producer
<solid>-<sheet>/<producer>.json   part of the pair's manifest; the test reads pointsPerMillimetre
```

A sheet named `first-std-plain` is the three standard views in first angle with no dimensions;
`oblique-plain` is two oblique views.

## Before a file is put here

Each file is read first, and nothing in it may name a machine, a user, a folder or the
generator's repository. Three steps, to be repeated when a pair is regenerated:

- The `.json` is a cut of the generator's manifest: `dxf.countsByKind`, `pair`, `paper`,
  `schema`, and of `producer` only `curveRendering`, `id` and `pointsPerMillimetre` (its `tool`
  and `version` name the software of the machine that ran it). Keys sorted, two spaces, a newline
  at the end.
- A PDF from `coregraphics` says in `/Producer` which build of macOS wrote it. That string is
  overwritten with `Quartz PDFContext` and spaces to the same number of bytes, so that no offset
  of the file's cross-reference table moves. Its dates and its `/ID` are zeros as written.
- The DXF, each PDF as it is and each PDF's streams inflated are searched for a home folder, a
  user name and the generator's repository name, and extended attributes are removed.

| Producer | How it draws a curve of a view |
| --- | --- |
| `coregraphics` | Bezier curves (CoreGraphics' own arcs, an arc under an affine transform for an ellipse, one curve for each knot span of a spline) |
| `cairo` | Bezier curves, from an SVG |
| `occtswift-0.01` | chords within 0.01 mm of the curve; the two circles of the title block are Bezier curves |

## Registration

The manifest gives it: `sheet_mm = pdf_pt / producer.pointsPerMillimetre`, from the lower left of
the page, y up, no rotation. `coregraphics` and `cairo` write 72 / 25.4 points to the millimetre,
which is what `DrawingLoader` divides by, so their PDFs are on the DXF as read. `occtswift-0.01`
writes 2.8346, so its positions are multiplied by 1.000016 (`PairFixture.sheetScale`).

## What each DXF holds, and what the PDF gives

Edges of the compound, by OCCT's curve type; an arc is a circle edge that is not a whole turn. The
two whole circles every sheet has are the projection symbol of the title block.

`revolved-spline` and `lofted-freeform` were regenerated for
[#141](https://github.com/SecondMouseAU/OCCTSwiftIO/issues/141), DXF and both PDFs: the generator
had written the circles and circular arcs that the hidden-line projection returns as B-splines as
`SPLINE`, and now writes them as `CIRCLE` and `ARC`, and an ellipse the same way as `ELLIPSE`.
Before that the first held 4 circles and 16 splines, and the second 4 arcs, no elliptical arc and
18 splines. The other three drawings had no such curve and are the files they were.

| Drawing | Lines | Circles | Arcs | Ellipses | Elliptical arcs | Splines |
| --- | --- | --- | --- | --- | --- | --- |
| `sphere-flat-bore-first-std-plain` | 38 | 5 | 6 | 0 | 9 | 0 |
| `elliptic-boss-first-std-plain` | 44 | 2 | 0 | 2 | 12 | 0 |
| `revolved-spline-first-std-plain` | 30 | 8 | 0 | 2 | 0 | 12 |
| `lofted-freeform-first-std-plain` | 34 | 2 | 6 | 0 | 6 | 10 |
| `cylinder-cross-hole-oblique-plain` | 28 | 2 | 0 | 0 | 12 | 12 |

The PDF's edges, as measured with OCCTSwiftPDF 0.5.0 and again with 0.9.0 and 0.10.0,
which gave the same counts and the same shares to three places for all nine PDFs
(the lower least number of chords of 0.10.0 adds no arc to any of them; on 0.10.1, on 0.11.0, on 0.12.0, on 0.13.0, on 0.14.0, on 0.15.0, on 0.17.0, on 0.19.0, on 0.20.0 and on 0.22.0, the floor
now, the suite passes with no expectation changed, and the counts and shares were not printed
again; 0.4.0 gave the
same but for the two rows of `lofted-freeform`, which had 3 circles and 8 arcs, and 2 arcs):

| Pair | Lines | Circles | Arcs | Ellipses | Elliptical arcs | Splines |
| --- | --- | --- | --- | --- | --- | --- |
| `sphere-flat-bore` / `coregraphics` | 38 | 5 | 5 | 0 | 6 | 3 |
| `sphere-flat-bore` / `occtswift-0.01` | 62 | 5 | 5 | 0 | 6 | 1 |
| `elliptic-boss` / `coregraphics` | 44 | 2 | 2 | 2 | 8 | 2 |
| `elliptic-boss` / `occtswift-0.01` | 70 | 2 | 0 | 2 | 8 | 0 |
| `revolved-spline` / `coregraphics` | 30 | 8 | 31 | 2 | 3 | 43 |
| `revolved-spline` / `occtswift-0.01` | 730 | 8 | 0 | 2 | 1 | 3 |
| `lofted-freeform` / `coregraphics` | 34 | 2 | 10 | 0 | 3 | 16 |
| `lofted-freeform` / `occtswift-0.01` | 118 | 2 | 3 | 0 | 3 | 5 |
| `cylinder-cross-hole` / `cairo` | 28 | 2 | 20 | 0 | 8 | 21 |

The share of the DXF's length, by kind, that the PDF holds as the same curve within 0.05 mm (a
circle or an ellipse with the same centre and size, a spline as a spline), and in the last column
the share of all its curves that is a curve of any kind in the PDF and not chords. The test's
floors are under these by 0.01 where the share is 1.000 and by 0.02 to 0.035 elsewhere.

| Pair | Arcs | Elliptical arcs | Splines | Curves that stay curves |
| --- | --- | --- | --- | --- |
| `sphere-flat-bore` / `coregraphics` | 1.000 | 0.846 | | 1.000 |
| `sphere-flat-bore` / `occtswift-0.01` | 1.000 | 0.846 | | 0.993 |
| `elliptic-boss` / `coregraphics` | | 0.961 | | 1.000 |
| `elliptic-boss` / `occtswift-0.01` | | 0.961 | | 0.977 |
| `revolved-spline` / `coregraphics` | | | 0.634 | 1.000 |
| `revolved-spline` / `occtswift-0.01` | | | 0.250 | 0.683 |
| `lofted-freeform` / `coregraphics` | 0.996 | 0.754 | 0.804 | 1.000 |
| `lofted-freeform` / `occtswift-0.01` | 0.935 | 0.754 | 0.573 | 0.776 |
| `cylinder-cross-hole` / `cairo` | | 0.893 | 0.656 | 1.000 |

Lines, whole circles and whole ellipses are exact on every pair: each line of the DXF is a line,
and each whole circle or ellipse is one such edge with its centre within 0.0004 mm and its radius
or semi-axes within 0.02 %. The match is one to one: no edge of the PDF answers for two of the
DXF.

On every pair each edge of either drawing lies within 0.05 mm of an edge of the other at its two
ends and at 16 points between them, and the test asks that of every edge, both ways. So no edge is
missing or added, and none is cut short or run long by more than 0.05 mm; a difference between
two of those 18 places on one edge is not seen, and neither is an edge that lies wholly within
0.05 mm of other edges (one shorter than that, or one drawn over another): with the shortest edge
taken out of each PDF the test failed on four pairs, for an edge of 0.57 mm and more, and passed
on five. What the shares measure is the type.

No PDF draws something that is no edge or is built as a fit: the shapes path gives no
`.degenerate`, no `.notBuilt` and no `.fitted` warning for any file, and the test expects none. (Before #141 the chord PDF of `lofted-freeform`
repeated a point 19 times, and its 19 chords of no length were expected by number.)

No PDF has a whole circle or a whole ellipse its DXF has not: `extraCircles` is 0 for every pair,
and the test holds each pair to it. On `lofted-freeform` three arcs of the DXF make one circle of
radius 22 about (216.5, 142.5), and one of the three is on the DXF's `HIDDEN` layer, which the
page draws dashed (272.7 to 320.4 degrees). OCCTSwiftPDF 0.4.0 joined the three into one whole
circle, which the test allowed as one circle beyond the DXF's
([OCCTSwiftPDF#36](https://github.com/SecondMouseAU/OCCTSwiftPDF/issues/36)). 0.5.0 joins arcs of
one circle only where they are stroked alike, so the PDF from `coregraphics` gives two arcs
there: the two solid ones as one arc of 312.35 degrees, whose line type is `Continuous`, and the
dashed one of 47.66 degrees, whose line type is `PDF_3000_2000`. The PDF from `occtswift-0.01`
gives two arcs of that circle as well, a solid one from 0 to 272.74 degrees and the dashed one,
and has 3 arcs where it had 2 on 0.4.0 (which two those were was not measured). Should a PDF give a whole
circle beyond its DXF's again, the test asks of it that at least two arcs of the DXF lie on it
and that between them they cover the whole turn: the widest stretch of the circle they leave
bare, taken as the union of their spans about its centre, may be 0.01 degrees. No pair has such a
circle today, so `PairEdgesCoverTests` tests that measure on drawings made in the test.

The same DXF holds a second whole turn in three arcs, all on `VISIBLE`: a circle of radius 18
about (218.5, 138.5), cut at 0, 3.91 and 84.07 degrees. No PDF gives that one whole. The page
from `coregraphics` draws it as three solid strokes, and the read gives one arc of 356.09 degrees
(111.88 mm) and one spline of 1.23 mm for the stroke of 3.91 degrees: OCCTSwiftPDF joins
strokes only where each is an arc by itself, which a run of Bezier curves is from 10 degrees of
sweep, so the short stroke stays the one Bezier curve it was drawn as. From `occtswift-0.01` it
is one arc of the same sweep and two chords. Should a later OCCTSwiftPDF take the short stroke
into the join, this pair has one whole circle beyond its DXF's and `extraCircles` is 1, which
the cover check then holds to that circle.

(Before #141 there were eight such circles: the DXF of `revolved-spline` held the circles of its
top view as splines, so the PDFs gave four and three whole circles it did not have, and those
counted against its spline share.)

## What fails without the typed recovery

The floor was raised to OCCTSwiftPDF 0.4.0 because of this suite (it was 0.5.0 after that, for the line
types of a PDF's entities and for the join above, then 0.6.0, for dashed lines drawn as
strokes, then 0.7.0, for dashed circles and arcs drawn as strokes, 0.8.0, for the strokes of no length beside such dashes, 0.9.0, for whole dashed ellipses, 0.10.0, for arcs of seven chords, 0.10.1, for the longer arcs a run of seven had cut short, 0.11.0, for the report of dashes that are marked and given no shape, 0.12.0, for circles drawn as one closed stroke of chords, 0.13.0, for circles drawn as two half-circle strokes of chords, 0.14.0, for the question a whole turn of chords is asked, and is 0.15.0 now, for small circles of 7 to 14 chords as a driver cut them). This is the record of what was measured
before it was raised, on the fixtures as they were before #141 (28 whole circles in the nine
DXFs, where there are now 36); it was not measured again on the regenerated files. On
OCCTSwiftPDF 0.3.0, which recovers circles and arcs only, 24 expectations of the suite fail:
each of the eight whole ellipses is no ellipse edge, every elliptical arc share is 0, the spline
shares of the two chord pairs with splines are 0, the share of curves that stay curves falls to
0.82, 0.07, 0.44 and 0.23 on the four chord pairs, and the five Bezier pairs have 13, 26, 281, 94
and 116 B-spline edges, one for each Bezier curve, where the test allowed 4, 3, 55, 21 and 26. The
whole circles hold on 0.3.0, which fitted them already. Read with `page.drawing()`, which recovers
nothing, all 28 whole circles fail as well.

On the files as they are now, `page.drawing()` gives the five Bezier pairs 47, 36, 391, 123 and
178 B-spline edges, where `DrawingLoader` gives 3, 2, 43, 16 and 21 and the test allows 4, 3, 53,
20 and 26.
