import Testing
import Foundation
@testable import MacSnapCore

@Test func bypassedConstantIsBypassed() {
    #expect(FilterConfig.bypassed.isEffectivelyBypassed)
}

@Test func nilFilterIDIsEffectivelyBypassed() {
    let c = FilterConfig(filterID: nil, intensity: 1.0, bypass: false, sourceCameraID: nil)
    #expect(c.isEffectivelyBypassed)
}

@Test func zeroIntensityIsEffectivelyBypassed() {
    let c = FilterConfig(filterID: "dog", intensity: 0, bypass: false, sourceCameraID: nil)
    #expect(c.isEffectivelyBypassed)
}

@Test func activeFilterIsNotBypassed() {
    let c = FilterConfig(filterID: "dog", intensity: 0.8, bypass: false, sourceCameraID: nil)
    #expect(!c.isEffectivelyBypassed)
}

@Test func initClampsIntensity() {
    #expect(FilterConfig(filterID: "d", intensity: 5, bypass: false, sourceCameraID: nil).intensity == 1.0)
    #expect(FilterConfig(filterID: "d", intensity: -2, bypass: false, sourceCameraID: nil).intensity == 0.0)
}

@Test func decodingClampsRatherThanThrowing() throws {
    let json = """
    { "filterID": "dog", "intensity": 4.2, "bypass": false }
    """
    let c = try JSONDecoder().decode(FilterConfig.self, from: Data(json.utf8))
    #expect(c.intensity == 1.0)
    #expect(c.sourceCameraID == nil)
}

@Test func roundTripsThroughJSON() throws {
    let original = FilterConfig(filterID: "dog", intensity: 0.5,
                                bypass: false, sourceCameraID: "cam-1")
    let data = try JSONEncoder().encode(original)
    #expect(try JSONDecoder().decode(FilterConfig.self, from: data) == original)
}

@Test func missingFieldsFallBackToBypass() throws {
    let c = try JSONDecoder().decode(FilterConfig.self, from: Data("{}".utf8))
    #expect(c.isEffectivelyBypassed)
    #expect(c.intensity == 1.0)
}
