import Foundation
import Combine

public enum JobStatus: String, Sendable {
    case queued, running, succeeded, failed, cancelled

    public var label: String {
        switch self {
        case .queued: return "排队中"
        case .running: return "执行中"
        case .succeeded: return "已完成"
        case .failed: return "失败"
        case .cancelled: return "已取消"
        }
    }
    public var isFinished: Bool { self == .succeeded || self == .failed || self == .cancelled }
}

public final class Job: Identifiable, ObservableObject {
    public let id = UUID()
    public let title: String
    public let plan: PlannedCommand
    public let createdAt = Date()

    @Published public var status: JobStatus = .queued
    @Published public var progress: Double = 0
    @Published public var log: String = ""
    @Published public var errorSummary: String?
    @Published public var finishedAt: Date?

    public var outputURL: URL { plan.outputURL }
    public var displayCommand: String { plan.displayString }

    fileprivate var cancelRequested = false

    init(title: String, plan: PlannedCommand) {
        self.title = title
        self.plan = plan
    }
}

/// 串行任务队列：进度来自 ffmpeg `-progress pipe:1`，日志来自 stderr。
@MainActor
public final class JobQueue: ObservableObject {
    @Published public private(set) var jobs: [Job] = []
    private var isProcessing = false
    private var currentProcess: Process?
    private var currentJobID: UUID?
    private var tools: FFmpegTools

    public init(tools: FFmpegTools) {
        self.tools = tools
    }

    public func updateTools(_ newTools: FFmpegTools) {
        tools = newTools
    }

    public var activeJob: Job? {
        jobs.first { $0.status == .running } ?? jobs.first { $0.status == .queued }
    }
    public var runningCount: Int {
        jobs.filter { !$0.status.isFinished }.count
    }

    public func enqueue(title: String, plan: PlannedCommand) -> Job {
        let job = Job(title: title, plan: plan)
        jobs.insert(job, at: 0)
        pump()
        return job
    }

    public func cancel(_ job: Job) {
        guard !job.status.isFinished else { return }
        job.cancelRequested = true
        if job.status == .queued {
            job.status = .cancelled
            job.finishedAt = Date()
        } else if currentJobID == job.id {
            currentProcess?.terminate()
        }
    }

    public func clearFinished() {
        jobs.removeAll { $0.status.isFinished }
    }

    private func pump() {
        guard !isProcessing else { return }
        guard let next = jobs.last(where: { $0.status == .queued }) else { return }
        isProcessing = true
        Task { [weak self] in
            await self?.process(next)
            self?.isProcessing = false
            self?.pump()
        }
    }

    private func process(_ job: Job) async {
        job.status = .running
        job.progress = 0
        currentJobID = job.id

        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("FFmpegGUI/\(job.id.uuidString)", isDirectory: true)
        try? fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        // 物化临时文件与占位符
        var tokenPaths: [String: String] = [:]
        for (token, spec) in job.plan.tempSpecs {
            switch spec {
            case .concatList(let urls):
                let file = tempDir.appendingPathComponent("concat.txt")
                let content = urls.map { url in
                    "file '" + url.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
                }.joined(separator: "\n")
                do { try content.write(to: file, atomically: true, encoding: .utf8) }
                catch {
                    job.status = .failed
                    job.errorSummary = "无法写入拼接列表：\(error.localizedDescription)"
                    job.finishedAt = Date()
                    return
                }
                tokenPaths[token] = file.path
            case .scratch(let ext):
                tokenPaths[token] = tempDir.appendingPathComponent("intermediate.\(ext)").path
            }
        }

        let weights = job.plan.stepWeights
        let totalWeight = max(0.0001, weights.reduce(0, +))
        var completedWeight = 0.0

        for (index, step) in job.plan.steps.enumerated() {
            if job.cancelRequested { break }
            let args = step.map { arg -> String in
                var a = arg
                for (token, path) in tokenPaths {
                    a = a.replacingOccurrences(of: "{\(token)}", with: path)
                }
                return a
            }
            let weight = index < weights.count ? weights[index] : 1.0
            let base = completedWeight
            let estimated = job.plan.estimatedDuration

            appendLog(job, "$ ffmpeg " + args.map { PlannedCommand.shellQuote($0) }.joined(separator: " ") + "\n")

            let status = await runStep(job: job, args: args) { fraction in
                guard estimated > 0 else { return }
                let overall = (base + fraction * weight) / totalWeight
                job.progress = min(0.999, max(job.progress, overall))
            }

            if job.cancelRequested {
                job.status = .cancelled
                job.finishedAt = Date()
                try? fm.removeItem(at: job.outputURL)
                currentProcess = nil
                currentJobID = nil
                return
            }
            guard status == 0 else {
                job.status = .failed
                job.errorSummary = Self.extractError(from: job.log)
                job.finishedAt = Date()
                try? fm.removeItem(at: job.outputURL)
                currentProcess = nil
                currentJobID = nil
                return
            }
            completedWeight += weight
            job.progress = min(0.999, completedWeight / totalWeight)
        }

        if job.cancelRequested {
            job.status = .cancelled
            try? fm.removeItem(at: job.outputURL)
        } else {
            job.status = .succeeded
            job.progress = 1
        }
        job.finishedAt = Date()
        currentProcess = nil
        currentJobID = nil
    }

