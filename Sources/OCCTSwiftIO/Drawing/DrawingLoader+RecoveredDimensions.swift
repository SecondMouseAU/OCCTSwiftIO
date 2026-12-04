// DrawingLoader+RecoveredDimensions.swift
// OCCTSwiftIO
//
// Dimensions recovered from the loose pieces of a DXF or a DWG (#72): SwiftDXF's rebuilder run over
// the drawing that was read, and its results marked the way a JWW's rebuilt dimensions are, so the
// two routes agree. What the rebuilder finds is SwiftDXF's; this file runs it and marks it, and
// works out nothing about dimensions itself.

import Foundation

extension DrawingLoader {

    /// What recovering dimensions from a DXF or a DWG gives.
    struct DimensionRecovery {
        /// The drawing with the recovered dimensions added after its entities.
        var drawing: DXF.Drawing
        var rebuiltDimensions: [DrawingResult.RebuiltDimension]
        var unexplainedDimensionValues: [DrawingResult.UnexplainedDimensionValue]
        var inferredScales: [DXF.DimensionRebuild.ScaleEstimate]
        var inferredScale: Double?
        var warnings: [DrawingWarning]
    }

    /// Run SwiftDXF's `rebuildingDimensions` over `drawing` and mark what it gives.
    ///
    /// The drawing's lengths are not multiplied by any scale it infers: the scale is offered in
    /// `inferredScales` and the caller decides. `numbers` is how the drawing writes numbers, which
    /// SwiftDXF takes to read a comma (`nil` lets the geometry choose).
    static func recoverDimensions(
        in drawing: DXF.Drawing, numbers: DXF.DimensionText.NumberConvention?
    ) -> DimensionRecovery {
        let rebuild = drawing.rebuildingDimensions(.init(numbers: numbers))
        let applied = rebuild.applied(to: drawing)

        // `applied` adds the dimensions after the entities that were read, each marked with what
        // it was built from; a dimension the file stores has no such mark.
        var rebuilt: [DrawingResult.RebuiltDimension] = []
        for index in drawing.entities.count..<applied.entities.count {
            guard case .dimension(let dimension) = applied.entities[index],
                let made = dimension.rebuilt
            else { continue }
            rebuilt.append(
                DrawingResult.RebuiltDimension(
                    identity: applied.identity(ofEntityAt: index), pieceIdentities: made.pieces))
        }

        var locations: [DXF.Identity: Int] = [:]
        for index in drawing.entities.indices {
            let identity = drawing.identity(ofEntityAt: index)
            if locations[identity] == nil { locations[identity] = index }
        }

        var unexplained: [DrawingResult.UnexplainedDimensionValue] = []
        var warnings: [DrawingWarning] = []
        var disagree = false
        for warning in rebuild.warnings {
            switch warning {
            case .valueNotExplained(let text, let identity, let reason):
                guard let index = locations[identity],
                    case .text(let at, _, _, _, let layer, _) = drawing.entities[index]
                else {
                    // SwiftDXF names a text of this drawing, so this is not reached; the warning
                    // is kept, with no layer since none is known, so that none is ever lost.
                    warnings.append(
                        DrawingWarning(
                            kind: .unexplainedDimensionValue, type: "TEXT",
                            message: "the dimension value \(text) \(reason.explanation)"))
                    continue
                }
                unexplained.append(
                    DrawingResult.UnexplainedDimensionValue(text: text, position: at, layer: layer))
                warnings.append(
                    DrawingWarning(
                        kind: .unexplainedDimensionValue, type: "TEXT", layer: layer,
                        message: "the dimension value \(text) on layer \(layer) at "
                            + "(\(number(at.x)), \(number(at.y))) \(reason.explanation)"))
            case .scalesDisagree(let scales):
                disagree = true
                let described = scales.map { "1:\(number($0.scale)) for group \($0.group)" }
                warnings.append(
                    DrawingWarning(
                        kind: .mixedScales, count: Set(scales.map(\.scale)).count,
                        message: "the layer groups disagree on the scale ("
                            + described.joined(separator: ", ") + "); the drawing was not "
                            + "scaled and no scale was averaged"))
            case .symbolDisagrees(_, let identity, _):
                let layer = locations[identity].flatMap { index -> String? in
                    if case .text(_, _, _, _, let layer, _) = drawing.entities[index] {
                        return layer
                    }
                    return nil
                }
                warnings.append(
                    DrawingWarning(
                        kind: .dimensionSymbolDisagrees, type: "TEXT", layer: layer,
                        message: layer.map { "on layer \($0): " + warning.description }
                            ?? warning.description))
            }
        }

        // The groups agree, so one scale is offered, unless SwiftDXF found them to disagree: the
        // group with the most supporting values, the first of equals (strictly more replaces).
        var best: DXF.DimensionRebuild.ScaleEstimate?
        for estimate in rebuild.scales where estimate.supporting > (best?.supporting ?? -1) {
            best = estimate
        }
        return DimensionRecovery(
            drawing: applied, rebuiltDimensions: rebuilt,
            unexplainedDimensionValues: unexplained, inferredScales: rebuild.scales,
            inferredScale: disagree ? nil : best?.scale, warnings: warnings)
    }
}

extension DXF.DimensionRebuild.Reason {
    /// What a warning says about a value that was not rebuilt, as the end of a sentence.
    ///
    /// Every reason is named, with no default, so one SwiftDXF adds stops this package compiling
    /// until it is placed here.
    fileprivate var explanation: String {
        switch self {
        case .noMatch:
            return "is not explained by any dimension line, circle or arc at the stated distance, "
                + "so it is kept as text"
        case .noScale:
            return "is on a layer group with too few values to infer a scale from, so it is kept "
                + "as text"
        case .angular: return "is an angle, which is not rebuilt, so it is kept as text"
        case .unit: return "is in a unit other than millimetres, so it is kept as text"
        case .severalNumbers: return "states more than one number, so it is kept as text"
        case .unreadable:
            return "is a number written in a way that is not read, so it is kept as text"
        }
    }
}
