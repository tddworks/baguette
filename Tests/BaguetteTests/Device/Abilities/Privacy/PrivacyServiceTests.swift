import Testing
@testable import BaguetteDevice

@Suite("PrivacyService")
struct PrivacyServiceTests {

    @Test func `should name every service an app's access can be set for`() {
        #expect(PrivacyService.allCases.map(\.rawValue) == [
            "all", "calendar", "camera", "contacts", "contacts-limited", "location", "location-always",
            "media-library", "microphone", "motion", "photos", "photos-add", "reminders", "siri",
        ])
    }

    @Test func `should find a service by its name`() throws {
        #expect(try PrivacyService(named: "photos-add") == .photosAdd)
    }

    @Test func `should say notifications can't be set, and why`() {
        #expect(throws: PrivacyError.unsupported(service: "notifications")) {
            try PrivacyService(named: "notifications")
        }
        #expect(PrivacyError.unsupported(service: "notifications").description
            == "notifications can't be set: simctl has no service for them, so answer the app's own prompt")
    }

    @Test func `should list the services when a name is none of them`() {
        #expect(throws: PrivacyError.unknown(service: "bogus")) { try PrivacyService(named: "bogus") }
        #expect(PrivacyError.unknown(service: "bogus").description.contains("bogus isn't a service; use one of all, calendar, camera"))
    }

    @Test func `should cover one service when one is named`() {
        #expect(PrivacyService.camera.members == [.camera])
    }

    @Test func `should cover every service at its fullest access when all is named`() {
        #expect(PrivacyService.all.members == [
            .calendar, .camera, .contacts, .locationAlways, .mediaLibrary, .microphone, .motion, .photos,
            .photosAdd, .reminders, .siri,
        ])
    }

    @Test func `should say what simctl said when a change fails`() {
        let output = """
            An error was encountered processing the command (domain=NSPOSIXErrorDomain, code=1):
            Simulator device failed to complete the requested operation.
            Operation not permitted
            Underlying error (domain=NSPOSIXErrorDomain, code=1):
            \tFailed to create TCC authorization record

            """
        #expect(PrivacyError.failed(service: .siri, status: 1, output: output).description
            == "siri: Simulator device failed to complete the requested operation. Operation not permitted")
    }

    @Test func `should name simctl's exit status when it failed without a word`() {
        #expect(PrivacyError.failed(service: .photos, status: 7, output: "").description
            == "photos: xcrun simctl privacy exited 7")
    }
}
