import Foundation
import HamsterKit
import XCTest
import ZIPFoundation
@testable import RimeKit

@_silgen_name("flow_reset") private func flowReset(_ enabled: Int32)
@_silgen_name("flow_count") private func flowCount() -> Int32

final class FlowTests: XCTestCase {
  func testFlow() throws {
    let fm = FileManager.default
    let repo = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { u, _ in u.deletingLastPathComponent() }
    let source = repo.appendingPathComponent("Resources/SharedSupport")
    let work = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let shared = work.appendingPathComponent("SharedSupport")
    try fm.createDirectory(at: shared, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: work) }
    try fm.unzipItem(at: source.appendingPathComponent("SharedSupport.zip"), to: shared, pathEncoding: .utf8)
    let base = work.appendingPathComponent("base")
    try fm.createDirectory(at: base, withIntermediateDirectories: true)
    try fm.unzipItem(at: source.appendingPathComponent("wanxiang-mini.zip"), to: base, pathEncoding: .utf8)
    let r = Rime.shared
    flowReset(0)
    r.start(Rime.createTraits(sharedSupportDir: shared.path, userDataDir: base.path), maintenance: true, fullCheck: true)
    XCTAssertTrue(r.getSchemas().contains { $0.schemaId == "wanxiang" })
    r.shutdown()
    let build = base.appendingPathComponent("build")
    XCTAssertTrue(fm.fileExists(atPath: build.appendingPathComponent("wanxiang.table.bin").path))
    try fm.copyItem(at: build, to: repo.appendingPathComponent("FlowBuild"))
    for enabled in [false, true] {
      let user = work.appendingPathComponent(enabled ? "on" : "off")
      try fm.copyItem(at: base, to: user)
      flowReset(enabled ? 1 : 0)
      r.start(Rime.createTraits(sharedSupportDir: shared.path, userDataDir: user.path))
      defer { r.shutdown() }
      XCTAssertTrue(r.setSchema("wanxiang"))
      r.asciiMode(false)
      for (input, expected) in [("nihao", "你好"), ("bangwocheckyixia", "帮我 check 一下")] {
        for key in input { _ = r.inputKey(String(key)) }
        let choices = r.candidateListWithIndex(index: 0, andCount: 5).map(\.text)
        _ = r.inputKeyCode(32)
        let commit = r.getCommitText()
        print("FLOW enabled=\(enabled) loaded=\(flowCount()) input=\(input) choices=\(choices) commit=\(commit)")
        if enabled || input == "nihao" {
          XCTAssertEqual(choices.first, expected)
          XCTAssertEqual(commit, expected)
        } else {
          XCTAssertNotEqual(commit, expected)
        }
        r.cleanComposition()
      }
      XCTAssertEqual(flowCount() > 0, enabled)
    }
  }
}
