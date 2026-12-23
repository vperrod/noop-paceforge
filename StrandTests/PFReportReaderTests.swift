import XCTest
@testable import Strand

final class PFReportReaderTests: XCTestCase {
    func testOlderServerKeepsTheOriginalReader() throws {
        let doc = try PFPlan529Decoder.make().decode(PFReportsListDoc.self, from: Data(#"{"version":1,"weeks":[]}"#.utf8))
        XCTAssertNil(doc.reader)
    }

    func testExactPeriodAndSportFiltering() throws {
        let data = Data("""
        {
          "reader": {
            "periods":[{"key":"2025-W01","kind":"weekly","title":"Race week","headline":"Good finish",
              "lead":"You held your pace.","stats":[{"label":"Training","value":"1h 00"}],
              "sections":[],"dates":["2024-12-30","2025-01-01"],"comparisons":[]}],
            "days":{"2025-01-01":{"date":"2025-01-01","label":"Wed 1 Jan","time":"1h 00","sleep":"—",
              "seconds":3600,"ready":null,"morning":"","advice":"","signals":"","tonight":"",
              "plan":[],"sessions":[{"id":"7","sport":"Race","name":"Race","time":"1:00:00"}]}}
          }
        }
        """.utf8)
        let doc = try PFPlan529Decoder.make().decode(PFReportsListDoc.self, from: data)
        let reader = try XCTUnwrap(doc.reader)
        let week = try XCTUnwrap(reader.article("weekly", key: "2025-W01"))
        XCTAssertNil(reader.article("weekly", key: "2024-W52"))
        XCTAssertEqual(reader.article("weekly", key: nil), week)
        XCTAssertEqual(reader.records(week.dates, sport: "Run").count, 0)
        XCTAssertEqual(reader.records(week.dates, sport: "Race").first?.sessions.first?.id, "7")
    }
}
