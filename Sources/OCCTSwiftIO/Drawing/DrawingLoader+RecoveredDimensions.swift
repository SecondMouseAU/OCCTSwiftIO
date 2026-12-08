// DrawingLoader+RecoveredDimensions.swift
// OCCTSwiftIO
//
// Dimensions recovered from the loose pieces of a DXF or a DWG (#72): SwiftDXF's rebuilder run over
// the drawing that was read, and its results marked the way a JWW's rebuilt dimensions are, so the
// two routes agree. What the rebuilder finds is SwiftDXF's, and so is the role it gives each piece
// (SwiftDXF 0.7.0, #111); this file runs it and marks it, and works out nothing about dimensions
// itself.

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
                    identity: applied.identity(ofEntityAt: index), pieceIdentities: made.pieces,
                    pieceKinds: pieceKinds(of: made)))
        }

        var locations: [DXF.Identity: Int] = [:]
        for index in drawing.entities.indices {
            let identity = drawing.identity(ofEntityAt: index)
            if locations[identity] == nil { locations[identity] = index }
        }

        var unexplained: [DrawingResult.UnexplainedDimensionValue] = []
        var warnings: [DrawingWarning] = []
        // Where in `warnings` the one for a layer and reason is: further values are counted in it,
        // so that a title block of numbers is not a warning for each (#110).
        var counted: [String: [DXF.DimensionRebuild.Reason: Int]] = [:]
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
                            message: "the dimension value \(text) \(reason.explanation.one)"))
                    continue
                }
                unexplained.append(
                    DrawingResult.UnexplainedDimensionValue(text: text, position: at, layer: layer))
                if let first = counted[layer]?[reason] {
                    warnings[first].count += 1
                    warnings[first].message =
                        "\(warnings[first].count) dimension values on layer \(layer) "
                        + reason.explanation.several
                } else {
                    counted[layer, default: [:]][reason] = warnings.count
                    warnings.append(
                        DrawingWarning(
                            kind: .unexplainedDimensionValue, type: "TEXT", layer: layer,
                            message: "the dimension value \(text) on layer \(layer) at "
                                + "(\(number(at.x)), \(number(at.y))) \(reason.explanation.one)"))
                }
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

extension DrawingResult.RebuiltDimension.Piece.Kind {
    /// The kind of piece for the role SwiftDXF's rebuild gave the piece.
    ///
    /// The names are SwiftJWW's, with `endMark` as `arrowPoint`, and `circle` is new: a JWW's
    /// dimensions are linear only. The rules that choose a role are SwiftDXF's and are not
    /// SwiftJWW's, and nothing here decides one. Every role is named, with no default, so a role
    /// SwiftDXF adds stops this package compiling until it is placed here.
    init(_ role: DXF.Dimension.Rebuilt.Role) {
        switch role {
        case .valueText: self = .valueText
        case .valueTextCopy: self = .valueTextCopy
        case .dimensionLine: self = .dimensionLine
        case .extensionLine: self = .extensionLine
        case .endMark: self = .arrowPoint
        case .circle: self = .circle
        }
    }
}

extension DrawingLoader {
    /// The kind of each of `made.pieces`, in the same order, from the roles SwiftDXF gave them.
    ///
    /// Empty when `made` has no roles, as one made by hand without them has, and when it has not
    /// as many roles as pieces: the two arrays are index aligned only when the counts agree, and
    /// a piece is never given a role by guessing which one was meant. SwiftDXF's own rebuild
    /// always gives one for each.
    static func pieceKinds(
        of made: DXF.Dimension.Rebuilt
    ) -> [DrawingResult.RebuiltDimension.Piece.Kind] {
        guard made.roles.count == made.pieces.count else { return [] }
        return made.roles.map { DrawingResult.RebuiltDimension.Piece.Kind($0) }
    }
}

extension DXF.DimensionRebuild.Reason {
    /// What a warning says about one value that was not rebuilt, and about several, each as the
    /// end of a sentence.
    ///
    /// Every reason is named, with no default, so one SwiftDXF adds stops this package compiling
    /// until it is placed here.
    fileprivate var explanation: (one: String, several: String) {
        let why: (one: String, several: String)
        switch self {
        case .noMatch:
            why = (
                "is not explained by any dimension line, circle or arc at the stated distance",
                "are not explained by any dimension line, circle or arc at the distance each states"
            )
        case .noScale:
            // Given whenever no scale is accepted for the group, also when its values are many and
            // do not agree, some on other layers of it. So "too few values" is not said.
            why = (
                "is on a layer group for which no scale was inferred",
                "are on a layer group for which no scale was inferred"
            )
        case .angular:
            why = ("is an angle, which is not rebuilt", "are angles, which are not rebuilt")
        case .unit:
            why = (
                "is in a unit other than millimetres", "are in units other than millimetres"
            )
        case .severalNumbers:
            why = ("states more than one number", "each state more than one number")
        case .unreadable:
            why = (
                "is a number written in a way that is not read",
                "are numbers written in a way that is not read"
            )
        }
        return (why.one + ", so it is kept as text", why.several + ", so they are kept as text")
    }
}
