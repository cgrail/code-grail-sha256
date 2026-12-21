import XCTest
@testable import WorkspaceCore

final class StartProgressTests: XCTestCase {
    func testStepLabelsCountAllSteps() {
        XCTAssertEqual(StartStep.services.label(), "Step 1 of 4: Starting the container services")
        XCTAssertEqual(StartStep.editor.label(), "Step 4 of 4: Waiting for the editor")
        XCTAssertTrue(StartStep.image.detail().contains("minutes"))
        XCTAssertEqual(StartStep.image.detail(vm: true, image: VMImage(version: .tahoe, edition: .xcode)),
                       "The first download of macOS 26 Tahoe with Xcode is 71 GB.")
        XCTAssertEqual(StartStep.container.detail(), "")
        XCTAssertFalse(StartStep.services.detail().isEmpty)
        XCTAssertFalse(StartStep.editor.detail().isEmpty)
        XCTAssertEqual(StartStep.container.title(), "Starting the container")
        XCTAssertEqual(StartStep.image.label(vm: true), "Step 2 of 4: Downloading the VM image")
    }

    func testLogJoinsPartsOfLines() {
        var log = StartLog()
        log.append("$ container build\n#1 load")
        log.append("ing\n#2 done\n")
        log.append("#3 runn")
        XCTAssertEqual(log.lines, ["$ container build", "#1 loading", "#2 done"])
        XCTAssertEqual(log.text, "$ container build\n#1 loading\n#2 done\n#3 runn")
    }

    func testCarriageReturnStartsTheLineAgain() {
        var log = StartLog()
        log.append("Downloading 10%\rDownloading 50%\rDownloading 100%\nDone\r\n")
        XCTAssertEqual(log.lines, ["Downloading 100%", "Done"])
    }

    func testLastLineIsWhatATerminalShows() {
        var log = StartLog()
        XCTAssertEqual(log.lastLine, "")
        log.append("Cloning into 'kigo'...\nReceiving objects:  10% (2/20)\rReceiving objects:  45% (9/20)\r")
        XCTAssertEqual(log.lastLine, "Receiving objects:  45% (9/20)")
        log.append("Receiving objects: 100% (20/20), done.\n")
        XCTAssertEqual(log.lastLine, "Receiving objects: 100% (20/20), done.")
    }

    func testLastLineIsTheNewestContainerOutput() {
        var log = StartLog()
        log.append("ww-code-grail-e0c9ef\n")
        log.setContainerOutput("Web UI available\ninfo Downloading server 5333c1d\n")
        XCTAssertEqual(log.lastLine, "info Downloading server 5333c1d")
    }

    func testLogKeepsOnlyTheLastLines() {
        var log = StartLog()
        log.append((1...(StartLog.maxLines + 20)).map { "line \($0)\n" }.joined())
        XCTAssertEqual(log.lines.count, StartLog.maxLines)
        XCTAssertEqual(log.lines.first, "line 21")
    }

    func testContainerOutputGivesOnlyNewLinesForTheLogFile() {
        var log = StartLog()
        XCTAssertEqual(log.setContainerOutput("a\nb"), "\nContainer output:\na\nb\n")
        XCTAssertEqual(log.setContainerOutput("a\nb"), "")
        // The last lines move on: a drops out, c and d are new.
        XCTAssertEqual(log.setContainerOutput("b\nc\nd"), "c\nd\n")
        XCTAssertEqual(log.setContainerOutput("x"), "x\n")
    }

    func testContainerOutputIsReplacedAndShownLast() {
        var log = StartLog()
        XCTAssertEqual(log.text, "")
        log.setContainerOutput("Firewall is active.")
        XCTAssertEqual(log.text, "Container output:\nFirewall is active.")
        log.append("$ container run\n")
        log.setContainerOutput("Firewall is active.\nServer ready")
        XCTAssertEqual(log.text, "$ container run\n\nContainer output:\nFirewall is active.\nServer ready")
    }

    func testElapsedText() {
        XCTAssertEqual(StartLog.elapsedText(seconds: 0), "0:00")
        XCTAssertEqual(StartLog.elapsedText(seconds: 125.7), "2:05")
        XCTAssertEqual(StartLog.elapsedText(seconds: -3), "0:00")
    }
}
