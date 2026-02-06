// SwiftSQLiteUtils — Codable integration for SQLite.

import Foundation

// MARK: - Codable insert / query

extension Database {
  /// Create a table matching a `Codable` type's properties.
  ///
  /// Uses `Mirror` to introspect property names and types, then maps
  /// them to SQLite column types.
  ///
  /// ```swift
  /// struct Dog: Codable { var name: String; var age: Int }
  /// try db.createTable(for: Dog.self)
  /// ```
  public func createTable<T: Codable>(
    for type: T.Type,
    named tableName: String? = nil,
    ifNotExists: Bool = true,
    primaryKey: String? = nil
  ) throws {
    let name = tableName ?? Self.defaultTableName(for: type)
    let columns = Self.columnsForType(type)
    try createTable(name, columns: columns, ifNotExists: ifNotExists, primaryKey: primaryKey)
  }

  /// Insert a `Codable` value into a table.
  ///
  /// ```swift
  /// try db.insert(Dog(name: "Cleo", age: 6))
  /// ```
  @discardableResult
  public func insert<T: Codable>(_ value: T, table tableName: String? = nil) throws -> Int64 {
    let name = tableName ?? Self.defaultTableName(for: T.self)
    let dict = try Self.encodeToDictionary(value)
    return try insert(into: name, values: dict)
  }

  /// Insert multiple `Codable` values into a table.
  public func insertAll<T: Codable>(_ values: [T], table tableName: String? = nil) throws {
    let name = tableName ?? Self.defaultTableName(for: T.self)
    let dicts = try values.map { try Self.encodeToDictionary($0) }
    try insertAll(into: name, values: dicts)
  }

  /// Upsert a `Codable` value (insert or update on conflict).
  @discardableResult
  public func upsert<T: Codable>(
    _ value: T,
    table tableName: String? = nil,
    onConflict conflictColumn: String
  ) throws -> Int64 {
    let name = tableName ?? Self.defaultTableName(for: T.self)
    let dict = try Self.encodeToDictionary(value)
    return try upsert(into: name, values: dict, onConflict: conflictColumn)
  }

  /// Query rows into `Codable` structs.
  ///
  /// ```swift
  /// let dogs: [Dog] = try db.select(from: "dogs", where: "age > ?", params: [3])
  /// ```
  public func select<T: Codable>(
    from table: String,
    where clause: String? = nil,
    params: [Any?] = [],
    orderBy: String? = nil,
    limit: Int? = nil,
    offset: Int? = nil
  ) throws -> [T] {
    var sql = "SELECT * FROM \(quotedIdentifier(table))"
    if let clause { sql += " WHERE \(clause)" }
    if let orderBy { sql += " ORDER BY \(orderBy)" }
    if let limit { sql += " LIMIT \(limit)" }
    if let offset { sql += " OFFSET \(offset)" }

    let rows = try execute(sql, params: params)
    return try rows.map { try Self.decodeRow($0, as: T.self) }
  }

  /// Query a single row into a `Codable` struct.
  public func selectOne<T: Codable>(
    from table: String,
    where clause: String,
    params: [Any?] = []
  ) throws -> T? {
    let results: [T] = try select(from: table, where: clause, params: params, limit: 1)
    return results.first
  }

  // MARK: - Helpers

  /// Derive a table name from a type (e.g. `Dog` → `"dogs"`).
  static func defaultTableName<T>(for type: T.Type) -> String {
    let name = String(describing: type).lowercased()
    // Simple pluralization
    if name.hasSuffix("s") || name.hasSuffix("x") || name.hasSuffix("z")
      || name.hasSuffix("ch") || name.hasSuffix("sh")
    {
      return name + "es"
    }
    if name.hasSuffix("y") {
      return String(name.dropLast()) + "ies"
    }
    return name + "s"
  }

  /// Introspect a Codable type's properties and map to SQLite columns.
  static func columnsForType<T: Codable>(_ type: T.Type) -> [(name: String, type: String)] {
    // Use a DummyDecoder to create an instance with placeholder values,
    // then inspect with Mirror to get property names and types.
    if let instance = try? T(from: DummyDecoder()) {
      let mirror = Mirror(reflecting: instance)
      return mirror.children.compactMap { child -> (name: String, type: String)? in
        guard let label = child.label else { return nil }
        let name = label.hasPrefix("_") ? String(label.dropFirst()) : label
        let sqlType = swiftTypeToSQLite(Swift.type(of: child.value))
        return (name: name, type: sqlType)
      }
    }

    // Fallback: try with empty JSON object
    if let instance = try? JSONDecoder().decode(type, from: "{}".data(using: .utf8)!) {
      let mirror = Mirror(reflecting: instance)
      return mirror.children.compactMap { child -> (name: String, type: String)? in
        guard let label = child.label else { return nil }
        let name = label.hasPrefix("_") ? String(label.dropFirst()) : label
        let sqlType = swiftTypeToSQLite(Swift.type(of: child.value))
        return (name: name, type: sqlType)
      }
    }

    return []
  }

  /// Map Swift types to SQLite column types.
  static func swiftTypeToSQLite(_ type: Any.Type) -> String {
    let name = String(describing: type)
    if name.contains("String") { return "TEXT" }
    if name.contains("Int") { return "INTEGER" }
    if name.contains("Bool") { return "INTEGER" }
    if name.contains("Double") || name.contains("Float") { return "REAL" }
    if name.contains("Data") { return "BLOB" }
    if name.contains("Date") { return "TEXT" }
    if name.contains("UUID") { return "TEXT" }
    if name.contains("URL") { return "TEXT" }
    return "TEXT"
  }

  /// Encode a Codable value to a dictionary.
  static func encodeToDictionary<T: Codable>(_ value: T) throws -> [String: Any?] {
    let data = try JSONEncoder().encode(value)
    guard let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw DatabaseError.encodingFailed("Could not encode \(T.self) to dictionary")
    }
    return dict
  }

  /// Decode a Row into a Codable type.
  static func decodeRow<T: Codable>(_ row: Row, as type: T.Type) throws -> T {
    var dict: [String: Any] = [:]
    for (key, value) in row {
      switch value {
      case .text(let s): dict[key] = s
      case .integer(let i): dict[key] = i
      case .real(let d): dict[key] = d
      case .blob(let b): dict[key] = b.base64EncodedString()
      case .null: break
      }
    }
    let data = try JSONSerialization.data(withJSONObject: dict)
    return try JSONDecoder().decode(type, from: data)
  }

  /// Quote an identifier for use in SQL.
  func quotedIdentifier(_ name: String) -> String {
    "\"\(name.replacingOccurrences(of: "\"", with: "\"\""))\""
  }
}
