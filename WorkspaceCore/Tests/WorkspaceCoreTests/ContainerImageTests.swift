import XCTest
@testable import WorkspaceCore

final class ContainerImageTests: XCTestCase {
    func testEachLinuxSystemHasItsOwnBaseImageAndName() {
        let images = LinuxSystem.allCases.map { ContainerImage(system: $0) }
        XCTAssertEqual(Set(images.map(\.tag)).count, 4)
        XCTAssertEqual(images.map(\.system.baseImage),
                       ["debian:bookworm-slim", "debian:trixie-slim", "ubuntu:24.04", "ubuntu:26.04"])
        XCTAssertEqual(LinuxSystem.allCases.map(\.title),
                       ["Debian 12", "Debian 13", "Ubuntu 24.04 LTS", "Ubuntu 26.04 LTS"])
        XCTAssertEqual(LinuxSystem.ubuntu2404.id, "ubuntu-24.04")
    }
}
