// SwiftSQLiteUtils — Fluent query builder.

import Foundation

/// A fluent query builder for constructing SELECT statements.
///
/// ```swift
/// let rows = try db.query("dogs")
///   .where("age > ?", params: [3])
///   .orderBy("name")
///   .limit(10)
///   .run()
/// ```
public struct QueryBuilder {
  private let database: Database
  private let table: String
  private var selectColumns: String = "*"
  private var whereClauses: [(String, [Any?])] = []
  private var orderByClause: String?
  private var limitValue: Int?
  private var offsetValue: Int?

  init(database: Database, table: String) {
    self.database = database
    self.table = table
  }

  /// Specify which columns to select.
  public func select(_ columns: String...) -> QueryBuilder {
    var copy = self
    copy.selectColumns = columns.joined(separator: ", ")
    return copy
  }

  /// Add a WHERE clause. Multiple calls are ANDed together.
  public func `where`(_ clause: String, params: [Any?] = []) -> QueryBuilder {
    var copy = self
    copy.whereClauses.append((clause, params))
    return copy
  }

  /// Set ORDER BY.
  public func orderBy(_ clause: String) -> QueryBuilder {
    var copy = self
    copy.orderByClause = clause
    return copy
  }

  /// Set LIMIT.
  public func limit(_ n: Int) -> QueryBuilder {
    var copy = self
    copy.limitValue = n
    return copy
  }

  /// Set OFFSET.
  public func offset(_ n: Int) -> QueryBuilder {
    var copy = self
    copy.offsetValue = n
    return copy
  }

  /// Build the SQL string and parameters.
  public func build() -> (sql: String, params: [Any?]) {
    let quoted = "\"\(table.replacingOccurrences(of: "\"", with: "\"\""))\""
    var sql = "SELECT \(selectColumns) FROM \(quoted)"
    var allParams: [Any?] = []

    if !whereClauses.isEmpty {
      let conditions = whereClauses.map { $0.0 }
      sql += " WHERE \(conditions.joined(separator: " AND "))"
      for clause in whereClauses {
        allParams.append(contentsOf: clause.1)
      }
    }

    if let orderBy = orderByClause {
      sql += " ORDER BY \(orderBy)"
    }
    if let limit = limitValue {
      sql += " LIMIT \(limit)"
    }
    if let offset = offsetValue {
      sql += " OFFSET \(offset)"
    }

    return (sql, allParams)
  }

  /// Execute the query and return raw rows.
  public func run() throws -> [Row] {
    let (sql, params) = build()
    return try database.execute(sql, params: params)
  }

  /// Execute the query and decode results into a `Codable` type.
  public func decode<T: Codable>(as type: T.Type) throws -> [T] {
    let rows = try run()
    return try rows.map { try Database.decodeRow($0, as: type) }
  }

  /// Execute and return the count of matching rows.
  public func count() throws -> Int {
    var copy = self
    copy.selectColumns = "COUNT(*) as cnt"
    let rows = try copy.run()
    return rows.first?.int("cnt") ?? 0
  }

  /// Execute and return the first matching row.
  public func first() throws -> Row? {
    try limit(1).run().first
  }

  /// Execute and return the first matching row decoded as a `Codable` type.
  public func first<T: Codable>(as type: T.Type) throws -> T? {
    guard let row = try first() else { return nil }
    return try Database.decodeRow(row, as: type)
  }
}

// MARK: - Database extension

extension Database {
  /// Start building a query against a table.
  ///
  /// ```swift
  /// let results = try db.query("dogs")
  ///   .where("breed = ?", params: ["Labrador"])
  ///   .orderBy("age DESC")
  ///   .limit(5)
  ///   .run()
  /// ```
  public func query(_ table: String) -> QueryBuilder {
    QueryBuilder(database: self, table: table)
  }
}
