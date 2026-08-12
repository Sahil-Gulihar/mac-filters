import Testing
import Foundation
@testable import MacSnapCore

@Test func vec2DecodesFromJSONArray() throws {
    let data = Data("[0.25, 0.75]".utf8)
    let v = try JSONDecoder().decode(Vec2.self, from: data)
    #expect(v.x == 0.25)
    #expect(v.y == 0.75)
}

@Test func vec2EncodesToJSONArray() throws {
    let data = try JSONEncoder().encode(Vec2(x: 1, y: 2))
    #expect(String(decoding: data, as: UTF8.self) == "[1,2]")
}

@Test func vec2RejectsWrongElementCount() {
    let data = Data("[1, 2, 3]".utf8)
    #expect(throws: DecodingError.self) {
        _ = try JSONDecoder().decode(Vec2.self, from: data)
    }
}

@Test func vec2Distance() {
    let a = Vec2(x: 0, y: 0)
    let b = Vec2(x: 3, y: 4)
    #expect(a.distance(to: b) == 5)
}

@Test func vec2Angle() {
    #expect(abs(Vec2(x: 1, y: 1).angle - Double.pi / 4) < 1e-12)
}
