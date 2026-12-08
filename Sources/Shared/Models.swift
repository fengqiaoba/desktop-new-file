import Darwin
import Foundation

struct FileType: Codable, Hashable {
    let id: String
    let name: String
    let `extension`: String
    let baseName: String
    let symbol: String
    let requiresBundle: String?
}

struct NewFileSettings: Codable {
    var enabledTypeIDs: [String]
    var openAfterCreation: Bool

    static func defaults(types: [FileType]) -> NewFileSettings {
        NewFileSettings(enabledTypeIDs: types.map(\.id), openAfterCreation: false)
    }
}

enum SharedData {
    static var userHomeDirectory: URL {
        if let entry = getpwuid(getuid()), let path = entry.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: path), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    static func loadTypes(bundle: Bundle = .main) -> [FileType] {
        guard let url = bundle.url(forResource: "FileTypes", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let types = try? JSONDecoder().decode([FileType].self, from: data) else {
            return []
        }
        return types
    }

    static var settingsURL: URL {
        userHomeDirectory
            .appendingPathComponent("Desktop", isDirectory: true)
            .appendingPathComponent(".desktop-new-file-settings.json")
    }

    static func loadSettings(types: [FileType]) -> NewFileSettings {
        guard let data = NSData(contentsOf: settingsURL),
              let value = try? JSONDecoder().decode(NewFileSettings.self, from: data as Data) else {
            return .defaults(types: types)
        }
        return value
    }

    static func saveSettings(_ settings: NewFileSettings) throws {
        let data = try JSONEncoder.pretty.encode(settings)
        guard (data as NSData).write(to: settingsURL, atomically: true) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}

private extension JSONEncoder {
    static var pretty: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}
