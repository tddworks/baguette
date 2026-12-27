import ArgumentParser
import BaguetteDevice
import BaguetteDeviceFamilies
import Foundation

/// `baguette privacy <grant|revoke|reset|services> --udid <UDID> …`
///
/// Sets what an app may reach before a test runs, without tapping through
/// its prompts. Each change answers with one JSON line.
struct PrivacyCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "privacy",
        abstract: "Grant, revoke or reset an app's access to photos, the camera, location and more",
        subcommands: [Grant.self, Revoke.self, Reset.self, Services.self]
    )

    struct ServiceOption: ParsableArguments {
        @Option(
            help: "What the app may reach: photos, camera, location, … or all (`privacy services` lists them)",
            transform: { try PrivacyService(named: $0) })
        var service: PrivacyService
    }

    struct Grant: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Let an app use a service without asking")
        @OptionGroup var options: DeviceOption
        @OptionGroup var what: ServiceOption
        @Option(help: "The app's bundle identifier") var bundleId: String

        func run() async throws {
            try await PrivacyCommand.change("grant", what.service, for: bundleId, on: options) {
                try await $0.grant(what.service, to: bundleId)
            }
        }
    }

    struct Revoke: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Deny an app a service, as if the user said no")
        @OptionGroup var options: DeviceOption
        @OptionGroup var what: ServiceOption
        @Option(help: "The app's bundle identifier") var bundleId: String

        func run() async throws {
            try await PrivacyCommand.change("revoke", what.service, for: bundleId, on: options) {
                try await $0.revoke(what.service, from: bundleId)
            }
        }
    }

    struct Reset: AsyncParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Make an app ask again when it next needs a service")
        @OptionGroup var options: DeviceOption
        @OptionGroup var what: ServiceOption
        @Option(help: "The app's bundle identifier") var bundleId: String

        func run() async throws {
            try await PrivacyCommand.change("reset", what.service, for: bundleId, on: options) {
                try await $0.reset(what.service, for: bundleId)
            }
        }
    }

    struct Services: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "List the services an app's access can be set for")
        @OptionGroup var options: DeviceOption
        @Flag(help: "Answer as JSON, with the actions and what can't be set") var json = false

        func run() throws {
            _ = try options.require(.privacy)
            let services = PrivacyService.allCases.map(\.rawValue)
            guard json else { return services.forEach(say) }
            try PrivacyCommand.answer([
                "services": services, "actions": ["grant", "revoke", "reset"],
                "unsupported": PrivacyService.unsupported,
            ])
        }
    }

    private static func change(
        _ action: String, _ service: PrivacyService, for bundleID: String, on options: DeviceOption,
        _ body: (any Privacy) async throws -> Void
    ) async throws {
        let privacy = try options.require(.privacy).role
        do { try await body(privacy) } catch {
            tell("privacy \(action) failed: \(error)")
            throw ExitCode.failure
        }
        try answer(["ok": true, "action": action, "service": service.rawValue, "bundleId": bundleID])
    }

    private static func answer(_ object: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        say(String(decoding: data, as: UTF8.self))
    }
}
