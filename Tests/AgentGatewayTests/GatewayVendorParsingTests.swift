import Testing
@testable import AgentGateway
@testable import AgentGatewayAppCore

@Test func claudeCodeStreamEventsCarryTokenLevelDeltas() {
  let text = parseVendorJSON(
    #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hel"}},"session_id":"s1"}"#,
    vendor: .claudeCode
  )
  #expect(text.delta == "Hel")
  #expect(text.sessionId == "s1")

  let thinking = parseVendorJSON(
    #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"hmm"}},"session_id":"s1"}"#,
    vendor: .claudeCode
  )
  #expect(thinking.delta == nil)
  #expect(thinking.thinkingDelta == "hmm")
  #expect(thinking.event(vendorPayload: "{}").channel == .thinking)
}

@Test func claudeCodeResultCarriesUsage() {
  let parsed = parseVendorJSON(
    #"{"type":"result","subtype":"success","result":"done","usage":{"input_tokens":10,"output_tokens":4},"session_id":"s1"}"#,
    vendor: .claudeCode
  )
  #expect(parsed.snapshot == "done")
  #expect(parsed.usage == GatewayUsage(inputTokens: 10, outputTokens: 4, totalTokens: 14))
}

@Test func openAIReasoningDeltasAreThoughtsNotAnswerText() {
  let reasoning = parseVendorJSON(
    #"{"type":"response.reasoning_summary_text.delta","delta":"weighing options"}"#,
    vendor: .openAI
  )
  #expect(reasoning.delta == nil)
  #expect(reasoning.thinkingDelta == "weighing options")

  let text = parseVendorJSON(
    #"{"type":"response.output_text.delta","delta":"Hi"}"#,
    vendor: .openAI
  )
  #expect(text.delta == "Hi")

  let completed = parseVendorJSON(
    #"{"type":"response.completed","response":{"id":"resp-1","usage":{"input_tokens":7,"output_tokens":2,"total_tokens":9}}}"#,
    vendor: .openAI
  )
  #expect(completed.usage == GatewayUsage(inputTokens: 7, outputTokens: 2, totalTokens: 9))
  #expect(completed.sessionId == "resp-1")
}

@Test func anthropicUsageIsMergedAcrossMessageStartAndDelta() {
  let start = parseVendorJSON(
    #"{"type":"message_start","message":{"id":"msg-1","usage":{"input_tokens":12}}}"#,
    vendor: .anthropic
  )
  let delta = parseVendorJSON(
    #"{"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":5}}"#,
    vendor: .anthropic
  )
  let merged = GatewayUsage.merge(start.usage, delta.usage)
  #expect(merged == GatewayUsage(inputTokens: 12, outputTokens: 5, totalTokens: 17))

  let thinking = parseVendorJSON(
    #"{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"let me see"}}"#,
    vendor: .anthropic
  )
  #expect(thinking.thinkingDelta == "let me see")
}

@Test func geminiUsageMetadataIsParsed() {
  let parsed = parseVendorJSON(
    #"{"candidates":[{"content":{"parts":[{"text":"Hi"}]}}],"usageMetadata":{"promptTokenCount":3,"candidatesTokenCount":1,"totalTokenCount":4},"responseId":"g1"}"#,
    vendor: .gemini
  )
  #expect(parsed.delta == "Hi")
  #expect(parsed.usage == GatewayUsage(inputTokens: 3, outputTokens: 1, totalTokens: 4))
}

@Test func codexReasoningItemsAndTurnUsageAreParsed() {
  let reasoning = parseVendorJSON(
    #"{"type":"item.completed","item":{"type":"reasoning","text":"planning"},"thread_id":"t1"}"#,
    vendor: .codex
  )
  #expect(reasoning.thinkingDelta == "planning")
  #expect(reasoning.sessionId == "t1")

  let turn = parseVendorJSON(
    #"{"type":"turn.completed","usage":{"input_tokens":20,"output_tokens":6}}"#,
    vendor: .codex
  )
  #expect(turn.usage == GatewayUsage(inputTokens: 20, outputTokens: 6, totalTokens: 26))
}

