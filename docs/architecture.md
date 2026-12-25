# bloodharness architecture

`bloodharness` is a pure-Blood terminal coding-agent harness. It is a single native binary
built from flat modules under `src/`, with no runtime dependencies and no desktop UI.

Every module lives in `src/<module>.blood` under `namespace bloodharness.<module>` (except
`src/main.blood`, which is `namespace bloodharness` so `pub fn main()` matches the package
entry `bloodharness.main`). There are no imports: cross-module names are always written in
full. Tests sit next to their module in `src/<module>_tests.blood`.

## Data flow

```mermaid
flowchart TD
    IN["stdin / CLI args"] --> CFG["config.load_config: flags + config.json + paths"]
    CFG --> MAIN["main.run: --version, --help, stats, dispatch"]
    MAIN --> MODE["cli / repl"]
    MODE --> PROMPT["prompt.build + load_project_context → frozen system prompt"]
    MODE --> SPECS["tools.specs(cfg.tools) → frozen tool declarations"]
    MODE --> SESS["session: open / create / fork / continue → model_messages"]
    MODE --> AGENT["agent.run_turn"]
    AGENT --> CTX["context: should_compact / cut_index / summarize"]
    AGENT --> PROV["provider.stream"]
    PROV --> AUTH["auth.resolve → auth.json / env / oauth refresh"]
    PROV --> WIRE["wire_openai / wire_anthropic / wire_codex"]
    WIRE --> SSE["SSE events → StreamEvent"]
    SSE --> AGENT
    AGENT --> EXEC["tools.execute (read/bash/edit/write/grep/glob/ls)"]
    EXEC --> AGENT
    AGENT --> SESS2["session.append_message / append_compaction → JSONL tree"]
    MODE --> THEME["theme: blood-red palette, mascot, markdown, diffs, usage footer"]
```

## Modules

| File | Namespace | Responsibility |
|---|---|---|
| `src/types.blood` | `bloodharness.types` | `Role`, `Block`, `Message`, `Usage`, `StopReason`, `ToolCall`, `ToolResult`, `ToolSpec`, `PartialToolCall`, `ProviderKind`, `ProviderError`, `ProviderAuth`, `ProviderOptions`, `ChatRequest`, `ChatResult`, `StreamEvent`, `WireRequest` |
| `src/stats.blood` | `bloodharness.stats` | `estimate_tokens` (chars/4), message/request estimates, `Stats` + JSON |
| `src/prompt.blood` | `bloodharness.prompt` | preamble, tools list, per-tool rules, model, cwd, AGENTS.md discovery |
| `src/tools.blood` | `bloodharness.tools` | tool schemas, tool-list parsing, read-only split, argument validation, execution + truncation |
| `src/config.blood` | `bloodharness.config` | CLI parsing, `config.json`, paths, model catalog, defaults |
| `src/theme.blood` | `bloodharness.theme` | blood-red palette, Caphar mascot, banner, diff/tool/usage lines, streaming markdown |
| `src/provider.blood` | `bloodharness.provider` | `Provider` service, `StubProvider`, `HttpProvider`, retry/backoff helpers, HTTP error classification |
| `src/wire_openai.blood` | `bloodharness.wire_openai` | Chat Completions request builder + SSE parser |
| `src/wire_anthropic.blood` | `bloodharness.wire_anthropic` | Messages request builder + SSE parser |
| `src/wire_codex.blood` | `bloodharness.wire_codex` | Responses (Codex) request builder + SSE parser |
| `src/oauth.blood` | `bloodharness.oauth` | PKCE, authorize URL, callback parsing, JWT account id, token exchange/refresh, device flow, `CallbackApp` |
| `src/auth.blood` | `bloodharness.auth` | `auth.json` store (0600), credential resolution, login/logout, refresh under lock |
| `src/session.blood` | `bloodharness.session` | JSONL tree store, active branch, compaction replay, fork, list/latest |
| `src/context.blood` | `bloodharness.context` | compaction trigger, cut boundaries, summary prompt + call |
| `src/agent.blood` | `bloodharness.agent` | outer/inner loop, retries, overflow recovery, tool execution, permissions, abort, events |
| `src/repl.blood` | `bloodharness.repl` | interactive line-mode REPL, slash commands, streaming display |
| `src/cli.blood` | `bloodharness.cli` | `-p/--print`, `exec [--json]`, `login`, `logout`, `models` |
| `src/main.blood` | `bloodharness` | entry point, `--version`, `--help`, `stats`, `provide` block |

