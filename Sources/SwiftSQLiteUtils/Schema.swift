// SwiftSQLiteUtils — Schema introspection types.

import Foundation

/// Information about a database column.
public struct ColumnInfo: Sendable, CustomStringConvertible {
  public let id: Int
  public let name: String
  public let type: String
  public let notNull: Bool
  public let defaultValue: String?
  public let primaryKey: Bool

  public var description: String {
    var parts = ["\(name) \(type)"]
    if primaryKey { parts.append("PRIMARY KEY") }
    if notNull { parts.append("NOT NULL") }
    if let dv = defaultValue { parts.append("DEFAULT \(dv)") }
    return parts.joined(separator: " ")
  }
}

/// Information about a database index.
public struct IndexInfo: Sendable, CustomStringConvertible {
  public let name: String
  public let unique: Bool
  public let origin: String

  public var description: String {
    let uniqueStr = unique ? "UNIQUE " : ""
    return "\(uniqueStr)INDEX \(name) (\(origin))"
  }
}

// MARK: - Schema diffing

extension Database {
  /// Get a human-readable schema description for a table.
  public func schema(of table: String) throws -> String {
    let cols = try columns(of: table)
    let idxs = try indexes(of: table)
    var lines = ["TABLE \(table):"]
    for col in cols {
      lines.append("  \(col)")
    }
    if !idxs.isEmpty {
      lines.append("  INDEXES:")
      for idx in idxs {
        lines.append("    \(idx)")
      }
    }
    return lines.joined(separator: "\n")
  }

  /// Get the full database schema as a human-readable string.
  public func fullSchema() throws -> String {
    let tables = try tableNames()
    return try tables.map { try schema(of: $0) }.joined(separator: "\n\n")
  }

  /// Add a column to an existing table.
  public func addColumn(
    to table: String,
    name: String,
    type: String,
    defaultValue: String? = nil
  ) throws {
    var sql = "ALTER TABLE \(quotedIdentifier(table)) ADD COLUMN \(quotedIdentifier(name)) \(type)"
    if let dv = defaultValue {
      sql += " DEFAULT \(dv)"
    }
    try executeRaw(sql)
  }

  /// Rename a table.
  public func renameTable(_ oldName: String, to newName: String) throws {
    try executeRaw(
      "ALTER TABLE \(quotedIdentifier(oldName)) RENAME TO \(quotedIdentifier(newName))")
  }
}
