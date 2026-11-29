import Foundation

struct HostCarPreferences: CarPreferences {
    func read(phone: String) -> CarPlayPreference? {
        guard let data = UserDefaults.standard.data(forKey: "baguette.carplay.receiver." + phone) else { return nil }
        return try? JSONDecoder().decode(CarPlayPreference.self, from: data)
    }
    func save(_ preference: CarPlayPreference, phone: String) {
        guard let data = try? JSONEncoder().encode(preference) else { return }
        UserDefaults.standard.set(data, forKey: "baguette.carplay.receiver." + phone)
    }
}
