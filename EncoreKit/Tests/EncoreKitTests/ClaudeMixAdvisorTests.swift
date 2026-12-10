import Foundation
import Testing
@testable import EncoreKit

@Suite("Claude mix advisor")
struct ClaudeMixAdvisorTests {
    private let advisor = ClaudeMixAdvisor(apiKey: "test-key")

    private func bodyJSON(previous: Track? = makeTrack("a", bpm: 124, camelot: "8A"),
                          next: Track? = makeTrack("c", bpm: 126, camelot: "9A"),
                          notBeforeBar: Int? = 9) throws -> [String: Any] {
        let data = try advisor.requestBody(previous: previous, new: makeTrack("b", bpm: 125, camelot: "8A"), next: next,
                                           setName: "Dance Floor", setKind: .dance, maxStretchPercent: 6,
                                           notBeforeBar: notBeforeBar)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// A Messages API reply: a thinking block, then a text block holding `answer` as JSON text.
    private func reply(stopReason: String = "end_turn", answer: [String: Any]? = nil, text: String? = nil) throws -> Data {
        var content: [[String: Any]] = [["type": "thinking", "thinking": "Considering keys and phrases…", "signature": "sig"]]
        if let answer {
            let json = try JSONSerialization.data(withJSONObject: answer)
            content.append(["type": "text", "text": String(decoding: json, as: UTF8.self)])
        } else if let text {
            content.append(["type": "text", "text": text])
        }
        let message: [String: Any] = ["id": "msg_1", "type": "message", "role": "assistant", "model": "claude-opus-5-5",
                                      "content": content, "stop_reason": stopReason]
        return try JSONSerialization.data(withJSONObject: message)
    }

    private func choiceJSON(technique: String = "blend", automation: [[String: Any]] = []) -> [String: Any] {
        ["technique": technique, "length_bars": 8, "out_bar": 25, "in_bar": 1, "tempo_match": true,
         "automation": automation, "reason": "Same key and close tempo: a smooth 8-bar blend."]
    }

    // MARK: Request

    @Test("the request body has the exact model and the required fields, and none of the forbidden ones")
    func requestShape() throws {
        let body = try bodyJSON()
        #expect(body["model"] as? String == "claude-opus-5-5")
        #expect(body["max_tokens"] as? Int == 16000)
        #expect((body["thinking"] as? [String: Any])?["type"] as? String == "adaptive")
        let config = try #require(body["output_config"] as? [String: Any])
        #expect(config["effort"] as? String == "medium")
        let format = try #require(config["format"] as? [String: Any])
        #expect(format["type"] as? String == "json_schema")
        #expect(format["schema"] is [String: Any])
        #expect(body["fallbacks"] as? String == "default")
        #expect(body["system"] as? String == ClaudeMixAdvisor.systemPrompt)
        for forbidden in ["temperature", "top_p", "top_k", "tool_choice", "budget_tokens"] {
            #expect(body[forbidden] == nil)
        }
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.count == 1)
        #expect(messages[0]["role"] as? String == "user")
    }

