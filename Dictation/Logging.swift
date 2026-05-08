import Foundation
import os.log

private let appLog = OSLog(subsystem: "com.adharsh.Dictation", category: "app")

func log(_ message: @autoclosure () -> String, file: String = #file, line: Int = #line) {
    let name = (file as NSString).lastPathComponent
    let composed = "[\(name):\(line)] \(message())"
    print(composed)                          // local stdout when run via Terminal
    os_log("%{public}@", log: appLog, type: .default, composed)  // Console.app / log show
}
