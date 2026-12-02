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
                    install: .inApp(where: "Settings › Speech › Download Apple's … Speech Model"), whereItLives: "managed by macOS (shared with the system's own speech features)",
                    remove: "macOS removes speech assets it no longer needs", modes: ["local"])
    }

    /// Every entry; `installed` is filled in by the app where it can tell.
    public static let all: [Requirement] = [
        appleSpeech("en-US", "English"),
        appleSpeech("sv-SE", "Swedish"),
        Requirement(id: "relay", name: "Your own phone relay", kind: "tool",
                    neededBy: ["Connect Phone…", "audience polls (Open Voting)"], required: false,
                    license: ("MIT", "https://opensource.org/license/mit"),
                    publisher: "Drömmer (relay/ in Drömmer's source)", url: "relay/README.md in Drömmer's source", version: "the relay of the same Drömmer version (Node.js 26.13.1, ws 8.21.3, Caddy 2.11.9)",
                    checksum: nil, checksumNote: "the relay is built from Drömmer's own source at the same commit; its dependencies are pinned in relay/package-lock.json",
                    install: .byUser(steps: [
                        "Get relay/ from Drömmer's source, only that folder: `git clone --depth 1 --filter=blob:none --sparse https://github.com/fltman/drommer.git drommer-src`, then `git -C drommer-src sparse-checkout set relay`; follow its README (its Quick start; the same text is GET /drommer/relay-setup): Linux or a VPS with compose, or a Mac with launchd; Node.js 26.13.1 and Caddy 2.11.9, each checked against its published sum or image digest.",
                        "Copy relay/ to the server and run `npm ci --omit=dev` in it: the lock file allows only ws 8.21.3.",
                        "Make .env with RELAY_SECRET from `openssl rand -hex 32` (mode 600, never printed) and RELAY_DOMAIN, then start it behind Caddy; the relay's own port 4320 is never opened to the outside.",
                        "In Drömmer › Settings › Relay, the user enters the relay's https address, pastes the key themselves and presses Test Connection.",
                    ], check: "curl -sS https://<your relay>/health   →   {\"ok\":true}"),
                    whereItLives: "on your server, in the folder you copied relay/ to", remove: "stop it and delete the folder", modes: ["phone", "polls"]),
        Requirement(id: "sms-bridge", name: "Audience SMS through your relay", kind: "service",
                    neededBy: ["audience SMS (the SMS switch in the presenter window)"], required: false,
                    license: ("MIT", "https://opensource.org/license/mit"),
                    publisher: "Drömmer (relay/ in Drömmer's source) and an SMS provider of your choice", url: "relay/README.md in Drömmer's source, \"Audience SMS\"", version: "the relay of the same Drömmer version",
                    checksum: nil, checksumNote: "part of the relay; the SMS provider is a service, not software",
                    install: .byUser(steps: [
                        "Have the relay running first (requirement relay).",
                        "Add SMS_KEY to the relay's .env with `openssl rand -hex 32` (never printed) and restart the relay.",
                        "At an SMS provider that forwards incoming texts to a web address (46elks does; it costs money), the user sets the number's incoming address to https://<your relay>/sms/in/<SMS_KEY>.",
                        "In Drömmer › Settings › Relay, under Audience SMS, SMS bridge address, the user enters https://<your relay>/sms/next/<SMS_KEY>.",
                    ], check: "curl -s -o /dev/null -w '%{http_code}' https://<your relay>/sms/next/<SMS_KEY>   →   200"),
                    whereItLives: "in the same relay, turned on by SMS_KEY in its .env; the number lives at your SMS provider",
                    remove: "take SMS_KEY out of .env, restart the relay, and remove the webhook at your SMS provider", modes: ["sms"]),
    ]
}