Every module has a sibling `src/<module>_tests.blood` with tests that run offline.

## Seams

- **Provider** is a `service` with one streaming method. `HttpProvider` is the real layer
  (HTTP + SSE + auth resolution); `StubProvider` is a scripted layer for tests and the agent
  loop. Wire adapters are pure: `build_request(req, auth) -> WireRequest` and a stateful
  `*Stream` with `feed(event_name, data) -> Vec<StreamEvent>` and `finish() -> ChatResult`.
- **Tools** are pure schema data plus one `execute` dispatcher. Read-only tools (`read`,
  `grep`, `glob`, `ls`) are eligible for parallel execution; `read` and `ls` run in parallel
  via `std.tasks.par_map` in the agent loop, while `grep`/`glob` and mutating tools (`bash`,
  `edit`, `write`) run sequentially and pass through the approval callback. Results are
  always assembled in the original call order.
- **Session** is a plain struct + free functions; `Fs` is only needed at the save/load
  boundary. The agent owns the in-memory transcript and appends entries as it goes.
- **Context** is pure math + one `Provider` call for the summary; the agent decides when to
  compact and persists the compaction entry.
- **Theme** is pure ANSI string building; the REPL/CLI decide when to enable it (`is_tty`).

## Request lifecycle

1. `config.load_config(args)` parses flags, merges `config.json`, resolves cwd and paths.
2. `main.run` handles `--version`, `--help`, `stats`, invalid args; otherwise `cli.run(cfg)`.
3. `cli`/`repl` resolves the session (`--continue`, `--resume`, `--session`, `--fork`, or new),
   builds the frozen system prompt + tool specs once, and creates `AgentState` with
   `session.model_messages(session)`.
4. `agent.run_turn` appends the user message, checks compaction, streams the request with
   retries, appends the assistant message, executes tool calls (each gets a result), appends
   the tool message, and loops until the model stops calling tools or a limit/abort is hit.
5. Every message and compaction is appended to the session JSONL; originals survive
   compaction.

Provider details:

- **HTTP** — `HttpProvider.stream` resolves the credential, builds the wire request, POSTs
  with a streaming timeout (10 s connect, 60 s headers, idle 120 s), parses SSE events through
  the adapter, and maps non-2xx responses to typed `ProviderError`s (`Auth` for 401/403,
  `Overflow` for context-length errors, retryable `Http` for 429/5xx). Loopback/plain-HTTP
  base URLs are allowed (`allow_http`, `allow_private_ips`).
- **Retries** — up to 3 retries after the initial attempt for retryable errors, with 2 s, 4 s,
  and 8 s backoff; auth and protocol errors are not retried. Context overflow triggers one
  forced compaction and a retry.
- **Abort** — SIGINT (or a cancel token) aborts the current stream; the turn ends with
  `aborted` and the REPL returns to the prompt.

## Token budget

- One formula everywhere: `estimate_tokens(text) = (len + 3) / 4` (UTF-8 bytes, ceil).
- `stats --json` measures the base system prompt (no project context) + enabled tool
  declarations: `overhead_tokens = prompt_tokens + tools_tokens`.
