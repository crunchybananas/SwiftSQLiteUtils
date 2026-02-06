// SwiftSQLiteUtils — Dummy decoder for type introspection.

import Foundation

/// A `Decoder` that provides dummy/default values for all types,
/// allowing us to instantiate any `Decodable` type for `Mirror` introspection
/// without needing real data.
final class DummyDecoder: Decoder {
  var codingPath: [CodingKey] = []
  var userInfo: [CodingUserInfoKey: Any] = [:]

  func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
    KeyedDecodingContainer(DummyKeyedContainer<Key>(codingPath: codingPath))
  }

  func unkeyedContainer() throws -> UnkeyedDecodingContainer {
    DummyUnkeyedContainer(codingPath: codingPath)
  }

  func singleValueContainer() throws -> SingleValueDecodingContainer {
    DummySingleValueContainer(codingPath: codingPath)
  }
}

// MARK: - Keyed container

private struct DummyKeyedContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
  var codingPath: [CodingKey]
  var allKeys: [Key] { [] }

  func contains(_ key: Key) -> Bool { true }

  func decodeNil(forKey key: Key) throws -> Bool { true }
  func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool { false }
  func decode(_ type: String.Type, forKey key: Key) throws -> String { "" }
  func decode(_ type: Double.Type, forKey key: Key) throws -> Double { 0.0 }
  func decode(_ type: Float.Type, forKey key: Key) throws -> Float { 0.0 }
  func decode(_ type: Int.Type, forKey key: Key) throws -> Int { 0 }
  func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 { 0 }
  func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 { 0 }
  func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 { 0 }
  func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 { 0 }
  func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt { 0 }
  func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 { 0 }
  func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 { 0 }
  func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 { 0 }
  func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 { 0 }

  func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
    try T(from: DummyDecoder())
  }

  func nestedContainer<NestedKey: CodingKey>(
    keyedBy type: NestedKey.Type, forKey key: Key
  ) throws -> KeyedDecodingContainer<NestedKey> {
    KeyedDecodingContainer(DummyKeyedContainer<NestedKey>(codingPath: codingPath + [key]))
  }

  func nestedUnkeyedContainer(forKey key: Key) throws -> UnkeyedDecodingContainer {
    DummyUnkeyedContainer(codingPath: codingPath + [key])
  }

  func superDecoder() throws -> Decoder { DummyDecoder() }
  func superDecoder(forKey key: Key) throws -> Decoder { DummyDecoder() }
}

// MARK: - Unkeyed container

private struct DummyUnkeyedContainer: UnkeyedDecodingContainer {
  var codingPath: [CodingKey]
  var count: Int? { 0 }
  var isAtEnd: Bool { true }
  var currentIndex: Int { 0 }

  mutating func decodeNil() throws -> Bool { true }
  mutating func decode(_ type: Bool.Type) throws -> Bool { false }
  mutating func decode(_ type: String.Type) throws -> String { "" }
  mutating func decode(_ type: Double.Type) throws -> Double { 0.0 }
  mutating func decode(_ type: Float.Type) throws -> Float { 0.0 }
  mutating func decode(_ type: Int.Type) throws -> Int { 0 }
  mutating func decode(_ type: Int8.Type) throws -> Int8 { 0 }
  mutating func decode(_ type: Int16.Type) throws -> Int16 { 0 }
  mutating func decode(_ type: Int32.Type) throws -> Int32 { 0 }
  mutating func decode(_ type: Int64.Type) throws -> Int64 { 0 }
  mutating func decode(_ type: UInt.Type) throws -> UInt { 0 }
  mutating func decode(_ type: UInt8.Type) throws -> UInt8 { 0 }
  mutating func decode(_ type: UInt16.Type) throws -> UInt16 { 0 }
  mutating func decode(_ type: UInt32.Type) throws -> UInt32 { 0 }
  mutating func decode(_ type: UInt64.Type) throws -> UInt64 { 0 }

  mutating func decode<T: Decodable>(_ type: T.Type) throws -> T {
    try T(from: DummyDecoder())
  }

  mutating func nestedContainer<NestedKey: CodingKey>(
    keyedBy type: NestedKey.Type
  ) throws -> KeyedDecodingContainer<NestedKey> {
    KeyedDecodingContainer(DummyKeyedContainer<NestedKey>(codingPath: codingPath))
  }

  mutating func nestedUnkeyedContainer() throws -> UnkeyedDecodingContainer {
    DummyUnkeyedContainer(codingPath: codingPath)
  }

  mutating func superDecoder() throws -> Decoder { DummyDecoder() }
}

// MARK: - Single value container

private struct DummySingleValueContainer: SingleValueDecodingContainer {
  var codingPath: [CodingKey]

  func decodeNil() -> Bool { true }
  func decode(_ type: Bool.Type) throws -> Bool { false }
  func decode(_ type: String.Type) throws -> String { "" }
  func decode(_ type: Double.Type) throws -> Double { 0.0 }
  func decode(_ type: Float.Type) throws -> Float { 0.0 }
  func decode(_ type: Int.Type) throws -> Int { 0 }
  func decode(_ type: Int8.Type) throws -> Int8 { 0 }
  func decode(_ type: Int16.Type) throws -> Int16 { 0 }
  func decode(_ type: Int32.Type) throws -> Int32 { 0 }
  func decode(_ type: Int64.Type) throws -> Int64 { 0 }
  func decode(_ type: UInt.Type) throws -> UInt { 0 }
  func decode(_ type: UInt8.Type) throws -> UInt8 { 0 }
  func decode(_ type: UInt16.Type) throws -> UInt16 { 0 }
  func decode(_ type: UInt32.Type) throws -> UInt32 { 0 }
  func decode(_ type: UInt64.Type) throws -> UInt64 { 0 }

  func decode<T: Decodable>(_ type: T.Type) throws -> T {
    try T(from: DummyDecoder())
  }
}
