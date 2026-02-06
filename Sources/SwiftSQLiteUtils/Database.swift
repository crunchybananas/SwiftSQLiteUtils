// SwiftSQLiteUtils — Core database class.

import Foundation
import SQLite3

/// Errors thrown by database operations.
public enum DatabaseError: Error, LocalizedError, Sendable {
  case connectionFailed(String)
  case queryFailed(String)
  case prepareFailed(String)
  case tableNotFound(String)
  case encodingFailed(String)
  case decodingFailed(String)

  public var errorDescription: String? {
    switch self {
    case .connectionFailed(let msg): return "Connection failed: \(msg)"
    case .queryFailed(let msg): return "Query failed: \(msg)"
    case .prepareFailed(let msg): return "Prepare failed: \(msg)"
    case .tableNotFound(let name): return "Table not found: \(name)"
    case .encodingFailed(let msg): return "Encoding failed: \(msg)"
    case .decodingFailed(let msg): return "Decoding failed: \(msg)"
    }
  }
}

/// An ergonomic SQLite database wrapper.
///
/// ```swift
/// let db = try Database(path: "myapp.db")
/// let rows = try db.execute("SELECT * FROM users")
/// ```
public final class Database: @unchecked Sendable {
  private var db: OpaquePointer?
  private let path: String

  /// The file path of the database (`:memory:` for in-memory databases).
  public var filePath: String { path }

  // MARK: - Lifecycle

  /// Open or create a database at the given file path.
  /// Pass no arguments for an in-memory database.
  public init(path: String = ":memory:") throws {
    self.path = path
    let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
    let result = sqlite3_open_v2(path, &db, flags, nil)
    guard result == SQLITE_OK else {
      let msg = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
      throw DatabaseError.connectionFailed(msg)
    }
    // Enable WAL mode for better concurrency
    try executeRaw("PRAGMA journal_mode=WAL")
    // Enable foreign keys
    try executeRaw("PRAGMA foreign_keys=ON")
  }

  deinit {
    sqlite3_close_v2(db)
  }

  // MARK: - Raw execution

  /// Execute a SQL statement that returns no results (CREATE, INSERT, UPDATE, DELETE).
  @discardableResult
  public func executeRaw(_ sql: String, params: [Any?] = []) throws -> Int {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      throw DatabaseError.prepareFailed(errorMessage)
    }
    defer { sqlite3_finalize(stmt) }

    try bindParams(stmt: stmt!, params: params)

    let result = sqlite3_step(stmt)
    guard result == SQLITE_DONE || result == SQLITE_ROW else {
      throw DatabaseError.queryFailed(errorMessage)
    }

