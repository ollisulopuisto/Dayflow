// Prints how many normal windows the process with the given ID has on screen.
import CoreGraphics
import Foundation

let pid = Int(CommandLine.arguments[1])!
let listed = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
let windows = (listed as? [[String: Any]] ?? []).filter {
  $0[kCGWindowOwnerPID as String] as? Int == pid && $0[kCGWindowLayer as String] as? Int == 0
}
print(windows.count)
