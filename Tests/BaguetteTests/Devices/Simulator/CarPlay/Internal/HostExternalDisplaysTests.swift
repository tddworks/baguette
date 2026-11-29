import Testing
import Foundation
import Mockable
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// Host External Displays enablement: ask the panel whether CarPlay is
/// attached first; only attach when it isn't; a second call is a no-op
/// against the attached end state.
@Suite("HostExternalDisplays")
struct HostExternalDisplaysTests {

    @Test func `should leave the panel alone when enabling CarPlay and a car is already attached`() throws {
        let panel = MockExternalDisplayPanel()
        given(panel).hasCarPlay.willReturn(true)
        given(panel).enableCarPlay().willReturn()
        let external = HostExternalDisplays(panel: panel)

        #expect(external.isCarPlayConnected)
        try external.enableCarPlay()
        verify(panel).enableCarPlay().called(0)
        #expect(external.isCarPlayConnected)
    }

    @Test func `should attach once and report CarPlay connected when enabling it`() throws {
        let panel = MockExternalDisplayPanel()
        let state = AttachedState()
        given(panel).hasCarPlay.willProduce { state.attached }
        given(panel).enableCarPlay().willProduce { state.attached = true }
        let external = HostExternalDisplays(panel: panel)

        #expect(!external.isCarPlayConnected)
        try external.enableCarPlay()
        #expect(external.isCarPlayConnected)
        verify(panel).enableCarPlay().called(1)

        try external.enableCarPlay()
        verify(panel).enableCarPlay().called(1)
    }

    @Test func `should report CarPlay connected after attaching when the panel still can't tell`() throws {
        let panel = MockExternalDisplayPanel()
        given(panel).hasCarPlay.willReturn(false)
        given(panel).enableCarPlay().willReturn()
        let external = HostExternalDisplays(panel: panel)

        try external.enableCarPlay()
        #expect(external.isCarPlayConnected)
        try external.enableCarPlay()
        verify(panel).enableCarPlay().called(1)
    }

    /// Enabling is guarded by the probe, and rightly so — attaching when
    /// CarPlay is already on would tear down a working display.
    /// Reattaching is the opposite request: the caller is saying "what's
    /// there is no good". A screen can be attached with nothing drawn
    /// behind it, which is precisely the state that needs the cycle, and
    /// precisely the state where the probe says "already connected,
    /// nothing to do". So reattach must not consult it.
    @Test func `should cycle the panel when reattaching CarPlay even if a car is already attached`() throws {
        let panel = MockExternalDisplayPanel()
        given(panel).hasCarPlay.willReturn(true)
        given(panel).recoverCarPlay().willReturn()
        let external = HostExternalDisplays(panel: panel)

        #expect(external.isCarPlayConnected)
        try external.reattachCarPlay()

        verify(panel).recoverCarPlay().called(1)
        verify(panel).enableCarPlay().called(0)
    }

    @Test func `should cycle the panel when reattaching CarPlay on a device with no external display`() throws {
        let panel = MockExternalDisplayPanel()
        given(panel).hasCarPlay.willReturn(false)
        given(panel).recoverCarPlay().willReturn()
        let external = HostExternalDisplays(panel: panel)

        try external.reattachCarPlay()

        verify(panel).recoverCarPlay().called(1)
    }

    private final class AttachedState: @unchecked Sendable {
        var attached = false
    }
}
