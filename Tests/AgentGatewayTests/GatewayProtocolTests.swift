import Foundation
import Testing
@testable import AgentGateway
@testable import AgentGatewayAppCore

@Test func executeParamsRoundTripVendorSelection() throws {
  let params = GatewayExecuteParams(vendor: .openRouter, model: "openai/gpt-5", prompt: "hello")
  let data = try JSONEncoder().encode(params)
  let decoded = try JSONDecoder().decode(GatewayExecuteParams.self, from: data)
  #expect(decoded == params)
  #expect(decoded.protocolVersion == "1.0")
  #expect(GatewayVendor.allCases.map(\.rawValue) == [
    "claude-code", "codex", "cursor", "antigravity", "muse", "cursor-api", "openai", "anthropic", "gemini", "openrouter"
  ])
}

@Test func executeParamsDecodeMinimalPayloadWithTypedDefaults() throws {
  let data = Data(#"{"vendor":"codex","model":"gpt-5","prompt":"hello"}"#.utf8)
  let params = try JSONDecoder().decode(GatewayExecuteParams.self, from: data)
  #expect(params.protocolVersion == GatewayProtocolVersion.current)
  #expect(params.arguments.isEmpty)
  #expect(params.sessionMode == .new)
  #expect(params.cursorAPI == nil)
  #expect(params.retryPolicy == GatewayRetryPolicy())
}

@Test func retryPolicyClampsUntrustedProtocolValues() {
  let policy = GatewayRetryPolicy(
    maxAttempts: 100,
    initialDelayMilliseconds: -1,
    maximumDelayMilliseconds: 100_000
  )
  #expect(policy.maxAttempts == 10)
  #expect(policy.initialDelayMilliseconds == 0)
  #expect(policy.maximumDelayMilliseconds == 60_000)
}

@Test func cliSessionReuseUsesVendorSpecificResumeArguments() throws {
  let codex = try cliCommand(GatewayExecuteParams(
    vendor: .codex,
    model: "gpt-5",
    prompt: "continue",
    arguments: ["--sandbox", "workspace-write", "--ephemeral"],
    sessionMode: .reuse,
    sessionId: "codex-session"
  ))
  #expect(codex.arguments.contains("resume"))
  #expect(codex.arguments.contains("codex-session"))
  #expect(codex.arguments == [
    "exec", "--sandbox", "workspace-write", "resume", "--json", "--model", "gpt-5",
    "--ephemeral", "--", "codex-session", "-"
  ])

  let claude = try cliCommand(GatewayExecuteParams(
    vendor: .claudeCode,
    model: "sonnet",
    prompt: "continue",
    sessionMode: .reuse,
    sessionId: "claude-session"
  ))
  #expect(claude.arguments.contains("--resume"))
  #expect(claude.arguments.contains("claude-session"))

  let cursor = try cliCommand(GatewayExecuteParams(
    vendor: .cursor,
    model: "composer-1",
    prompt: "continue",
    sessionMode: .reuse,
    sessionId: "cursor-session"
  ))
  #expect(cursor.arguments.contains("--resume"))
  #expect(cursor.arguments.contains("cursor-session"))
}

@Test func customBaseURLRoutesCodexAndClaudeCodeWithCustomModel() throws {
  let codex = try cliCommand(GatewayExecuteParams(
    vendor: .codex,
    model: "kimi-k3",
    prompt: "hello",
    apiKeyEnvironment: "KIMI_API_KEY",
    baseURL: "https://api.kimi.example/v1"
  ))
  #expect(codex.arguments.contains("model_provider=custom"))
  #expect(codex.arguments.contains("model_providers.custom.base_url=https://api.kimi.example/v1"))
  let codexModelIndex = try #require(codex.arguments.firstIndex(of: "--model"))
  #expect(codex.arguments[codexModelIndex + 1] == "custom")

  let claude = try cliCommand(GatewayExecuteParams(
    vendor: .claudeCode,
    model: "kimi-k3",
    prompt: "hello",
    baseURL: "https://api.kimi.example"
  ))
  #expect(claude.environment["ANTHROPIC_BASE_URL"] == "https://api.kimi.example")
  let claudeModelIndex = try #require(claude.arguments.firstIndex(of: "--model"))
  #expect(claude.arguments[claudeModelIndex + 1] == "custom")
}

@Test func namedProviderPreservesRequestedModel() throws {
  let command = try cliCommand(GatewayExecuteParams(
    vendor: .codex,
    model: "openai/gpt-5",
    prompt: "hello",
    providerName: "openrouter",
    baseURL: "https://openrouter.ai/api/v1"
  ))
  let modelIndex = try #require(command.arguments.firstIndex(of: "--model"))
  #expect(command.arguments[modelIndex + 1] == "openai/gpt-5")
}

@Test func cliParserExtractsBackendSessionID() {
  let parsed = parseVendorJSON(#"{"type":"thread.started","thread_id":"thread-123"}"#, vendor: .codex)
  #expect(parsed.sessionId == "thread-123")
}
