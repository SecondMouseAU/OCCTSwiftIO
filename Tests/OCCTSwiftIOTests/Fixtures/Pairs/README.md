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
<solid>-<sheet>/<producer>.json   the part of the pair's manifest the test reads
```

A sheet named `first-std-plain` is the three standard views in first angle with no dimensions;
`oblique-plain` is two oblique views.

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

| Drawing | Lines | Circles | Arcs | Ellipses | Elliptical arcs | Splines |
| --- | --- | --- | --- | --- | --- | --- |
| `sphere-flat-bore-first-std-plain` | 38 | 5 | 6 | 0 | 9 | 0 |
| `elliptic-boss-first-std-plain` | 44 | 2 | 0 | 2 | 12 | 0 |
| `revolved-spline-first-std-plain` | 30 | 4 | 0 | 2 | 0 | 16 |
| `lofted-freeform-first-std-plain` | 34 | 2 | 4 | 0 | 0 | 18 |
| `cylinder-cross-hole-oblique-plain` | 28 | 2 | 0 | 0 | 12 | 12 |

The PDF's edges, as measured with OCCTSwiftPDF 0.4.0, the floor of this package:

| Pair | Lines | Circles | Arcs | Ellipses | Elliptical arcs | Splines |
| --- | --- | --- | --- | --- | --- | --- |
| `sphere-flat-bore` / `coregraphics` | 38 | 5 | 5 | 0 | 6 | 3 |
| `sphere-flat-bore` / `occtswift-0.01` | 62 | 5 | 5 | 0 | 6 | 1 |
| `elliptic-boss` / `coregraphics` | 44 | 2 | 2 | 2 | 8 | 2 |
| `elliptic-boss` / `occtswift-0.01` | 70 | 2 | 0 | 2 | 8 | 0 |
| `revolved-spline` / `coregraphics` | 30 | 8 | 31 | 2 | 3 | 44 |
| `revolved-spline` / `occtswift-0.01` | 732 | 7 | 1 | 2 | 1 | 3 |
| `lofted-freeform` / `coregraphics` | 34 | 3 | 10 | 0 | 3 | 17 |
| `lofted-freeform` / `occtswift-0.01` | 203 | 2 | 2 | 0 | 3 | 4 |
| `cylinder-cross-hole` / `cairo` | 28 | 2 | 20 | 0 | 8 | 21 |

The share of the DXF's length, by kind, that the PDF holds as the same curve within 0.05 mm (a
circle or an ellipse with the same centre and size, a spline as a spline), and in the last column
the share of all its curves that is a curve of any kind in the PDF and not chords. The test's
floors are two to three hundredths under these.

| Pair | Arcs | Elliptical arcs | Splines | Curves that stay curves |
| --- | --- | --- | --- | --- |
| `sphere-flat-bore` / `coregraphics` | 1.000 | 0.846 | | 1.000 |
| `sphere-flat-bore` / `occtswift-0.01` | 1.000 | 0.846 | | 0.993 |
| `elliptic-boss` / `coregraphics` | | 0.961 | | 1.000 |
| `elliptic-boss` / `occtswift-0.01` | | 0.961 | | 0.977 |
| `revolved-spline` / `coregraphics` | | | 0.394 | 1.000 |
| `revolved-spline` / `occtswift-0.01` | | | 0.156 | 0.683 |
| `lofted-freeform` / `coregraphics` | 0.995 | | 0.547 | 1.000 |
| `lofted-freeform` / `occtswift-0.01` | 0.584 | | 0.264 | 0.691 |
| `cylinder-cross-hole` / `cairo` | | 0.893 | 0.656 | 1.000 |

Lines, whole circles and whole ellipses are exact on every pair: each line of the DXF is a line,
and each whole circle or ellipse is one such edge with its centre within 0.0004 mm and its radius
or semi-axes within 0.02 %. Every edge of either drawing lies within 0.05 mm of an edge of the
other on every pair, so nothing is missing and nothing is added; what the shares measure is the
type.

A low spline share does not always mean chords. The DXF of `revolved-spline` holds the outlines of
its top view as splines, and they are circles: the PDF gives four more whole circles there than the
DXF has, at the same centre, and those count against the spline share. On `lofted-freeform` four
arcs of the DXF that make one circle of radius 22 are one whole circle in the PDF.

## What fails without the typed recovery

The floor is OCCTSwiftPDF 0.4.0 because of this suite. This is the record of what was measured
before it was raised. On OCCTSwiftPDF 0.3.0, which recovers circles and arcs only, 24 expectations
of the suite fail:
each of the eight whole ellipses is no ellipse edge, every elliptical arc share is 0, the spline
shares of the two chord pairs with splines are 0, the share of curves that stay curves falls to
0.82, 0.07, 0.44 and 0.23 on the four chord pairs, and the five Bezier pairs have 13, 26, 281, 94
and 116 B-spline edges, one for each Bezier curve, where the test allows 4, 3, 55, 21 and 26. The
whole circles hold on 0.3.0, which fitted them already. Read with `page.drawing()`, which recovers
nothing, all 28 whole circles fail as well.
