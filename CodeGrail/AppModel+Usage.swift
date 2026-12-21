import Foundation
import WorkspaceCore

extension AppModel {
    /// Reads the stats of all containers and VMs every 5 seconds, for the graphs and the data of the day.
    func watchUsage() {
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(5))
                guard let self else { return }
                await self.checkEditorAttention()
                guard var stats = await self.containers.stats() else { continue }
                // shortcut: a VM that does not answer once counts as stopped, so its data of the day can count twice. Keep its counters if this shows.
                for name in self.sessions.values.map(\.containerName) where TartVM.isVM(name) {
                    stats[name] = await self.vms.stats(name: name)
                }
                let wasRunning = !self.usage.samples.isEmpty
                self.usage.record(stats, day: ContainerUsage.day(of: .now))
                // With no container running, nothing changes, so the file is not written again.
                if wasRunning || !stats.isEmpty { try? self.usage.save() }
            }
        }
    }
}
