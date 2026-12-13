import Testing
@testable import LINZ_Data_Viewer

struct NZTMConverterTests {
    @Test func convertsMtMurchisonOfficialTestPoint() {
        // LINZS25002 official point: 41° 43' 44.6973" S, 172° 29' 58.2847" E
        let latitude = -(41.0 + 43.0 / 60.0 + 44.6973 / 3600.0)
        let longitude = 172.0 + 29.0 / 60.0 + 58.2847 / 3600.0

        let nztm = NZTMConverter.fromGeographic(latitude: latitude, longitude: longitude)

        #expect(abs(nztm.easting - 1_558_376.32) < 0.01)
        #expect(abs(nztm.northing - 5_380_181.71) < 0.01)
    }

    @Test func convertsMilfordOfficialTestPoint() {
        // LINZS25002 official point: 44° 40' 24.6238" S, 167° 55' 26.6376" E
        let latitude = -(44.0 + 40.0 / 60.0 + 24.6238 / 3600.0)
        let longitude = 167.0 + 55.0 / 60.0 + 26.6376 / 3600.0

        let nztm = NZTMConverter.fromGeographic(latitude: latitude, longitude: longitude)

        #expect(abs(nztm.easting - 1_197_666.98) < 0.01)
        #expect(abs(nztm.northing - 5_040_771.40) < 0.01)
    }

    @Test func convertsWellingtonBeehive() {
        let nztm = NZTMConverter.fromGeographic(latitude: -41.2784, longitude: 174.7767)

        #expect(abs(nztm.easting - 1_748_795.83) < 0.02)
        #expect(abs(nztm.northing - 5_428_814.90) < 0.02)
    }

    @Test func formatsWholeMetresAndCopyableString() {
        let coordinate = NZTMCoordinate(easting: 1_748_795.83, northing: 5_428_814.90)

        #expect(coordinate.formattedEasting == "1,748,796 mE")
        #expect(coordinate.formattedNorthing == "5,428,815 mN")
        #expect(coordinate.copyableString == "1748795.83, 5428814.90")
    }
}
