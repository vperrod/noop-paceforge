import XCTest
@testable import Strand

/// The saved sync endpoint ends in `noop/push` (sometimes behind `api/`); PaceForge pages hang off the
/// instance root, so a wrong strip lands on `api/api/state`, where the server answers 200 with its login page.
final class PaceForgeURLTests: XCTestCase {
    private func url(_ endpoint: String) -> String {
        SelfHostedPushClient.paceForgeURL(from: URL(string: endpoint)!, path: "api/state").absoluteString
    }

    func testEndpointWithApiNoopPush() {
        XCTAssertEqual(url("https://pf.example.test/paceforge/api/noop/push"),
                       "https://pf.example.test/paceforge/api/state")
    }

    func testEndpointWithNoopPush() {
        XCTAssertEqual(url("https://pf.example.test/paceforge/noop/push"),
                       "https://pf.example.test/paceforge/api/state")
    }

    func testAQueryStaysAQueryAndIsNotPartOfThePath() {
        let url = SelfHostedPushClient.paceForgeURL(from: URL(string: "https://pf.example.test/paceforge/api/noop/push")!,
                                                    path: "api/hyrox/race-plan?event=2030-04-20")
        XCTAssertEqual(url.absoluteString, "https://pf.example.test/paceforge/api/hyrox/race-plan?event=2030-04-20")
    }

    func testAPathWithoutAQueryHasNone() {
        let url = SelfHostedPushClient.paceForgeURL(from: URL(string: "https://pf.example.test/paceforge/api/noop/push?x=1")!,
                                                    path: "api/hyrox/results")
        XCTAssertEqual(url.absoluteString, "https://pf.example.test/paceforge/api/hyrox/results")
    }

    func testEndpointWithInstancePrefix() {
        XCTAssertEqual(url("https://pf.example.test/pf/athlete/noop/push"),
                       "https://pf.example.test/pf/athlete/api/state")
    }

    func testSyncAndPageRoutesUseTheSameInstance() throws {
        for (root, prefix) in [("https://pf.example.test", "/paceforge"),
                               ("https://pf.example.test:8443", "/pf/athlete"),
                               ("https://pf.example.test", "/pf/api"),
                               ("https://pf.example.test", "/pf/push")] {
            for suffix in ["", "/", "/api", "/api/", "/noop/push", "/api/noop/push/",
                           "/api/noop/db/status", "/api/noop/db/changes", "/push", "/api/push"] {
                let base = root + prefix
                let endpoint = try XCTUnwrap(SelfHostedPushClient.normalizedEndpoint(from: "  " + base + suffix + "  "))
                XCTAssertEqual(endpoint.absoluteString, base + "/api/noop/push", suffix)
                XCTAssertEqual(url(endpoint.absoluteString), base + "/api/state")
                for path in ["status", "changes", "bootstrap"] {
                    XCTAssertEqual(SelfHostedPushClient.databaseEndpoint(from: endpoint, suffix: path).absoluteString,
                                   base + "/api/noop/db/" + path)
                }
            }
        }
        XCTAssertEqual(SelfHostedPushClient.normalizedEndpoint(from: "https://pf.example.test/")?.path,
                       "/paceforge/api/noop/push")
    }

    func testProvisionedInstanceNeverReplacesAnotherAthleteOrCustomServer() {
        let home = "https://current.example.test/paceforge/"
        let legacy = "https://previous.example.test/paceforge/"
        func resolved(_ saved: String) -> String? {
            SelfHostedPushClient.resolvedEndpoint(saved: saved, provisioned: home, previous: legacy)?.absoluteString
        }
        XCTAssertEqual(resolved(""), home + "api/noop/push")
        XCTAssertEqual(resolved(legacy + "api/noop/push"), home + "api/noop/push")
        XCTAssertEqual(resolved("https://previous.example.test/pf/athlete/"),
                       "https://previous.example.test/pf/athlete/api/noop/push")
        XCTAssertEqual(resolved("https://external.example.test/paceforge/"),
                       "https://external.example.test/paceforge/api/noop/push")
        XCTAssertNil(SelfHostedPushClient.resolvedEndpoint(saved: "", provisioned: nil, previous: nil))
        for bad in ["http://pf.example.test", "https://a@pf.example.test", "https://pf.example.test/#bad",
                    "https://pf.example.test/?token=bad", "https:///paceforge/", "https://pf.example.test/pf/../other"] {
            XCTAssertNil(resolved(bad), bad)
        }
    }
}
