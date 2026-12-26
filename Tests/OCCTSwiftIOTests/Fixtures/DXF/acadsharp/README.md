# A fit-point spline with end tangents, and AutoCAD's curve for it

`fit-spline-434.dxf` holds one spline twice, cut by hand from the sample drawings of
[ACadSharp](https://github.com/DomCR/ACadSharp) (`samples/sample_AC1027.dwg` and AutoCAD's DXF of
the same drawing, `samples/sample_AC1027_ascii.dxf`), entity handle `434`:

| Layer | Handle | What it is |
|---|---|---|
| `FIT` | `434` | the spline as the DWG stores it: two fit points, the start and end tangents (groups 12 and 13) and uniform knots (group 70 is 1160: 1024, 128 and 8) |
| `AUTOCAD` | `434A` | the same spline as AutoCAD's DXF writes it: four control points and the knots 0 and 1, four times each |

The fit points and tangents are the values SwiftDWG reads from the DWG (AutoCAD's DXF of this
spline writes no fit points and no tangents). The control points and knots are AutoCAD's own
digits. The handle `434A`, the two layer names and the header were written for this file: it
declares millimetres (`$INSUNITS` 4) so that the numbers are read as written, where the sample
declares inches.

`ShapeFitTangentTests` holds the edge built from layer `FIT` to the curve of layer `AUTOCAD`
(#137).

## Origin and licence

ACadSharp is under the MIT licence: see `LICENSE-MIT` here. The rest of this repository is
LGPL-2.1. Nothing here comes from another source.