- Default: 644 tokens (prompt 196 + tools 448, 4 tools). All 7 tools: 1,066 tokens.
- Prefix freeze: the system prompt and tool declarations are built once per session and stored
  in `AgentOptions`; they stay byte-identical for every request until an explicit `/model` or
  `/provider` change rebuilds them and records a `model_change` entry. A stable prefix keeps
  the provider's prompt cache warm (`prompt_tokens_details.cached_tokens` on OpenAI,
  `cache_read_input_tokens` on Anthropic).
- Tool output is truncated at the source: `read` caps at 2000 lines / 50 KB with a
  continuation notice, `bash` keeps the last 50 KB in context and spills the full log to a
  temp file, `grep` returns at most 100 matches with 500-char lines.

## Session format

One JSON object per line in `~/.local/share/bloodharness/sessions/<id>.jsonl`. The first line
is the header:

```json
{"type":"session","version":1,"id":"20261225-061500-a1b2c3","timestamp":"2026-12-25T06:15:00Z","cwd":"/work","provider":"openai","model":"gpt-5.2"}
```

Entries form a tree via `id` / `parentId`:

```json
{"type":"message","id":"a1b2c3d4","parentId":null,"timestamp":"...","message":{"role":"user","content":[{"Text":{"text":"hi"}}]}}
{"type":"model_change","id":"...","parentId":"...","timestamp":"...","provider":"anthropic","model":"claude-sonnet-4-5"}
{"type":"compaction","id":"...","parentId":"...","timestamp":"...","summary":"## Goal...","firstKeptEntryId":"...","tokensBefore":12345}
{"type":"label","id":"...","parentId":"...","timestamp":"...","targetId":"...","label":"..."}
{"type":"session_info","id":"...","parentId":"...","timestamp":"...","name":"..."}
```

The active branch is leaf → root (reversed to root → leaf). `model_messages` applies the
latest compaction: `[compaction_message(summary)]` + messages from `firstKeptEntryId` to the
compaction entry + messages after it. Originals remain in the file.

## Compaction

- **Trigger:** `estimate_request(system, tools, messages) > contextWindow − 16384`.
- **Cut:** walk back accumulating `estimate_message` until ≥ 20,000 tokens, then advance to the
  next `User` message or plain `Assistant` message — never cut in the middle of a tool result,
  and never leave an assistant tool call without its results.
- **Summary:** one `Provider.stream` call with `SUMMARY_SYSTEM` and the serialized conversation
  (`[User]:`, `[Assistant]:`, `[Assistant tool calls]:`, `[Tool result name]:`), the previous
  summary when updating, and the read/modified file lists. Sections: Goal, Constraints &
  Preferences, Progress (Done / In Progress / Blocked), Key Decisions, Next Steps, Critical
  Context, plus `<read-files>` / `<modified-files>`.
- **Persist:** a `compaction` entry (`summary`, `firstKeptEntryId`, `tokensBefore`); the model
  context becomes `[compaction_message] + kept`. A failed, empty or length-truncated summary
  is never persisted.
- **Overflow:** one forced compaction + retry per user turn; `/compact [instructions]` runs
  the same path manually.

## Theme

Blood-red palette: crimson `#DC143C` (`\x1b[38;2;220;20;60m`), arterial `#B22234`, dark blood
`#8B0000`, ember `#FF6347`, rose `#FFA0AA`, bone `#F5EBE6`, ash `#8C8282`, with 256-colour
fallbacks (`161`, `124`, `88`, `203`, `217`, `255`, `245`). The banner shows the Caphar
capybara mascot in crimson with the wordmark and tagline. `--theme plain` emits no ANSI;
non-TTY stdout disables colour automatically.

## Build and verify

```sh
source ./env.sh
blood check
blood test
blood build bloodharness.main -o ./bloodharness
./bloodharness --version
./bloodharness stats --json
```

Offline tests use `StubProvider`, `http.Client.Stub`, in-process loopback `http.App` servers,
`MemFs`/`TempDir`, `Env.Test`, `Process.Test`, `Stdio.Capture`, `Random.Fixed/Live` and
`Clock.Fixed/Test/Live`. No test requires the network.