    /// 执行单个 ffmpeg 步骤；进度回调在主线程触发
    private func runStep(job: Job, args: [String], onProgress: @escaping (Double) -> Void) async -> Int32 {
        await withCheckedContinuation { (continuation: CheckedContinuation<Int32, Never>) in
            let process = Process()
            process.executableURL = self.tools.ffmpeg
            process.arguments = args
            process.standardInput = FileHandle.nullDevice
            let outPipe = Pipe(), errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe

            let estimated = job.plan.estimatedDuration
            // readabilityHandler 在管道自己的串行队列上触发，用引用类型缓冲避免捕获 var 的并发告警
            final class LineBuffer: @unchecked Sendable { var text = "" }
            let lineBuffer = LineBuffer()

            outPipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty { handle.readabilityHandler = nil; return }
                guard let chunk = String(data: data, encoding: .utf8) else { return }
                lineBuffer.text += chunk
                while let nl = lineBuffer.text.firstIndex(of: "\n") {
                    let line = String(lineBuffer.text[lineBuffer.text.startIndex..<nl])
                    lineBuffer.text = String(lineBuffer.text[lineBuffer.text.index(after: nl)...])
                    Self.parseProgressLine(line, estimated: estimated) { fraction in
                        DispatchQueue.main.async { onProgress(fraction) }
                    }
                }
            }
            errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                if data.isEmpty { handle.readabilityHandler = nil; return }
                guard let chunk = String(data: data, encoding: .utf8), !chunk.isEmpty else { return }
                DispatchQueue.main.async { self?.appendLog(job, chunk) }
            }

            process.terminationHandler = { proc in
                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil
                continuation.resume(returning: proc.terminationStatus)
            }

            do {
                try process.run()
                self.currentProcess = process
            } catch {
                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil
                self.appendLog(job, "启动失败：\(error.localizedDescription)\n")
                continuation.resume(returning: -1)
            }
        }
    }

    private func appendLog(_ job: Job, _ text: String) {
        job.log += text
        if job.log.count > 120_000 {
            job.log = String(job.log.suffix(100_000))
        }
    }

    /// 解析 -progress 输出行：out_time_us / out_time / progress=end
    nonisolated static func parseProgressLine(_ line: String, estimated: Double, report: (Double) -> Void) {
        let parts = line.split(separator: "=", maxSplits: 1)
        guard parts.count == 2 else { return }
        let key = parts[0].trimmingCharacters(in: .whitespaces)
        let value = parts[1].trimmingCharacters(in: .whitespaces)
        switch key {
        case "out_time_us":
            if let us = Double(value), estimated > 0, us >= 0 {
                report(min(1.0, us / 1_000_000 / estimated))
            }
        case "out_time":
            if estimated > 0, let seconds = parseTimecode(value) {
                report(min(1.0, seconds / estimated))
            }
        case "progress":
            if value == "end" { report(1.0) }
        default:
            break
        }
    }

    nonisolated static func parseTimecode(_ tc: String) -> Double? {
        let comps = tc.split(separator: ":")
        guard comps.count == 3,
              let h = Double(comps[0]), let m = Double(comps[1]), let s = Double(comps[2]) else { return nil }
        return h * 3600 + m * 60 + s
    }

    nonisolated static func extractError(from log: String) -> String {
        let lines = log.split(separator: "\n").map(String.init)
        let keywords = ["Error", "Invalid", "failed", "No such", "Unable", "Cannot", "Unknown", "not found", "Impossible"]
        let hits = lines.filter { line in keywords.contains(where: { line.contains($0) }) }
        let picked = hits.isEmpty ? Array(lines.suffix(6)) : Array(hits.suffix(6))
        return picked.joined(separator: "\n")
    }
}