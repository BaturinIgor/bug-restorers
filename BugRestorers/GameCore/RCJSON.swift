//
//  RCJSON.swift
//  GameCore
//
//  Loose JSON access for the many small Remote Config objects of docs/09 + 10 (onboarding, museum_cash,
//  showcase...). A broken fetched value falls back to the plist default, then to `RCFallbacks`.
//

import Foundation

/// A parsed JSON object with typed getters that never throw.
typealias RCObject = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func int(_ k: String, _ d: Int) -> Int {
        if let n = self[k] as? NSNumber { return n.intValue }
        if let s = self[k] as? String, let i = Int(s) { return i }
        return d
    }
    func double(_ k: String, _ d: Double) -> Double {
        if let n = self[k] as? NSNumber { return n.doubleValue }
        if let s = self[k] as? String, let v = Double(s) { return v }
        return d
    }
    func bool(_ k: String, _ d: Bool) -> Bool {
        if let n = self[k] as? NSNumber { return n.boolValue }
        if let s = self[k] as? String { return s == "true" || s == "1" }
        return d
    }
    func string(_ k: String, _ d: String) -> String { (self[k] as? String) ?? d }
    func object(_ k: String) -> RCObject { (self[k] as? RCObject) ?? [:] }
    func ints(_ k: String) -> [Int] { ((self[k] as? [Any]) ?? []).compactMap { ($0 as? NSNumber)?.intValue } }
    func doubles(_ k: String) -> [Double] { ((self[k] as? [Any]) ?? []).compactMap { ($0 as? NSNumber)?.doubleValue } }
    func strings(_ k: String) -> [String] { ((self[k] as? [Any]) ?? []).compactMap { $0 as? String } }
    func intMap(_ k: String) -> [String: Int] {
        var out: [String: Int] = [:]
        for (key, v) in object(k) { if let n = v as? NSNumber { out[key] = n.intValue } }
        return out
    }
    /// Decodes a sub-object (e.g. a reward) with `JSONDecoder`.
    func decode<T: Decodable>(_ k: String, as type: T.Type) -> T? {
        guard let v = self[k], JSONSerialization.isValidJSONObject(v) || v is [Any],
              let data = try? JSONSerialization.data(withJSONObject: v) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

extension RemoteConfigService {
    /// JSON object value of `key` ([:] if neither the live, plist nor in-code value parses).
    func object(_ key: RCKey) -> RCObject {
        for raw in [string(key), key.fallback] {
            if let data = raw.data(using: .utf8),
               let o = (try? JSONSerialization.jsonObject(with: data)) as? RCObject { return o }
        }
        return [:]
    }

    /// JSON array value of `key`.
    func array(_ key: RCKey) -> [Any] {
        for raw in [string(key), key.fallback] {
            if let data = raw.data(using: .utf8),
               let a = (try? JSONSerialization.jsonObject(with: data)) as? [Any] { return a }
        }
        return []
    }
}

extension DayKey {
    /// ISO week key "2027w05" (photo allowance, week seals).
    static func weekKey(for date: Date) -> String {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(format: "%04dw%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }

    /// Hours between two dates (rounded down, >= 0).
    static func hours(from a: Date, to b: Date) -> Int { max(0, Int(b.timeIntervalSince(a) / 3600)) }
}

/// Deterministic 64-bit mixer for "random" picks that must be stable (tests, replays).
enum StableRandom {
    static func mix(_ x: UInt64) -> UInt64 {
        var z = x &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    static func index(_ seed: UInt64, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return Int(mix(seed) % UInt64(count))
    }
    static func unit(_ seed: UInt64) -> Double { Double(mix(seed) >> 11) / Double(1 << 53) }
}
