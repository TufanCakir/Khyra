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
    struct Table: Sendable {
        let headers: [String]
        var rows: [[String]]
    }

    struct Result: Sendable {
        var tables: [Table] = []
        var message: String = ""
    }

    private final class Output {
        var tables: [Table] = []
        var rowCount = 0
        var remainingSteps = 2_000
        var characters = 0
        var truncated = false
        let deadline = ProcessInfo.processInfo.systemUptime + 2
    }

    static func run(_ source: String) -> String {
        let result = execute(source)
        return
            (result.tables.flatMap { table in
                table.rows.map { row in
                    zip(table.headers, row).map { $0 + " = " + $1 }.joined(
                        separator: "  |  "
                    )
                }
            } + [result.message]).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static func execute(_ source: String, german: Bool = false) -> Result {
        guard source.utf8.count <= 512_000, !source.utf8.contains(0) else {
            return Result(
                message: german
                    ? "SQL-Skript zu groß oder ungültig."
                    : "Invalid or oversized SQL script."
            )
        }
        var database: OpaquePointer?
        let status = sqlite3_open(":memory:", &database)
        defer { sqlite3_close(database) }
        guard status == SQLITE_OK, let database else {
            return Result(
                message: german
                    ? "Datenbank konnte nicht geöffnet werden."
                    : "Could not open database."
            )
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
                guard state.rowCount < 200, state.characters < 40_000 else {
                    state.truncated = true
                    return 1
                }
                var fields: [String] = []
                var headers: [String] = []
                for index in 0..<Int(count) {
                    let name = names[index].map { String(cString: $0) } ?? ""
                    let value =
                        values[index].map { String(cString: $0) } ?? "NULL"
                    headers.append(String(name.prefix(100)))
                    fields.append(String(value.prefix(500)))
                    state.characters +=
                        fields[index].count + headers[index].count
                }
                if state.tables.last?.headers != headers {
                    state.tables.append(Table(headers: headers, rows: []))
                }
                state.tables[state.tables.count - 1].rows.append(fields)
                state.rowCount += 1
                return 0
            },
            context,
            nil
        )
        var message = ""
        if output.truncated {
            message = german ? "Ausgabe gekürzt." : "Output truncated."
        } else if result != SQLITE_OK {
            let error = String(cString: sqlite3_errmsg(database))
            if german {
                switch error {
                case "interrupted":
                    message = "Abfrage wegen des Ausführungslimits gestoppt."
                case "not authorized":
                    message = "Dieser SQL-Befehl ist lokal gesperrt."
                default:
                    message = error.replacingOccurrences(
                        of: "no such table:",
                        with: "Tabelle nicht gefunden:"
                    )
                    .replacingOccurrences(
                        of: "no such column:",
                        with: "Spalte nicht gefunden:"
                    )
                    .replacingOccurrences(
                        of: "syntax error",
                        with: "Syntaxfehler"
                    )
                    .replacingOccurrences(of: "near ", with: "Bei ")
                }
            } else {
                message = error
            }
        } else if output.rowCount == 0 {
            let count = sqlite3_total_changes(database)
            message =
                german
                ? "Keine Ergebniszeilen · Änderungen: \(count)"
                : "No result rows · Changes: \(count)"
        }
        return Result(tables: output.tables, message: message)
    }
}
