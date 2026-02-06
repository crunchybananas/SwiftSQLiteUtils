import SwiftSQLiteUtils
import Testing

// MARK: - Test models

struct Dog: Codable, Equatable {
  var name: String
  var age: Int
  var breed: String
}

struct City: Codable, Equatable {
  var name: String
  var population: Int
  var country: String
}

// MARK: - Database lifecycle

@Suite("Database")
struct DatabaseTests {
  @Test("In-memory database opens successfully")
  func inMemory() throws {
    let db = try Database()
    let tables = try db.tableNames()
    #expect(tables.isEmpty)
  }

  @Test("Create and list tables")
  func createAndList() throws {
    let db = try Database()
    try db.createTable("users", columns: [
      (name: "id", type: "INTEGER PRIMARY KEY"),
      (name: "name", type: "TEXT"),
      (name: "email", type: "TEXT"),
    ])
    let tables = try db.tableNames()
    #expect(tables == ["users"])
  }

  @Test("Table exists check")
  func tableExists() throws {
    let db = try Database()
    try db.createTable("widgets", columns: [(name: "id", type: "INTEGER")])
    #expect(try db.tableExists("widgets"))
    #expect(try !db.tableExists("gadgets"))
  }

  @Test("Drop table")
  func dropTable() throws {
    let db = try Database()
    try db.createTable("temp", columns: [(name: "x", type: "TEXT")])
    #expect(try db.tableExists("temp"))
    try db.dropTable("temp")
    #expect(try !db.tableExists("temp"))
  }
}

// MARK: - CRUD tests

@Suite("CRUD")
struct CRUDTests {
  @Test("Insert and select rows")
  func insertAndSelect() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insert(Dog(name: "Cleo", age: 6, breed: "Labrador"))
    try db.insert(Dog(name: "Waffle", age: 3, breed: "Terrier"))

    let dogs: [Dog] = try db.select(from: "dogs")
    #expect(dogs.count == 2)
    #expect(dogs[0].name == "Cleo")
    #expect(dogs[1].name == "Waffle")
  }

  @Test("Select with WHERE clause")
  func selectWhere() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insert(Dog(name: "Cleo", age: 6, breed: "Labrador"))
    try db.insert(Dog(name: "Waffle", age: 3, breed: "Terrier"))
    try db.insert(Dog(name: "Max", age: 8, breed: "Labrador"))

    let oldDogs: [Dog] = try db.select(from: "dogs", where: "age > ?", params: [5])
    #expect(oldDogs.count == 2)
  }

  @Test("Select with ORDER BY and LIMIT")
  func selectOrderLimit() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insert(Dog(name: "Cleo", age: 6, breed: "Labrador"))
    try db.insert(Dog(name: "Waffle", age: 3, breed: "Terrier"))
    try db.insert(Dog(name: "Max", age: 8, breed: "Labrador"))

    let youngest: [Dog] = try db.select(from: "dogs", orderBy: "age ASC", limit: 1)
    #expect(youngest.first?.name == "Waffle")
  }

  @Test("Update rows")
  func updateRows() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insert(Dog(name: "Cleo", age: 6, breed: "Labrador"))

    let changed = try db.update("dogs", set: ["age": 7], where: "name = ?", params: ["Cleo"])
    #expect(changed == 1)

    let dogs: [Dog] = try db.select(from: "dogs", where: "name = ?", params: ["Cleo"])
    #expect(dogs.first?.age == 7)
  }

  @Test("Delete rows")
  func deleteRows() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insert(Dog(name: "Cleo", age: 6, breed: "Labrador"))
    try db.insert(Dog(name: "Waffle", age: 3, breed: "Terrier"))

    let deleted = try db.delete(from: "dogs", where: "name = ?", params: ["Cleo"])
    #expect(deleted == 1)
    #expect(try db.count("dogs") == 1)
  }

  @Test("Count with and without filter")
  func count() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insert(Dog(name: "Cleo", age: 6, breed: "Labrador"))
    try db.insert(Dog(name: "Waffle", age: 3, breed: "Terrier"))

    #expect(try db.count("dogs") == 2)
    #expect(try db.count("dogs", where: "breed = ?", params: ["Labrador"]) == 1)
  }

  @Test("Upsert inserts then updates")
  func upsert() throws {
    let db = try Database()
    try db.createTable("dogs", columns: [
      (name: "name", type: "TEXT UNIQUE"),
      (name: "age", type: "INTEGER"),
      (name: "breed", type: "TEXT"),
    ])
    try db.upsert(Dog(name: "Cleo", age: 6, breed: "Labrador"), table: "dogs", onConflict: "name")
    try db.upsert(Dog(name: "Cleo", age: 7, breed: "Labrador"), table: "dogs", onConflict: "name")

    #expect(try db.count("dogs") == 1)
    let dogs: [Dog] = try db.select(from: "dogs")
    #expect(dogs.first?.age == 7)
  }

  @Test("Batch insert")
  func batchInsert() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insertAll([
      Dog(name: "A", age: 1, breed: "X"),
      Dog(name: "B", age: 2, breed: "Y"),
      Dog(name: "C", age: 3, breed: "Z"),
    ])
    #expect(try db.count("dogs") == 3)
  }
}

