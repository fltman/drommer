import Foundation

/// What a Drömmer feature may need that doesn't come with the app (SIBLINGS "Det som kan behöva installeras"): one
/// register for `GET /api/v1/requirements`, the guide's section and Settings. The API never installs anything.
public struct Requirement: Sendable, Equatable {
    public enum Install: Sendable, Equatable {
        /// The person clicks in the app; the app (here macOS for it) fetches and checks it.
        case inApp(where: String)
        /// Installed outside the app; the steps, with fixed versions.
        case byUser(steps: [String], check: String?)
    }

    public var id: String
    public var name: String
    public var kind: String
    public var neededBy: [String]
    public var required: Bool
    public var license: (spdx: String, url: String)
    public var publisher: String
    public var url: String
    public var version: String
    public var checksum: String?
    public var checksumNote: String?
    public var install: Install
    public var whereItLives: String
    public var remove: String
    public var modes: [String]

    public static func == (a: Requirement, b: Requirement) -> Bool { a.id == b.id }

    public func json(installed: Bool?) -> [String: Any] {
        var source: [String: Any] = ["publisher": publisher, "url": url, "version": version]
        source["sha256"] = checksum ?? NSNull()
        if let checksumNote { source["sha256Note"] = checksumNote }
        let inst: [String: Any] = switch install {
        case .inApp(let w): ["how": "in_app", "where": w]
        case .byUser(let steps, let check): ["how": "by_user", "steps": steps, "check": check ?? NSNull()]
        }
        return ["id": id, "name": name, "kind": kind, "neededBy": neededBy, "required": required, "installed": installed ?? NSNull(),
                "license": ["spdx": license.spdx, "url": license.url], "source": source, "install": inst,
                "where": whereItLives, "remove": remove, "modes": modes, "debugOnly": false]
    }
}

public enum Requirements {
    static func appleSpeech(_ code: String, _ language: String) -> Requirement {
        Requirement(id: "apple-speech-\(code)", name: "Apple on-device speech model (\(language))", kind: "model",
                    neededBy: ["Listen (voice) in \(language) talks"], required: false,
                    license: ("LicenseRef-Apple-macOS", "https://www.apple.com/legal/sla/"),
                    publisher: "Apple, part of macOS", url: "https://developer.apple.com/documentation/speech/speechanalyzer", version: "macOS 27",
                    checksum: nil, checksumNote: "not published by the source; macOS downloads and checks its own speech assets",
                    install: .inApp(where: "Settings › Speech › Download"), whereItLives: "managed by macOS (shared with the system's own speech features)",
                    remove: "macOS removes speech assets it no longer needs", modes: ["local"])
    }

    /// Every entry; `installed` is filled in by the app where it can tell.
    public static let all: [Requirement] = [
        appleSpeech("en-US", "English"),
        appleSpeech("sv-SE", "Swedish"),
        Requirement(id: "relay", name: "Your own phone relay", kind: "tool",
                    neededBy: ["Connect Phone…", "audience polls (Open Voting)"], required: false,
                    license: ("MIT", "https://opensource.org/license/mit"),
                    publisher: "Drömmer (relay/ in Drömmer's source)", url: "relay/README.md in Drömmer's source", version: "the relay of the same Drömmer version",
                    checksum: nil, checksumNote: "the relay is built from Drömmer's own source at the same commit; its dependencies are pinned in relay/package-lock.json",
                    install: .byUser(steps: [
                        "On a server you run, with HTTPS in front: install Node.js 22 LTS or later from nodejs.org.",
                        "Copy relay/ from Drömmer's source at the same version, then run `npm ci` in it (the lock file pins every dependency).",
                        "Start it with a server key of at least 32 characters: `RELAY_SECRET=<key> PORT=4320 npm start` (it listens on 127.0.0.1; put HTTPS in front).",
                        "In Drömmer › Settings › Phone, enter the relay's https address and the same key.",
                    ], check: "curl -s https://<your relay>/health   →   {\"ok\":true}"),
                    whereItLives: "on your server, in the folder you copied relay/ to", remove: "stop it and delete the folder", modes: ["phone", "polls"]),
    ]
}
