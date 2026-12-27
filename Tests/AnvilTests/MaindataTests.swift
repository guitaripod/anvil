import Foundation
import Testing
@testable import Anvil

struct MaindataTests {
    private func data(_ json: String) -> Data { Data(json.utf8) }

    @Test func foldsDeltasIntoTheFullState() throws {
        var state = MaindataState()
        let first = try state.merge(data("""
        {"rid":1,"full_update":true,
         "torrents":{"aa":{"name":"One","state":"downloading","progress":0.5,"size":100},
                     "bb":{"name":"Two","state":"stalledUP","progress":1,"size":200}},
         "categories":{"Linux":{},"Films":{}},
         "server_state":{"dl_info_speed":10,"free_space_on_disk":500,"use_alt_speed_limits":false}}
        """))
        #expect(first.isFull)
        #expect(first.updated.count == 2)
        #expect(first.categories == ["Films", "Linux"])

        let second = try state.merge(data("""
        {"rid":2,"torrents":{"aa":{"progress":0.75,"dlspeed":42}},"torrents_removed":["bb"],
         "categories_removed":["Films"],"server_state":{"use_alt_speed_limits":true}}
        """))
        #expect(state.rid == 2)
        #expect(second.removed == ["bb"])
        #expect(second.updated.map(\.name) == ["One"])
        #expect(second.updated.first?.progress == 0.75)
        #expect(second.updated.first?.size == 100)
        #expect(second.categories == ["Linux"])
        #expect(second.server.downloadSpeed == 10)
        #expect(second.server.freeSpace == 500)
        #expect(second.server.usesAlternativeSpeedLimits)
    }

    @Test func aFullUpdateDropsWhatCameBefore() throws {
        var state = MaindataState()
        _ = try state.merge(data(#"{"rid":1,"full_update":true,"torrents":{"aa":{"name":"One"}},"categories":{"Old":{}}}"#))
        let next = try state.merge(data(#"{"rid":2,"full_update":true,"torrents":{"bb":{"name":"Two"}}}"#))
        #expect(next.updated.map(\.hash) == ["bb"])
        #expect(next.categories.isEmpty)
    }

    @Test func toleratesUnknownStatesAndMissingFields() throws {
        var state = MaindataState()
        let delta = try state.merge(data(#"{"rid":1,"full_update":true,"torrents":{"aa":{"state":"somethingNew"}}}"#))
        #expect(delta.updated.first?.state == .unknown)
        #expect(delta.updated.first?.piecesNum == nil)
    }

    @Test func rejectsAPageThatIsNotTheAPI() {
        var state = MaindataState()
        #expect(throws: APIError.unreadableResponse) { try state.merge(Data("<html>".utf8)) }
    }
}
