# bloodharness architecture

`bloodharness` is a pure-Blood terminal coding-agent harness. It is a single native binary
built from flat modules under `src/`, with no runtime dependencies and no desktop UI.

## Data flow

```
stdin / CLI args
      │
      ▼
   config ──► Config (provider, model, cwd, tools, permissions, paths, command)
      │
      ▼
   main ──► cli / repl
      │        │
      │        ├─ prompt.build + prompt.load_project_context ──► frozen system prompt
      │        ├─ tools.specs(cfg.tools) ───────────────────────► frozen tool declarations
      │        └─ session (open / create / fork / continue) ────► Session + model_messages
      │
      ▼
   agent.run_turn ──► Provider.stream ──► wire_openai / wire_anthropic / wire_codex
      │                    │                       │
      │                    │                       └─ SSE events ──► StreamEvent
      │                    └─ auth.resolve ──► auth.json / env / oauth refresh
      │
      ├─ context.should_compact / cut_index / summarize ──► compaction entry
      ├─ tools.execute (read/bash/edit/write/grep/glob/ls) ──► ToolCallOutcome
      └─ session.append_message / append_compaction ──► JSONL tree
```

## Modules

| File | Namespace | Responsibility |
|---|---|---|
| `src/types.blood` | `bloodharness.types` | `Role`, `Block`, `Message`, `Usage`, `StopReason`, `ToolCall`, `ToolResult`, `ToolSpec`, `PartialToolCall`, `ProviderKind`, `ProviderError`, `ProviderAuth`, `ProviderOptions`, `ChatRequest`, `ChatResult`, `StreamEvent`, `WireRequest` |
| `src/stats.blood` | `bloodharness.stats` | `estimate_tokens` (chars/4), message/request estimates, `Stats` + JSON |
| `src/prompt.blood` | `bloodharness.prompt` | preamble, tools list, per-tool rules, model, cwd, AGENTS.md discovery |
| `src/tools.blood` | `bloodharness.tools` | tool schemas, tool-list parsing, read-only split, arg validation, execution + truncation |
| `src/config.blood` | `bloodharness.config` | CLI parsing, `config.json`, paths, model catalog, defaults |
| `src/theme.blood` | `bloodharness.theme` | blood-red palette, Caphar mascot, banner, diff/tool/usage lines, streaming markdown |
| `src/provider.blood` | `bloodharness.provider` | `Provider` service, `StubProvider`, `HttpProvider`, retry/backoff helpers, HTTP error classification |
| `src/wire_openai.blood` | `bloodharness.wire_openai` | Chat Completions request builder + SSE parser |
| `src/wire_anthropic.blood` | `bloodharness.wire_anthropic` | Messages request builder + SSE parser |
| `src/wire_codex.blood` | `bloodharness.wire_codex` | Responses (Codex) request builder + SSE parser |
| `src/oauth.blood` | `bloodharness.oauth` | PKCE, authorize URL, callback parsing, JWT account id, token exchange/refresh, device flow, `CallbackApp` |
| `src/auth.blood` | `bloodharness.auth` | `auth.json` store (0600), credential resolution, login/logout |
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
  `grep`, `glob`, `ls`) run in parallel; mutating tools (`bash`, `edit`, `write`) run
  sequentially and pass through the approval callback.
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
5. Every message and compaction is appended to the session JSONL; the file is append-only in
   content (atomic rewrite of the accumulated lines) and originals survive compaction.

## Token budget

- One formula everywhere: `estimate_tokens(text) = (len + 3) / 4` (UTF-8 bytes, ceil).
- `stats --json` measures the base system prompt (no project context) + enabled tool
  declarations: `overhead_tokens = prompt_tokens + tools_tokens`.
- Default: 644 tokens (prompt 196 + tools 448, 4 tools). All 7 tools: 1,066 tokens.
- Prefix freeze: the system prompt and tool declarations are built once per session and stored
  in `AgentOptions`; they are byte-identical for every request until an explicit `/model` or
  `/provider` change rebuilds them and records a `model_change` entry.

## Session format

One JSON object per line. First line is the header:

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

The active branch is leaf → root (reversed to root → leaf). `model_messages` applies the latest
compaction: `[compaction_message(summary)]` + messages from `firstKeptEntryId` to the compaction
entry + messages after it. Originals remain in the file.

## Compaction

- Trigger: `estimate_request(system, tools, messages) > contextWindow − 16384`.
- Cut: walk back accumulating `estimate_message` until ≥ 20,000 tokens, then advance to the
  next `User` message or plain `Assistant` message (never a `Tool` message).
- Summary: one `Provider.stream` call with `SUMMARY_SYSTEM` and the serialized conversation
  (`[User]:`, `[Assistant]:`, `[Assistant tool calls]:`, `[Tool result name]:`), previous
  summary when updating, read/modified file lists. Sections: Goal, Constraints & Preferences,
  Progress (Done / In Progress / Blocked), Key Decisions, Next Steps, Critical Context, plus
  `<read-files>` / `<modified-files>`.
- Persist a `compaction` entry (`summary`, `firstKeptEntryId`, `tokensBefore`); replace the
  model context with `[compaction_message] + kept`. A failed or truncated summary is never
  persisted.
- Overflow: one forced compaction + retry per user turn.

## Theme

Blood-red palette: crimson `#DC143C` (`\x1b[38;2;220;20;60m`), arterial `#B22234`, dark blood
`#8B0000`, ember `#FF6347`, rose `#FFA0AA`, bone `#F5EBE6`, ash `#8C8282`, with 256-colour
fallbacks (`161`, `124`, `88`, `203`, `217`, `255`, `245`). The banner shows the Caphar
capybara mascot in crimson with the wordmark and tagline. `--theme plain` emits no ANSI.

## Build and verify

```sh
source ./env.sh
blood check
blood test
blood build bloodharness.main -o ./bloodharness
./bloodharness --version
./bloodharness stats --json
```
