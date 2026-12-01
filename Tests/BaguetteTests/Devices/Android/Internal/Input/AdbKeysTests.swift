import Foundation
import Testing
@testable import Baguette
@testable import BaguetteDeviceFamilies
@testable import BaguetteDevice

/// An Android device's buttons and keyboard through `adb shell input` —
/// with adb's child process stood in for.
@Suite("AdbKeys")
struct AdbKeysTests {
    private func press(_ keys: AdbKeys, _ name: String, seconds: Double = 0) -> Bool {
        keys.buttons.button(named: name)?.press(holding: Hold(seconds: seconds)) ?? false
    }

    private func keys(_ fake: FakeDevicectl) -> AdbKeys {
        AdbKeys(serial: "emulator-5554",
                adb: AndroidTool(executable: URL(fileURLWithPath: "/opt/homebrew/bin/adb"), makeSubprocess: fake.make))
    }

    @Test func `should press a button as its key event`() {
        let fake = FakeDevicectl()

        #expect(press(keys(fake), "back"))

        #expect(fake.arguments == [["-s", "emulator-5554", "shell", "input", "keyevent", "4"]])
    }

    @Test func `should hold a button as a long press`() {
        let fake = FakeDevicectl()

        #expect(press(keys(fake), "power", seconds: 1))

        #expect(fake.arguments == [["-s", "emulator-5554", "shell", "input", "keyevent", "--longpress", "26"]])
    }

    @Test func `should lay out Android's body buttons, then its navigation bar's`() {
        let layout = keys(FakeDevicectl()).buttons

        #expect(layout.buttons.map(\.name)
            == ["power", "volume-up", "volume-down", "home", "back", "app-switcher", "lock"])
        #expect(layout.buttons.map(\.placement) == [.body, .body, .body, .toolbar, .toolbar, .toolbar, .toolbar])
    }

    @Test(arguments: [
        ("power", "26"), ("volume-up", "24"), ("volume-down", "25"),
        ("home", "3"), ("back", "4"), ("app-switcher", "187"), ("lock", "26"),
    ])
    func `should press each of Android's buttons as its key code`(name: String, code: String) {
        let fake = FakeDevicectl()

        #expect(press(keys(fake), name))

        #expect(fake.arguments == [["-s", "emulator-5554", "shell", "input", "keyevent", code]])
    }

    @Test func `should type a key as its key event`() {
        let fake = FakeDevicectl()

        #expect(keys(fake).key(KeyboardKey(hidUsage: HIDUsage(page: 7, usage: 0x04)), modifiers: [], duration: 0))

        #expect(fake.arguments == [["-s", "emulator-5554", "shell", "input", "keyevent", "29"]])
    }

    @Test func `should type a key with its modifiers as one key combination`() {
        let fake = FakeDevicectl()

        #expect(keys(fake).key(KeyboardKey(hidUsage: HIDUsage(page: 7, usage: 0x04)), modifiers: [.shift], duration: 0))

        #expect(fake.arguments == [["-s", "emulator-5554", "shell", "input", "keycombination", "59", "29"]])
    }

    @Test func `should type text in one input command, its spaces as %s`() {
        let fake = FakeDevicectl()

        #expect(keys(fake).type("hi there"))

        #expect(fake.arguments == [["-s", "emulator-5554", "shell", "input", "text", "hi%sthere"]])
    }

    @Test func `should keep the device's shell from reading what is typed`() {
        let fake = FakeDevicectl()

        _ = keys(fake).type("a&b'c")

        #expect(fake.arguments == [["-s", "emulator-5554", "shell", "input", "text", #"a\&b\'c"#]])
    }

    @Test func `should refuse a key Android has no code for`() {
        let fake = FakeDevicectl()

        #expect(!keys(fake).key(KeyboardKey(hidUsage: HIDUsage(page: 7, usage: 0xFF)), modifiers: [], duration: 0))
        #expect(fake.arguments.isEmpty)
    }

    @Test func `should report a key adb couldn't send`() {
        let fake = FakeDevicectl()
        fake.status = 1

        #expect(!press(keys(fake), "home"))
    }
}