    @Test("the model can be configured")
    func customModel() throws {
        let custom = ClaudeMixAdvisor(apiKey: "k", model: "claude-test-model")
        let data = try custom.requestBody(previous: nil, new: makeTrack("b", bpm: 125, camelot: "8A"),
                                          next: makeTrack("c", bpm: 126, camelot: "9A"), setName: "S", setKind: .custom,
                                          maxStretchPercent: 6, notBeforeBar: nil)
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body["model"] as? String == "claude-test-model")
        #expect(ClaudeMixAdvisor.defaultModel == "claude-opus-5-5")
    }

    @Test("every object in the schema forbids extra properties and requires all of its properties")
    func schemaIsStrict() throws {
        let body = try bodyJSON()
        let schema = try #require(((body["output_config"] as? [String: Any])?["format"] as? [String: Any])?["schema"])
        var objects = 0
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                if dict["type"] as? String == "object" {
                    objects += 1
                    #expect(dict["additionalProperties"] as? Bool == false)
                    let properties = (dict["properties"] as? [String: Any]) ?? [:]
                    #expect(Set(dict["required"] as? [String] ?? []) == Set(properties.keys))
                }
                #expect(dict["minimum"] == nil && dict["maximum"] == nil)
                #expect(dict["$ref"] == nil)
                dict.values.forEach(walk)
            } else if let array = node as? [Any] {
                array.forEach(walk)
            }
        }
        walk(schema)
        // The top level, plus a choice, a lane and a point under each of the two nullable sides.
        #expect(objects == 7)
    }

    @Test("the schema lists every technique and automation lane and makes both sides nullable")
    func schemaEnums() throws {
        let schema = ClaudeMixAdvisor.outputSchema()
        let properties = try #require(schema["properties"] as? [String: Any])
        for side in ["incoming", "outgoing"] {
            let anyOf = try #require((properties[side] as? [String: Any])?["anyOf"] as? [[String: Any]])
            #expect(anyOf.contains { $0["type"] as? String == "null" })
            let choice = try #require(anyOf.first { $0["type"] as? String == "object" })
            let choiceProps = try #require(choice["properties"] as? [String: Any])
            let techniques = try #require((choiceProps["technique"] as? [String: Any])?["enum"] as? [String])
            #expect(Set(techniques) == Set(Technique.allCases.map(\.rawValue)))
            let lane = try #require(((choiceProps["automation"] as? [String: Any])?["items"] as? [String: Any])?["properties"] as? [String: Any])
            let lanes = try #require((lane["lane"] as? [String: Any])?["enum"] as? [String])
            #expect(Set(lanes) == Set(AutomationLane.allCases.map(\.rawValue)))
        }
    }

    @Test("the song data has analysis numbers and titles but no audio paths")
    func songData() throws {
        let body = try bodyJSON()
        let messages = try #require(body["messages"] as? [[String: Any]])
        let text = try #require(messages[0]["content"] as? String)
        #expect(text.contains("\"title\":\"B\""))
        #expect(text.contains("\"artist\":\"Artist b\""))
        #expect(text.contains("\"bar_count\":32"))
        #expect(text.contains("\"start_bar\":25"))
        #expect(text.contains("\"vocal_free\":true"))
        #expect(text.contains("\"not_before_bar\":9"))
        #expect(text.contains("\"kind\":\"dance\""))
        #expect(text.contains("\"name\":\"Dance Floor\""))
        #expect(!text.contains("tracks/"))
        #expect(!text.contains("stems/"))
        #expect(!text.contains(".flac"))
    }

    @Test("a missing neighbour is left out of the song data")
    func missingNeighbour() throws {
        let body = try bodyJSON(previous: nil, notBeforeBar: nil)
        let messages = try #require(body["messages"] as? [[String: Any]])
        let text = try #require(messages[0]["content"] as? String)
        #expect(!text.contains("\"previous\":{"))
        #expect(!text.contains("not_before_bar"))
        #expect(text.contains("\"next\":{"))
    }

    // MARK: Response

    @Test("a thinking block then a text block parses into both choices")
    func realisticReply() throws {
        let answer: [String: Any] = [
            "incoming": choiceJSON(),
            "outgoing": choiceJSON(technique: "filter_sweep"),
        ]
        let result = try ClaudeMixAdvisor.parse(responseData: reply(answer: answer))
        let incoming = try #require(result.incoming)
        #expect(incoming.technique == .blend)
        #expect(incoming.lengthBars == 8)
        #expect(incoming.outBar == 25)
        #expect(incoming.inBar == 1)
        #expect(incoming.tempoMatch)
        #expect(incoming.automation == nil)
        #expect(incoming.reason == "Same key and close tempo: a smooth 8-bar blend.")
        #expect(result.outgoing?.technique == .filterSweep)
    }

    @Test("a null side comes back nil")
    func nullSides() throws {
        let onlyOutgoing = try ClaudeMixAdvisor.parse(responseData: reply(answer: ["incoming": NSNull(), "outgoing": choiceJSON(technique: "echo_out")]))
        #expect(onlyOutgoing.incoming == nil)
        #expect(onlyOutgoing.outgoing?.technique == .echoOut)
        let neither = try ClaudeMixAdvisor.parse(responseData: reply(answer: ["incoming": NSNull(), "outgoing": NSNull()]))
        #expect(neither.incoming == nil && neither.outgoing == nil)
    }

    @Test("automation is clamped to 0…1, sorted by time, and empty lanes are dropped")
    func automationConversion() throws {
        let automation: [[String: Any]] = [
            ["lane": "vol_out", "points": [["t": 1.4, "v": 0.0], ["t": -0.2, "v": 1.5], ["t": 0.5, "v": 0.6]]],
            ["lane": "hp_in", "points": [] as [[String: Any]]],
            ["lane": "echo_feedback", "points": [["t": 0.0, "v": 0.2]]],
            ["lane": "not_a_lane", "points": [["t": 0.0, "v": 0.2]]],
        ]
        let result = try ClaudeMixAdvisor.parse(responseData: reply(answer: ["incoming": choiceJSON(automation: automation), "outgoing": NSNull()]))
        let lanes = try #require(result.incoming?.automation)
        #expect(Set(lanes.keys) == ["vol_out", "echo_feedback"])
        #expect(lanes["vol_out"] == [CurvePoint(0, 1), CurvePoint(0.5, 0.6), CurvePoint(1, 0)])
        #expect(lanes["echo_feedback"] == [CurvePoint(0, 0.2)])
    }

    @Test("only empty lanes means the standard curves (nil automation)")
    func allLanesEmpty() throws {
        let automation: [[String: Any]] = [["lane": "vol_in", "points": [] as [[String: Any]]]]
        let result = try ClaudeMixAdvisor.parse(responseData: reply(answer: ["incoming": choiceJSON(automation: automation), "outgoing": NSNull()]))
        #expect(result.incoming?.automation == nil)
    }

    @Test("a refusal throws .refused")
    func refusal() throws {
        let data = try reply(stopReason: "refusal")
        #expect(throws: ClaudeMixAdvisorError.refused) { try ClaudeMixAdvisor.parse(responseData: data) }
    }

    @Test("running out of tokens throws .incomplete")
    func maxTokens() throws {
        let data = try reply(stopReason: "max_tokens", text: "{\"incoming\": {\"technique\": \"ble")
        #expect(throws: ClaudeMixAdvisorError.incomplete) { try ClaudeMixAdvisor.parse(responseData: data) }
    }

    @Test("a reply with no text or unusable JSON throws .badResponse")
    func badReplies() throws {
        let noText = try reply()
        #expect(throws: ClaudeMixAdvisorError.self) { try ClaudeMixAdvisor.parse(responseData: noText) }
        let notJSON = try reply(text: "Sure! Here you go.")
        #expect(throws: ClaudeMixAdvisorError.self) { try ClaudeMixAdvisor.parse(responseData: notJSON) }
        let badTechnique = try reply(answer: ["incoming": choiceJSON(technique: "teleport"), "outgoing": NSNull()])
        #expect(throws: ClaudeMixAdvisorError.self) { try ClaudeMixAdvisor.parse(responseData: badTechnique) }
        #expect(throws: ClaudeMixAdvisorError.self) { try ClaudeMixAdvisor.parse(responseData: Data("nope".utf8)) }
    }

    // MARK: Errors

    @Test("HTTP errors map to plain-English errors")
    func httpErrors() {
        func body(_ type: String, _ message: String) -> Data {
            Data("{\"type\":\"error\",\"error\":{\"type\":\"\(type)\",\"message\":\"\(message)\"}}".utf8)
        }
        #expect(ClaudeMixAdvisor.httpError(status: 401, body: body("authentication_error", "invalid x-api-key")) == .badKey)
        #expect(ClaudeMixAdvisor.httpError(status: 403, body: body("permission_error", "no")) == .badKey)
        #expect(ClaudeMixAdvisor.httpError(status: 429, body: body("rate_limit_error", "slow down")) == .busy)
        #expect(ClaudeMixAdvisor.httpError(status: 529, body: body("overloaded_error", "busy")) == .busy)
        #expect(ClaudeMixAdvisor.httpError(status: 400, body: body("invalid_request_error", "bad field")) == .http(400, "bad field"))
        #expect(ClaudeMixAdvisor.httpError(status: 500, body: Data("oops".utf8)) == .http(500, ""))
    }

    @Test("error descriptions are plain English")
    func descriptions() {
        #expect(ClaudeMixAdvisorError.badKey.errorDescription == "Claude didn't accept that API key.")
        #expect(ClaudeMixAdvisorError.http(400, "bad field").errorDescription?.contains("bad field") == true)
        #expect(ClaudeMixAdvisorError.network("offline").errorDescription?.contains("offline") == true)
        for error in [ClaudeMixAdvisorError.busy, .refused, .incomplete, .badResponse("x")] {
            #expect(error.errorDescription?.isEmpty == false)
        }
    }

    @Test("with no neighbours there is nothing to ask")
    func noNeighbours() async throws {
        let result = try await advisor.choose(previous: nil, new: makeTrack("b", bpm: 125, camelot: "8A"), next: nil,
                                              setName: "S", setKind: .dance, maxStretchPercent: 6, notBeforeBar: nil)
        #expect(result.incoming == nil && result.outgoing == nil)
    }
}