@Test func claudeCLICommandRequestsPartialMessageStreaming() throws {
  let command = try cliCommand(GatewayExecuteParams(
    vendor: .claudeCode, model: "claude-sonnet-5", prompt: "hi"
  ))
  #expect(command.executable == "claude")
  #expect(command.arguments.contains("--include-partial-messages"))
  #expect(command.arguments.contains("stream-json"))
}

@Test func antigravityStreamEventsAndCLICommand() throws {
  let command = try cliCommand(GatewayExecuteParams(
    vendor: .antigravity,
    model: "gemini-4-neon",
    prompt: "hello",
    arguments: ["--effort", "high", "--dangerously-skip-permissions"],
    sessionMode: .reuse,
    sessionId: "conv-1"
  ))
  #expect(command.executable == "agy")
  #expect(command.arguments == [
    "--output-format", "stream-json",
    "--resume", "conv-1",
    "--model", "gemini-4-neon",
    "--effort", "high",
    "--dangerously-skip-permissions",
    "-p=hello"
  ])
  #expect(command.stdin.isEmpty)

  let delta = parseVendorJSON(
    #"{"event":"step_update","step_update":{"conversation_id":"conv-1","step_index":1,"state":"ACTIVE","step_type":"agent_response","text_delta":"Hel"}}"#,
    vendor: .antigravity
  )
  #expect(delta.delta == "Hel")
  #expect(delta.sessionId == "conv-1")

  let result = parseVendorJSON(
    #"{"event":"result","result":{"conversation_id":"conv-1","status":"SUCCESS","response":"Hello","usage":{"input_tokens":10,"output_tokens":4,"total_tokens":14}}}"#,
    vendor: .antigravity
  )
  #expect(result.snapshot == "Hello")
  #expect(result.sessionId == "conv-1")
  #expect(result.usage == GatewayUsage(inputTokens: 10, outputTokens: 4, totalTokens: 14))
}

@Test func museStreamEventsAndCLICommand() throws {
  let command = try cliCommand(GatewayExecuteParams(
    vendor: .muse,
    model: "muse-spark-1.3",
    prompt: "hello",
    arguments: ["--reasoning-effort", "high", "--disable-approval"],
    sessionMode: .reuse,
    sessionId: "01a27b8a-4f12-7103-b542-798054970643"
  ))
  #expect(command.executable == "muse")
  #expect(command.arguments == [
    "exec", "--json",
    "--contributor-mode", "off",
    "--session-id", "01a27b8a-4f12-7103-b542-798054970643",
    "--model", "muse-spark-1.3",
    "--reasoning-effort", "high",
    "--disable-approval",
    "--", "hello"
  ])
  #expect(command.stdin.isEmpty)

  let explicitContributor = try cliCommand(GatewayExecuteParams(
    vendor: .muse,
    model: "muse-spark-1.3",
    prompt: "hello",
    arguments: ["--contributor-mode", "on"]
  ))
  #expect(explicitContributor.arguments == [
    "exec", "--json",
    "--model", "muse-spark-1.3",
    "--contributor-mode", "on",
    "--", "hello"
  ])

  let delta = parseVendorJSON(
    #"{"stream":{"kind":"session","id":"sess-1"},"payload_type":"run.output.delta","payload":{"kind":"run_output_delta","text":"Hel"}}"#,
    vendor: .muse
  )
  #expect(delta.delta == "Hel")
  #expect(delta.sessionId == "sess-1")

  let usage = parseVendorJSON(
    #"{"stream":{"kind":"exec.usage","id":"sess-1"},"payload_type":"run.usage","payload":{"kind":"run_usage","models":[{"model":"muse-spark-1.3","input_tokens":100,"output_tokens":20}]}}"#,
    vendor: .muse
  )
  #expect(usage.sessionId == "sess-1")
  #expect(usage.usage == GatewayUsage(inputTokens: 100, outputTokens: 20, totalTokens: 120))

  let terminal = parseVendorJSON(
    #"{"stream":{"kind":"session","id":"sess-1"},"payload_type":"run.terminal.completed","payload":{"kind":"run_terminal","terminal":"completed","text":"Hello","reason":null}}"#,
    vendor: .muse
  )
  #expect(terminal.snapshot == "Hello")
  #expect(terminal.sessionId == "sess-1")
}
