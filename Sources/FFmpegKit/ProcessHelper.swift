import Foundation

/// 同步执行外部进程并收集输出（用于 -version / ffprobe 等短命令）。
///  pipes 用 readabilityHandler 异步排空，避免缓冲区写满导致死锁。
public enum ProcessHelper {
    public struct Result {
        public let status: Int32
        public let stdout: Data
        public let stderr: Data
        public var stdoutText: String { String(data: stdout, encoding: .utf8) ?? "" }
        public var stderrText: String { String(data: stderr, encoding: .utf8) ?? "" }
    }

    public enum RunError: LocalizedError {
        case launchFailed(String)
        case timedOut

        public var errorDescription: String? {
            switch self {
            case .launchFailed(let msg): return "进程启动失败：\(msg)"
            case .timedOut: return "进程执行超时"
            }
        }
    }

    public static func run(executable: URL, arguments: [String], timeout: TimeInterval = 60) throws -> Result {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let outPipe = Pipe(), errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice

        let lock = NSLock()
        var outData = Data(), errData = Data()
        outPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            lock.lock(); outData.append(d); lock.unlock()
        }
        errPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            lock.lock(); errData.append(d); lock.unlock()
        }

        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }

        do { try process.run() } catch {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            throw RunError.launchFailed(error.localizedDescription)
        }

        if done.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            _ = done.wait(timeout: .now() + 5)
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            throw RunError.timedOut
        }
        // 收尾：等待 readabilityHandler 把剩余数据读完
        Thread.sleep(forTimeInterval: 0.02)
        outPipe.fileHandleForReading.readabilityHandler = nil
        errPipe.fileHandleForReading.readabilityHandler = nil
        lock.lock(); let o = outData; let e = errData; lock.unlock()
        return Result(status: process.terminationStatus, stdout: o, stderr: e)
    }
}