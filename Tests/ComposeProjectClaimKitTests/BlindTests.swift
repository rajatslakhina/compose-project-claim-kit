import Testing
@testable import ComposeProjectClaimKit

/// Correct answers flagged, wrong answers caught and neighbours read, per blind set (the README says when each was
/// measured; these are the counts on the released tree).
struct BlindTests {
    @Test(arguments: [("set1", 0, 10), ("set2", 0, 10), ("set3", 0, 10), ("set4", 0, 10), ("set5", 0, 8)])
    func set(name: String, flaggedCorrect: Int, caught: Int) throws {
        let items = try Blind.load(name)
        let flagged = items.filter { $0.kind == "correct" && !Blind.report($0).flagged.isEmpty }.map(\.id)
        #expect(flagged.count == flaggedCorrect, "\(name) flagged \(flagged)")
        #expect(items.filter { $0.kind == "wrong" && !Blind.report($0).flagged.isEmpty }.count == caught, "\(name)")
        let read = items.filter { $0.kind == "neighbour" && !Blind.report($0).findings.isEmpty }.map(\.id)
        #expect(read.isEmpty, "\(name) read \(read)")
    }
}
