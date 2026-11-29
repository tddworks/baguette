import Testing
@testable import BaguetteDeviceFamilies

/// The guest's `launchctl list`: `<pid or -> <last exit> <label>` per job;
/// app jobs are labelled `UIKitApplication:<bundle id>[<instance>]…`.
@Suite("GuestJobs")
struct GuestJobsTests {

    private let listing = """
        PID\tStatus\tLabel
        47913\t0\tcom.apple.CarPlayApp
        -\t0\tcom.apple.carkitd
        12\t-15\tUIKitApplication:com.apple.CarPlayWallpaper[686a][rb-legacy]
        -\t0\tUIKitApplication:com.apple.Maps[1a2b][rb-legacy]
        """

    @Test func `should see an app running when launchd lists a pid for its app job`() {
        #expect(GuestJobs(listing: listing).isAppRunning("com.apple.CarPlayWallpaper"))
    }

    @Test func `should see an app stopped when its app job has no pid`() {
        #expect(!GuestJobs(listing: listing).isAppRunning("com.apple.Maps"))
    }

    @Test func `should not mistake an app whose bundle id only starts with the name for it`() {
        #expect(!GuestJobs(listing: listing).isAppRunning("com.apple.CarPlay"))
    }
}
