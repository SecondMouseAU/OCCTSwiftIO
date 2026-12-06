// DrawingLoader+Skipped.swift
// OCCTSwiftIO
//
// What a reader left out, as warnings: entities of a type with no entity form, and what SwiftDWG
// could not read.

import Foundation
import SwiftDWG
import SwiftDXF

extension DrawingLoader {

    static let emptyDrawingMessage = "the drawing has no entities"

    /// What a type name in `skipped`, `skippedByLayer` or `paperSpace` stands for, as a warning
    /// names it.
    ///
    /// SwiftDWG writes what it left out under names of its own, which `DWG.SkippedKind` makes and
    /// takes apart, so nothing here knows a prefix or a table name. The switch has no default on
    /// purpose: a case SwiftDWG adds stops this package compiling until it is placed.
    enum SkippedName {
        /// An entity of this DXF type that the drawing model has no entity form for, or that the
        /// reader does not decode: a `VIEWPORT` is `NOT_DECODED_VIEWPORT` in a DWG's `skipped`.
        case entity(type: String)
        /// Something the reader found in the file and could not read: damage.
        case unreadable(type: String, subject: String)

        init(_ name: String) {
            switch DWG.SkippedKind(typeName: name) {
            case nil:
                self = .entity(type: name)
            case .notDecoded(let type)?:
                self = .entity(type: type)
            case .unreadable(let type)?:
                self = .unreadable(type: type, subject: "\(type) entities")
            case .unreadableObject?:
                self = .unreadable(type: "OBJECT", subject: "objects")
            case .unreadableTableRecord(let table)?:
                self = .unreadable(
                    type: table.rawValue, subject: "\(table.rawValue) table records")
            }
        }
    }

    /// Entities of a type with no entity form, by type and layer.
    ///
    /// A DWG's are on the layer SwiftDWG read from them. SwiftDXF counts one whose layer could not
    /// be read on layer `0`, so `0` is also what an entity with no known layer is counted on.
    static func skippedWarnings(for drawing: DXF.Drawing) -> [DrawingWarning] {
        var counts: [String: [String: Int]] = [:]
        for (name, byLayer) in drawing.skippedByLayer {
            guard case .entity(let type) = SkippedName(name) else { continue }
            for (layer, count) in byLayer { counts[type, default: [:]][layer, default: 0] += count }
        }
        var out: [DrawingWarning] = []
        for type in counts.keys.sorted() {
            for (layer, count) in (counts[type] ?? [:]).sorted(by: { $0.key < $1.key }) {
                out.append(
                    DrawingWarning(
                        kind: .skippedEntities, type: type, layer: layer, count: count,
                        message: "\(count) \(type) entities on layer \(layer) were not read"))
            }
        }
        return out
    }

    /// Entities flagged as paper space, by type, as warnings.
    ///
    /// What could not be read is `.unreadable` and not counted here.
    static func paperSpaceWarnings(for drawing: DXF.Drawing) -> [DrawingWarning] {
        var counts: [String: Int] = [:]
        for (name, count) in drawing.paperSpace {
            guard case .entity(let type) = SkippedName(name) else { continue }
            counts[type, default: 0] += count
        }
        return counts.sorted { $0.key < $1.key }.map { type, count in
            DrawingWarning(
                kind: .paperSpaceEntities, type: type, count: count,
                message: "\(count) \(type) entities are in paper space")
        }
    }

    /// What the reader found in the file and could not read, one warning per type.
    ///
    /// The rules for what is counted are in `docs/reference/DrawingLoader.md`.
    static func unreadableWarnings(
        for drawing: DXF.Drawing, expandedBlocks: Bool, leftOutPaperSpace: Bool = false
    ) -> [DrawingWarning] {
        struct Tally {
            var subject: String
            var drawn = 0
            var inBlocks = 0
        }
        var tallies: [String: Tally] = [:]
        func add(_ name: String, _ count: Int, inBlocks: Bool = false) {
            guard case .unreadable(let type, let subject) = SkippedName(name) else { return }
            var tally = tallies[type] ?? Tally(subject: subject)
            if inBlocks { tally.inBlocks += count } else { tally.drawn += count }
            tallies[type] = tally
        }

        for (name, byLayer) in drawing.skippedByLayer {
            add(name, byLayer.values.reduce(0, +))
        }
        if leftOutPaperSpace {
            // Left out before they were counted as skipped, but still tallied as paper space.
            for (name, count) in drawing.paperSpace { add(name, count) }
        }
        if !expandedBlocks {
            for block in drawing.blocks {
                for (name, byLayer) in block.skippedByLayer {
                    add(name, byLayer.values.reduce(0, +), inBlocks: true)
                }
            }
        }
        return tallies.sorted { $0.key < $1.key }.map { type, tally in
            let count = tally.drawn + tally.inBlocks
            return DrawingWarning(
                kind: .unreadable, type: type, count: count,
                message: "\(tally.subject): \(count) could not be read"
                    + (tally.inBlocks > 0 ? " (\(tally.inBlocks) in block definitions)" : ""))
        }
    }
}