// MARK: - Query builder tests

@Suite("QueryBuilder")
struct QueryBuilderTests {
  @Test("Fluent query")
  func fluentQuery() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insertAll([
      Dog(name: "Cleo", age: 6, breed: "Labrador"),
      Dog(name: "Waffle", age: 3, breed: "Terrier"),
      Dog(name: "Max", age: 8, breed: "Labrador"),
    ])

    let results = try db.query("dogs")
      .where("breed = ?", params: ["Labrador"])
      .orderBy("age DESC")
      .limit(1)
      .decode(as: Dog.self)

    #expect(results.count == 1)
    #expect(results.first?.name == "Max")
  }

  @Test("Query count")
  func queryCount() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insertAll([
      Dog(name: "A", age: 1, breed: "X"),
      Dog(name: "B", age: 2, breed: "X"),
      Dog(name: "C", age: 3, breed: "Y"),
    ])

    let count = try db.query("dogs")
      .where("breed = ?", params: ["X"])
      .count()
    #expect(count == 2)
  }

  @Test("Query first")
  func queryFirst() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insert(Dog(name: "Cleo", age: 6, breed: "Labrador"))

    let dog = try db.query("dogs").first(as: Dog.self)
    #expect(dog?.name == "Cleo")
  }
}

// MARK: - Schema introspection tests

@Suite("Schema")
struct SchemaTests {
  @Test("Column introspection")
  func columnInfo() throws {
    let db = try Database()
    try db.createTable("items", columns: [
      (name: "id", type: "INTEGER PRIMARY KEY"),
      (name: "name", type: "TEXT NOT NULL"),
      (name: "price", type: "REAL"),
    ])
    let cols = try db.columns(of: "items")
    #expect(cols.count == 3)
    #expect(cols[0].name == "id")
    #expect(cols[1].name == "name")
  }

  @Test("Add column")
  func addColumn() throws {
    let db = try Database()
    try db.createTable("items", columns: [(name: "id", type: "INTEGER")])
    try db.addColumn(to: "items", name: "label", type: "TEXT", defaultValue: "'unknown'")
    let cols = try db.columns(of: "items")
    #expect(cols.count == 2)
    #expect(cols[1].name == "label")
  }

  @Test("Rename table")
  func renameTable() throws {
    let db = try Database()
    try db.createTable("old_name", columns: [(name: "id", type: "INTEGER")])
    try db.renameTable("old_name", to: "new_name")
    #expect(try db.tableExists("new_name"))
    #expect(try !db.tableExists("old_name"))
  }

  @Test("Full schema dump")
  func fullSchema() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    let schema = try db.fullSchema()
    #expect(schema.contains("dogs"))
    #expect(schema.contains("name"))
  }
}

// MARK: - JSON tests

@Suite("JSON")
struct JSONTests {
  @Test("Export to JSON")
  func exportJSON() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)
    try db.insert(Dog(name: "Cleo", age: 6, breed: "Labrador"))

    let json = try db.exportJSON(from: "dogs")
    let str = String(data: json, encoding: .utf8)!
    #expect(str.contains("Cleo"))
    #expect(str.contains("Labrador"))
  }

  @Test("Import from JSON")
  func importJSON() throws {
    let db = try Database()
    let json = """
      [
        {"name": "Tokyo", "population": 13960000, "country": "Japan"},
        {"name": "Paris", "population": 2161000, "country": "France"}
      ]
      """.data(using: .utf8)!

    try db.importJSON(json, into: "cities")
    #expect(try db.count("cities") == 2)

    let cities: [City] = try db.select(from: "cities", orderBy: "name")
    #expect(cities.first?.name == "Paris")
  }
}

// MARK: - Transaction tests

@Suite("Transactions")
struct TransactionTests {
  @Test("Transaction commits on success")
  func transactionCommit() throws {
    let db = try Database()
    try db.createTable(for: Dog.self)

    try db.transaction {
      try db.insert(Dog(name: "A", age: 1, breed: "X"))
      try db.insert(Dog(name: "B", age: 2, breed: "Y"))
    }

    #expect(try db.count("dogs") == 2)
  }

  @Test("Transaction rolls back on error")
  func transactionRollback() throws {
    let db = try Database()
    try db.createTable("items", columns: [
      (name: "id", type: "INTEGER PRIMARY KEY"),
      (name: "name", type: "TEXT UNIQUE"),
    ])
    try db.insert(into: "items", values: ["name": "existing"])

    do {
      try db.transaction {
        try db.insert(into: "items", values: ["name": "new_one"])
        // This should fail due to UNIQUE constraint
        try db.insert(into: "items", values: ["name": "existing"])
      }
    } catch {
      // Expected
    }

    // "new_one" should NOT exist because transaction rolled back
    #expect(try db.count("items") == 1)
  }
}
