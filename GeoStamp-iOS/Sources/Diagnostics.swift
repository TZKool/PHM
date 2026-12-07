import Foundation
import Darwin

/// 轻量诊断日志：把每个关键步骤追加到 Documents/breadcrumb.log。
///
/// 闪退排查里最难受的是「不知道死在哪一步」——尤其 LiveContainer 这类容器环境，
/// 系统日志拿不到，只能靠应用自己留面包屑。日志只记录步骤与尺寸，不含照片内容与 Key。
enum Diagnostics {

    private static let lock = NSLock()

    static var logURL: URL? {
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        return dir.appendingPathComponent("breadcrumb.log")
    }

    static func log(_ tag: String, _ detail: String = "") {
        let line = "[\(stamp())] \(tag) \(detail)\n"
        guard let url = logURL else { return }
        lock.lock()
        defer { lock.unlock() }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }

    static func tail(maxLines: Int = 160) -> String {
        guard let url = logURL, let text = try? String(contentsOf: url, encoding: .utf8) else {
            return "暂无诊断记录"
        }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        return lines.suffix(maxLines).joined(separator: "\n")
    }

    static func clear() {
        guard let url = logURL else { return }
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: url)
    }

    /// 内存概览，便于判断是否被系统因内存压力杀掉（jetsam）。
    static func memorySummary() -> String {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { ptr -> kern_return_t in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return "内存未知" }
        let used = Double(info.resident_size) / 1024 / 1024
        let total = Double(ProcessInfo.processInfo.physicalMemory) / 1024 / 1024
        return String(format: "内存 已用 %.0fMB / 设备 %.0fMB", used, total)
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss.SSS"
        return f.string(from: Date())
    }
}