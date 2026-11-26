// Whether this Mac's screen is locked (the session's own flag): prints "locked" or "open", exit 0 either way. For the
// GUI runs' wait (a locked screen lets no app come to the front); it reads only, and changes nothing.
import CoreGraphics
import Foundation
let session = CGSessionCopyCurrentDictionary() as? [String: Any]
print((session?["CGSSessionScreenIsLocked"] as? Bool) == true ? "locked" : "open")
