import Testing
@testable import BaguetteDeviceFamilies

@Suite("Digitizer transducer")
struct IOHIDDigitizerTransducerTests {

    @Test func `should hold several fingers under a hand, as IOKit reports a multi-finger touch`() {
        #expect(IOHIDDigitizerDispatch.Transducer.holding(fingers: 3) == .hand)
        #expect(IOHIDDigitizerDispatch.Transducer.hand.rawValue == 3)
    }

    @Test func `should hold a lone finger under a finger, as a tap always has`() {
        #expect(IOHIDDigitizerDispatch.Transducer.holding(fingers: 1) == .finger)
        #expect(IOHIDDigitizerDispatch.Transducer.finger.rawValue == 2)
    }
}
