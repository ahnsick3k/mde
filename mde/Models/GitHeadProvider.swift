import Foundation

struct GitHeadProvider {
    var gitURL = URL(fileURLWithPath: "/usr/bin/git")

    private func run(_ arguments: [String], directory: URL) -> Data? {
        let process = Process()
        process.executableURL = gitURL
        process.arguments = arguments
        process.currentDirectoryURL = directory
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }

    func content(for fileURL: URL) -> Data? {
        // git reports the canonical (symlink-resolved) root, e.g. /private/var
        // for a file under /var, so resolve the file path the same way.
        let file = fileURL.standardizedFileURL.resolvingSymlinksInPath()
        let directory = file.deletingLastPathComponent()
        guard let rootData = run(["rev-parse", "--show-toplevel"], directory: directory),
              let rootString = String(data: rootData, encoding: .utf8) else { return nil }
        let root = URL(fileURLWithPath: rootString.trimmingCharacters(in: .newlines)).standardizedFileURL.resolvingSymlinksInPath().path
        let prefix = root == "/" ? "/" : root + "/"
        guard file.path.hasPrefix(prefix) else { return nil }
        let relative = String(file.path.dropFirst(prefix.count))
        guard !relative.isEmpty else { return nil }
        // The -- separator prevents a path beginning with '-' being parsed as an option.
        guard run(["ls-files", "--error-unmatch", "--", relative], directory: URL(fileURLWithPath: root)) != nil else { return nil }
        return run(["show", "HEAD:./" + relative], directory: URL(fileURLWithPath: root))
    }
}
