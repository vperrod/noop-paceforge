import XCTest
@testable import Strand

final class PFReportReaderTests: XCTestCase {
    func testOlderServerKeepsTheOriginalReader() throws {
        let doc = try PFPlan529Decoder.make().decode(PFReportsListDoc.self, from: Data(#"{"version":1,"weeks":[]}"#.utf8))
        XCTAssertNil(doc.reader)
    }

    func testChartsKeepGapsAndTheDecision() throws {
        let data = Data("""
        {"kind":"daily","key":"2026-03-10","title":"Tuesday","headline":"Old","lead":"Old",
         "dates":[],"sections":[],"stats":[],"comparisons":[],
         "coaching":{"title":"Keep it easy","summary":"See how the warm-up feels.",
         "cards":[{"id":"wake","topic":"Morning","headline":"Shorter sleep","reason":"Two late nights",
         "meaning":"Your legs may feel heavy.","action":"Check again tomorrow.",
         "charts":[{"label":"Recovery","style":"line","lower":0,"upper":100,"top":"100%","bottom":"0%",
          "context":"Previous week","current":"40%","score":true,"reference":50,
          "points":[{"label":"Mon","display":"Missing","value":null},{"label":"Tue","display":"40%","value":40}]}]}]}}
        """.utf8)
        let article = try PFPlan529Decoder.make().decode(PFReportReader.Article.self, from: data)
        let card = try XCTUnwrap(article.coaching?.cards.first)
        XCTAssertEqual(card.action, "Check again tomorrow.")
        let chart = try XCTUnwrap(card.charts.first)
        XCTAssertNil(chart.points.first?.value)
        XCTAssertEqual(chart.points.last?.value, 40)
        XCTAssertEqual(chart.reference, 50)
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
