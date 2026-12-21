import Foundation

/// The size of the disk of a VM, from `tart list`, in bytes.
public struct VMDisk: Equatable, Sendable {
    /// The space that the disk uses on the Mac.
    public let usedBytes: Int64
    /// The size of the disk in the VM.
    public let sizeBytes: Int64
}

extension TartVM {
    /// Prints five numbers: the CPU use, where 1 is one full CPU, the memory of the VM, the memory in use,
    /// and the bytes that the network interfaces received and sent since the boot.
    static let statsScript = """
        ps -A -o %cpu= | awk '{s+=$1} END {print s/100}'
        sysctl -n hw.memsize
        vm_stat | awk '/page size of/ {p=$8} /Pages active/ {a=$3} /Pages wired/ {w=$4} /occupied by compressor/ {c=$5} END {printf "%.0f\\n", (a+w+c)*p}'
        netstat -ibn | awk '$1 ~ /^en/ && $3 ~ /^<Link/ {r+=$7; s+=$10} END {printf "%.0f\\n%.0f\\n", r, s}'
        """

    /// The resource use of a running VM, read in the VM by its guest agent, or `nil` when the VM does not answer.
    public func stats(name: String) async -> ContainerStats? {
        guard let result = try? await runner.run(Self.tool, ["exec", name, "/bin/sh", "-c", Self.statsScript]),
              result.succeeded else { return nil }
        return Self.parseStats(result.output)
    }

    static func parseStats(_ output: String) -> ContainerStats? {
        let values = output.split(whereSeparator: \.isNewline).compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard values.count == 5 else { return nil }
        return ContainerStats(cpu: values[0], memoryBytes: Int64(values[2]), memoryLimitBytes: Int64(values[1]),
                              receivedBytes: Int64(values[3]), sentBytes: Int64(values[4]))
    }

    /// The disk of the VM with this name, or `nil` when it does not exist or Tart fails.
    public func disk(name: String) async -> VMDisk? {
        guard let result = try? await runner.run(Self.tool, ["list", "--source", "local", "--format", "json"]), result.succeeded else { return nil }
        // Tart gives the sizes in whole GB.
        struct Entry: Decodable { let Name: String; let Size: Int64; let Disk: Int64 }
        let gigabyte: Int64 = 1_000_000_000
        return (try? JSONDecoder().decode([Entry].self, from: Data(result.output.utf8)))?
            .first { $0.Name == name }
            .map { VMDisk(usedBytes: $0.Size * gigabyte, sizeBytes: $0.Disk * gigabyte) }
    }
}
