// The physical footprint of a process (what Activity Monitor calls Memory), from proc_pid_rusage: no task port, so
// it needs no debugging rights.   footprint <pid>   → "412.3 MB"
import Darwin
import Foundation
guard CommandLine.arguments.count == 2, let pid = Int32(CommandLine.arguments[1]) else { print("usage: footprint <pid>"); exit(2) }
var info = rusage_info_v4()
let r = withUnsafeMutablePointer(to: &info) { p in
    p.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
}
guard r == 0 else { print("?"); exit(3) }
print(String(format: "%.1f MB", Double(info.ri_phys_footprint) / 1_048_576))
