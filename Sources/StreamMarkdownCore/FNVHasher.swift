import Foundation

/// FNV-1a 64-bit hash. Stable across process restarts (unlike Swift's hasher).
public struct FNVHasher: Sendable {
    public private(set) var value: UInt64 = 0xcbf29ce484222325
    private static let prime: UInt64 = 0x100000001b3

    public init() {}

    public mutating func combine(_ string: String) {
        for byte in string.utf8 {
            value ^= UInt64(byte)
            value &*= Self.prime
        }
        value ^= 0
        value &*= Self.prime
    }

    public mutating func combine(_ int: Int) {
        combine(String(int))
    }

    public mutating func combine(_ bool: Bool) {
        combine(bool ? "true" : "false")
    }

    public mutating func combine(_ double: Double) {
        combine(String(double))
    }
}
