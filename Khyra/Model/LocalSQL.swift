//
//  LocalSQL.swift
//  Khyra
//
//  Created by Tufan Cakir on 20.12.26.
//

import Foundation
import SQLite3

// A fresh database per run keeps editor scripts separate from saved projects.
nonisolated enum LocalSQL {
    private final class Output {
        var lines: [String] = []
        var remainingSteps = 2_000
        var characters = 0
        var truncated = false
        let deadline = ProcessInfo.processInfo.systemUptime + 2
    }

    static func run(_ source: String) -> String {
        guard source.utf8.count <= 512_000, !source.utf8.contains(0) else {
            return "SQLITE_TOOBIG"
        }
        var database: OpaquePointer?
        let status = sqlite3_open(":memory:", &database)
        defer { sqlite3_close(database) }
        guard status == SQLITE_OK, let database else {
            return "SQLITE_CANTOPEN"
        }
        sqlite3_limit(database, SQLITE_LIMIT_LENGTH, 1_000_000)
        sqlite3_limit(database, SQLITE_LIMIT_COLUMN, 100)
        sqlite3_limit(database, SQLITE_LIMIT_ATTACHED, 0)
        sqlite3_limit(database, SQLITE_LIMIT_EXPR_DEPTH, 100)
        sqlite3_limit(database, SQLITE_LIMIT_VDBE_OP, 100_000)
        sqlite3_exec(
            database,
            "PRAGMA temp_store=MEMORY; PRAGMA max_page_count=2048;",
            nil,
            nil,
            nil
        )
        sqlite3_set_authorizer(
            database,
            { _, action, _, function, _, _ in
                switch action {
                case SQLITE_ATTACH, SQLITE_DETACH, SQLITE_PRAGMA,
                    SQLITE_CREATE_VTABLE, SQLITE_DROP_VTABLE:
                    return SQLITE_DENY
                case SQLITE_FUNCTION:
                    if let function,
                        ["load_extension", "readfile", "writefile"].contains(
                            String(cString: function).lowercased()
                        )
                    {
                        return SQLITE_DENY
                    }
                    return SQLITE_OK
                default: return SQLITE_OK
                }
            },
            nil
        )
        let output = Output()
        let context = Unmanaged.passUnretained(output).toOpaque()
        sqlite3_progress_handler(
            database,
            1000,
            { raw in
                guard let raw else { return 1 }
                let state = Unmanaged<Output>.fromOpaque(raw)
                    .takeUnretainedValue()
                state.remainingSteps -= 1
                return state.remainingSteps <= 0
                    || ProcessInfo.processInfo.systemUptime > state.deadline
                    ? 1 : 0
            },
            context
        )
        let result = sqlite3_exec(
            database,
            source,
            { raw, count, values, names in
                guard let raw, let values, let names else { return 1 }
                let state = Unmanaged<Output>.fromOpaque(raw)
                    .takeUnretainedValue()
                guard state.lines.count < 200, state.characters < 40_000 else {
                    state.truncated = true
                    return 1
                }
                var fields: [String] = []
                for index in 0..<Int(count) {
                    let name = names[index].map { String(cString: $0) } ?? ""
                    let value =
                        values[index].map { String(cString: $0) } ?? "NULL"
                    fields.append("\(name.prefix(100)) = \(value.prefix(500))")
                }
                let row = fields.joined(separator: "  |  ")
                state.characters += row.count
                state.lines.append(row)
                return 0
            },
            context,
            nil
        )
        if output.truncated {
            output.lines.append("…")
        } else if result != SQLITE_OK {
            output.lines.append(String(cString: sqlite3_errmsg(database)))
        } else if output.lines.isEmpty {
            output.lines.append(
                "SQLite OK · changes = \(sqlite3_total_changes(database))"
            )
        }
        return output.lines.joined(separator: "\n")
    }
}