    return Int(sqlite3_changes(db))
  }

  /// Execute a SQL query and return rows.
  public func execute(_ sql: String, params: [Any?] = []) throws -> [Row] {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      throw DatabaseError.prepareFailed(errorMessage)
    }
    defer { sqlite3_finalize(stmt) }

    try bindParams(stmt: stmt!, params: params)

    var rows: [Row] = []
    let columnCount = sqlite3_column_count(stmt)

    while sqlite3_step(stmt) == SQLITE_ROW {
      var row: Row = [:]
      for i in 0..<columnCount {
        let name = String(cString: sqlite3_column_name(stmt, i))
        row[name] = extractValue(stmt: stmt!, column: i)
      }
      rows.append(row)
    }

    return rows
  }

  /// Execute a query and return a single scalar value.
  public func scalar(_ sql: String, params: [Any?] = []) throws -> SQLiteValue {
    let rows = try execute(sql, params: params)
    guard let first = rows.first, let value = first.values.first else {
      return .null
    }
    return value
  }

  // MARK: - Table operations

  /// List all table names in the database.
  public func tableNames() throws -> [String] {
    let rows = try execute(
      "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name"
    )
    return rows.compactMap { $0.string("name") }
  }

  /// Check if a table exists.
  public func tableExists(_ name: String) throws -> Bool {
    let rows = try execute(
      "SELECT COUNT(*) as cnt FROM sqlite_master WHERE type='table' AND name=?",
      params: [name]
    )
    return rows.first?.int("cnt") ?? 0 > 0
  }

  /// Get column info for a table.
  public func columns(of table: String) throws -> [ColumnInfo] {
    let rows = try execute("PRAGMA table_info(\(quoted(table)))")
    return rows.map { row in
      ColumnInfo(
        id: row.int("cid") ?? 0,
        name: row.string("name") ?? "",
        type: row.string("type") ?? "",
        notNull: row.int("notnull") == 1,
        defaultValue: row.string("dflt_value"),
        primaryKey: row.int("pk") == 1
      )
    }
  }

  /// Count rows in a table, with an optional WHERE clause.
  public func count(_ table: String, where clause: String? = nil, params: [Any?] = []) throws
    -> Int
  {
    var sql = "SELECT COUNT(*) as cnt FROM \(quoted(table))"
    if let clause {
      sql += " WHERE \(clause)"
    }
    let rows = try execute(sql, params: params)
    return rows.first?.int("cnt") ?? 0
  }

  /// Drop a table.
  public func dropTable(_ name: String, ifExists: Bool = true) throws {
    let ifExistsClause = ifExists ? "IF EXISTS " : ""
    try executeRaw("DROP TABLE \(ifExistsClause)\(quoted(name))")
  }

  /// Create a table from explicit column definitions.
  public func createTable(
    _ name: String,
    columns: [(name: String, type: String)],
    ifNotExists: Bool = true,
    primaryKey: String? = nil
  ) throws {
    let ifNotExistsClause = ifNotExists ? "IF NOT EXISTS " : ""
    var defs = columns.map { "\(quoted($0.name)) \($0.type)" }
    if let pk = primaryKey {
      defs.append("PRIMARY KEY (\(quoted(pk)))")
    }
    let sql = "CREATE TABLE \(ifNotExistsClause)\(quoted(name)) (\(defs.joined(separator: ", ")))"
    try executeRaw(sql)
  }

  // MARK: - Insert / Update / Delete

  /// Insert a row from a dictionary.
  @discardableResult
  public func insert(
    into table: String,
    values: [String: Any?]
  ) throws -> Int64 {
    let keys = Array(values.keys)
    let placeholders = keys.map { _ in "?" }.joined(separator: ", ")
    let columnList = keys.map { quoted($0) }.joined(separator: ", ")
    let params = keys.map { values[$0] ?? nil }
    let sql = "INSERT INTO \(quoted(table)) (\(columnList)) VALUES (\(placeholders))"
    try executeRaw(sql, params: params)
    return sqlite3_last_insert_rowid(db)
  }

  /// Insert multiple rows from dictionaries.
  public func insertAll(
    into table: String,
    values: [[String: Any?]]
  ) throws {
    guard let first = values.first else { return }
    let keys = Array(first.keys)
    let placeholders = keys.map { _ in "?" }.joined(separator: ", ")
    let columnList = keys.map { quoted($0) }.joined(separator: ", ")
    let sql = "INSERT INTO \(quoted(table)) (\(columnList)) VALUES (\(placeholders))"

    try transaction {
      for row in values {
        let params = keys.map { row[$0] ?? nil }
        try executeRaw(sql, params: params)
      }
    }
  }

  /// Update rows matching a WHERE clause.
  @discardableResult
  public func update(
    _ table: String,
    set values: [String: Any?],
    where clause: String,
    params whereParams: [Any?] = []
  ) throws -> Int {
    let setClauses = values.keys.map { "\(quoted($0)) = ?" }
    let setParams = values.keys.map { values[$0] ?? nil }
    let sql = "UPDATE \(quoted(table)) SET \(setClauses.joined(separator: ", ")) WHERE \(clause)"
    return try executeRaw(sql, params: setParams + whereParams)
  }

  /// Delete rows matching a WHERE clause.
  @discardableResult
  public func delete(
    from table: String,
    where clause: String,
    params: [Any?] = []
  ) throws -> Int {
    return try executeRaw("DELETE FROM \(quoted(table)) WHERE \(clause)", params: params)
  }

  /// Delete all rows from a table.
  @discardableResult
  public func deleteAll(from table: String) throws -> Int {
    return try executeRaw("DELETE FROM \(quoted(table))")
  }

  /// Upsert a row (insert or update on conflict).
  @discardableResult
  public func upsert(
    into table: String,
    values: [String: Any?],
    onConflict conflictColumn: String
  ) throws -> Int64 {
    let keys = Array(values.keys)
    let placeholders = keys.map { _ in "?" }.joined(separator: ", ")
    let columnList = keys.map { quoted($0) }.joined(separator: ", ")
    let updates = keys.filter { $0 != conflictColumn }
      .map { "\(quoted($0)) = excluded.\(quoted($0))" }
      .joined(separator: ", ")
    let params = keys.map { values[$0] ?? nil }

    let sql = """
      INSERT INTO \(quoted(table)) (\(columnList)) VALUES (\(placeholders))
      ON CONFLICT(\(quoted(conflictColumn))) DO UPDATE SET \(updates)
      """
    try executeRaw(sql, params: params)
    return sqlite3_last_insert_rowid(db)
  }

  // MARK: - Transactions

  /// Execute a block inside a transaction. Rolls back on error.
  public func transaction(_ block: () throws -> Void) throws {
    try executeRaw("BEGIN TRANSACTION")
    do {
      try block()
      try executeRaw("COMMIT")
    } catch {
      _ = try? executeRaw("ROLLBACK")
      throw error
    }
  }

  // MARK: - JSON import / export

  /// Export a table to JSON data.
  public func exportJSON(
    from table: String,
    where clause: String? = nil,
    params: [Any?] = []
  ) throws -> Data {
    var sql = "SELECT * FROM \(quoted(table))"
    if let clause { sql += " WHERE \(clause)" }
    let rows = try execute(sql, params: params)
    let dicts = rows.map { rowToDict($0) }
    return try JSONSerialization.data(withJSONObject: dicts, options: [.prettyPrinted, .sortedKeys])
  }

  /// Import JSON data (array of objects) into a table.
  public func importJSON(
    _ data: Data,
    into table: String,
    createTable: Bool = true
  ) throws {
    guard let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
      throw DatabaseError.decodingFailed("JSON must be an array of objects")
    }
    guard let first = array.first else { return }

    if createTable {
      let cols = first.map { (name: $0.key, type: sqliteType(for: $0.value)) }
      try self.createTable(table, columns: cols)
    }

    try insertAll(into: table, values: array)
  }

  // MARK: - Indexes

  /// Create an index on a table.
  public func createIndex(
    _ name: String,
    on table: String,
    columns: [String],
    unique: Bool = false,
    ifNotExists: Bool = true
  ) throws {
    let uniqueClause = unique ? "UNIQUE " : ""
    let ifNotExistsClause = ifNotExists ? "IF NOT EXISTS " : ""
    let cols = columns.map { quoted($0) }.joined(separator: ", ")
    let sql =
      "CREATE \(uniqueClause)INDEX \(ifNotExistsClause)\(quoted(name)) ON \(quoted(table)) (\(cols))"
    try executeRaw(sql)
  }

  /// List indexes on a table.
  public func indexes(of table: String) throws -> [IndexInfo] {
    let rows = try execute("PRAGMA index_list(\(quoted(table)))")
    return rows.map { row in
      IndexInfo(
        name: row.string("name") ?? "",
        unique: row.int("unique") == 1,
        origin: row.string("origin") ?? ""
      )
    }
  }

  // MARK: - Full-text search

  /// Create an FTS5 virtual table for full-text search.
  public func createFTS(
    _ name: String,
    columns: [String],
    contentTable: String? = nil
  ) throws {
    var args = columns.joined(separator: ", ")
    if let ct = contentTable {
      args += ", content='\(ct)'"
    }
    try executeRaw("CREATE VIRTUAL TABLE IF NOT EXISTS \(quoted(name)) USING fts5(\(args))")
  }

  /// Search an FTS5 table.
  public func search(_ ftsTable: String, query: String, limit: Int = 20) throws -> [Row] {
    return try execute(
      "SELECT * FROM \(quoted(ftsTable)) WHERE \(quoted(ftsTable)) MATCH ? LIMIT ?",
      params: [query, limit]
    )
  }

  // MARK: - Internals

  private var errorMessage: String {
    db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
  }

  private func quoted(_ identifier: String) -> String {
    "\"\(identifier.replacingOccurrences(of: "\"", with: "\"\""))\""
  }

  private func bindParams(stmt: OpaquePointer, params: [Any?]) throws {
    for (i, param) in params.enumerated() {
      let idx = Int32(i + 1)
      switch param {
      case nil:
        sqlite3_bind_null(stmt, idx)
      case let value as String:
        sqlite3_bind_text(stmt, idx, (value as NSString).utf8String, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
      case let value as Int:
        sqlite3_bind_int64(stmt, idx, Int64(value))
      case let value as Int64:
        sqlite3_bind_int64(stmt, idx, value)
      case let value as Double:
        sqlite3_bind_double(stmt, idx, value)
      case let value as Bool:
        sqlite3_bind_int(stmt, idx, value ? 1 : 0)
      case let value as Data:
        _ = value.withUnsafeBytes { ptr in
          sqlite3_bind_blob(stmt, idx, ptr.baseAddress, Int32(value.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
      case let value as NSNumber:
        sqlite3_bind_double(stmt, idx, value.doubleValue)
      default:
        let str = "\(param!)" as NSString
        sqlite3_bind_text(stmt, idx, str.utf8String, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
      }
    }
  }

  func extractValue(stmt: OpaquePointer, column: Int32) -> SQLiteValue {
    switch sqlite3_column_type(stmt, column) {
    case SQLITE_TEXT:
      return .text(String(cString: sqlite3_column_text(stmt, column)))
    case SQLITE_INTEGER:
      return .integer(sqlite3_column_int64(stmt, column))
    case SQLITE_FLOAT:
      return .real(sqlite3_column_double(stmt, column))
    case SQLITE_BLOB:
      if let ptr = sqlite3_column_blob(stmt, column) {
        let size = sqlite3_column_bytes(stmt, column)
        return .blob(Data(bytes: ptr, count: Int(size)))
      }
      return .null
    default:
      return .null
    }
  }

  func rowToDict(_ row: Row) -> [String: Any] {
    var dict: [String: Any] = [:]
    for (key, value) in row {
      switch value {
      case .text(let s): dict[key] = s
      case .integer(let i): dict[key] = i
      case .real(let d): dict[key] = d
      case .blob(let b): dict[key] = b.base64EncodedString()
      case .null: dict[key] = NSNull()
      }
    }
    return dict
  }

  func sqliteType(for value: Any) -> String {
    switch value {
    case is String: return "TEXT"
    case is Int, is Int64, is Bool: return "INTEGER"
    case is Double, is Float: return "REAL"
    case is Data: return "BLOB"
    default: return "TEXT"
    }
  }
}
