// SwiftSQLiteUtils — SQLite value types.

import Foundation

/// A value that can be stored in a SQLite column.
public enum SQLiteValue: Sendable, Equatable, CustomStringConvertible {
  case text(String)
  case integer(Int64)
  case real(Double)
  case blob(Data)
  case null

  public var description: String {
    switch self {
    case .text(let s): return "\"\(s)\""
    case .integer(let i): return "\(i)"
    case .real(let d): return "\(d)"
    case .blob(let b): return "<\(b.count) bytes>"
    case .null: return "NULL"
    }
  }

  /// Extract as `String`, coercing numbers if needed.
  public var stringValue: String? {
    switch self {
    case .text(let s): return s
    case .integer(let i): return String(i)
    case .real(let d): return String(d)
    default: return nil
    }
  }

  /// Extract as `Int64`.
  public var intValue: Int64? {
    switch self {
    case .integer(let i): return i
    case .real(let d): return Int64(d)
    case .text(let s): return Int64(s)
    default: return nil
    }
  }

  /// Extract as `Double`.
  public var doubleValue: Double? {
    switch self {
    case .real(let d): return d
    case .integer(let i): return Double(i)
    case .text(let s): return Double(s)
    default: return nil
    }
  }

  /// Extract as `Bool`.
  public var boolValue: Bool? {
    switch self {
    case .integer(let i): return i != 0
    case .text(let s): return ["true", "1", "yes"].contains(s.lowercased())
    default: return nil
    }
  }

  /// Whether this value is null.
  public var isNull: Bool {
    if case .null = self { return true }
    return false
  }
}

/// A single row returned from a query, keyed by column name.
public typealias Row = [String: SQLiteValue]

// MARK: - Row convenience

extension Dictionary where Key == String, Value == SQLiteValue {
  /// Get a column value as a `String`.
  public func string(_ column: String) -> String? {
    self[column]?.stringValue
  }

  /// Get a column value as an `Int`.
  public func int(_ column: String) -> Int? {
    self[column]?.intValue.map(Int.init)
  }

  /// Get a column value as a `Double`.
  public func double(_ column: String) -> Double? {
    self[column]?.doubleValue
  }

  /// Get a column value as a `Bool`.
  public func bool(_ column: String) -> Bool? {
    self[column]?.boolValue
  }
}
