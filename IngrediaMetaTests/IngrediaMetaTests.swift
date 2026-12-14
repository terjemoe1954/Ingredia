import Testing
import MWDATCore
import MWDATCamera
import MWDATMockDevice
@testable import Ingredia

struct MetaSDKLinkTests {
    @Test
    func exactSDKTypesAreAvailable() {
        #expect(MockDeviceKitConfig().initiallyRegistered)
        #expect(StreamConfiguration(videoCodec: .raw, resolution: .medium, frameRate: 7).frameRate == 7)
    }
}
