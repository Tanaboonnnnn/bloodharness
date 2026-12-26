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
    CFG --> MAIN["main.run: --version, --help, stats, MCP discovery, dispatch"]
    MAIN --> MODE["cli / repl"]
    MODE --> PROMPT["prompt.build_with_agents + load_project_context + skills catalog + MCP instructions → frozen system prompt"]
    MODE --> SPECS["tools.specs(cfg.tools) → frozen tool declarations (built-in + skill + subagent + MCP + custom)"]
    MODE --> SESS["session: open / create / fork / continue / picker → model_messages"]
    MODE --> SKILLS["skills.discover → catalog + skill tool"]
    MODE --> CMDS["commands.discover → custom commands + /init /review"]
    MODE --> MCP["mcp.discover → tool entries + instructions entries"]
    MODE --> AGENTS["agents.discover → agents section + subagent tool"]
    MODE --> HOOKS["hooks: on_start"]
    MODE --> AGENT["agent.run_turn"]
    AGENT --> CTX["context: should_compact / cut_index / summarize"]
    AGENT --> PROV["provider.stream"]
    PROV --> AUTH["auth.resolve → auth.json / env / oauth refresh"]
    PROV --> WIRE["wire_openai / wire_anthropic / wire_codex"]
    WIRE --> SSE["SSE events → StreamEvent"]
    SSE --> AGENT
    AGENT --> EXEC["tools.execute (read/bash/edit/write/grep/glob/ls/skill/subagent/mcp__*/custom)"]
    EXEC --> MCP
    EXEC --> SKILLS
    EXEC --> HOOKS
    AGENT --> HOOKS
    AGENT --> AGENTS
    AGENT --> SESS2["session.append_message / append_compaction / append_leaf → JSONL tree"]
    MODE --> THEME["theme: blood-red palette, mascot, markdown, diffs, usage footer"]
    CFG --> PLATFORM["platform: host OS, paths, shell, taskkill, browser, dirs"]
```

## Modules

| File | Namespace | Responsibility |
|---|---|---|
| `src/types.blood` | `bloodharness.types` | `Role`, `Block`, `Message`, `Usage`, `StopReason`, `ToolCall`, `ToolResult`, `ToolSpec`, `PartialToolCall`, `ProviderKind`, `ProviderError`, `ProviderAuth`, `ProviderOptions`, `ChatRequest`, `ChatResult`, `StreamEvent`, `WireRequest`, `VERSION` |
| `src/stats.blood` | `bloodharness.stats` | `estimate_tokens` (chars/4), message/request estimates, `Stats` + JSON with prompt/tools/MCP/skills split |
| `src/platform.blood` | `bloodharness.platform` | compile-time `host_os`, path joins/parent/relative/abs, shell command, `taskkill`, browser open, temp/config/data dirs |
| `src/prompt.blood` | `bloodharness.prompt` | preamble, tools list, per-tool rules, model, cwd, AGENTS.md discovery, skills catalog, MCP instructions, agents section |
| `src/tools.blood` | `bloodharness.tools` | tool schemas, tool-list parsing, read-only split, argument validation, execution + truncation, custom tools, MCP routing, `skill`/`subagent` specs |
| `src/skills.blood` | `bloodharness.skills` | `SKILL.md` discovery roots, frontmatter, catalog section, supporting files, body loader |
| `src/commands.blood` | `bloodharness.commands` | markdown command discovery, `$ARGUMENTS`/`$1..$N` expansion, `` !`shell` `` injection, built-in `/init` `/review` |
| `src/mcp.blood` | `bloodharness.mcp` | MCP config, JSON-RPC 2.0 framing, stdio transport, handshake, tool naming, discovery, execution |
| `src/hooks.blood` | `bloodharness.hooks` | hook config, tool matching, env/stdin payloads, process capture, exit-code semantics |
| `src/agents.blood` | `bloodharness.agents` | markdown/config agents, built-in `general`/`explore`, permissions, tool filtering |
| `src/config.blood` | `bloodharness.config` | CLI parsing, `config.json`, paths, model catalog, defaults, feature switches |
| `src/models.blood` | `bloodharness.models` | live model discovery per provider, 24 h cache, catalog fallback, reasoning levels |
| `src/theme.blood` | `bloodharness.theme` | blood-red palette, Caphar mascot, banner, diff/tool/usage lines, streaming markdown |
| `src/provider.blood` | `bloodharness.provider` | `Provider` service, `StubProvider`, `HttpProvider`, retry/backoff helpers, HTTP error classification |
| `src/wire_openai.blood` | `bloodharness.wire_openai` | Chat Completions request builder + SSE parser |
| `src/wire_anthropic.blood` | `bloodharness.wire_anthropic` | Messages request builder + SSE parser |
| `src/wire_codex.blood` | `bloodharness.wire_codex` | Responses (Codex) request builder + SSE parser |
| `src/oauth.blood` | `bloodharness.oauth` | PKCE, authorize URL, callback parsing, JWT account id, token exchange/refresh, device flow, `CallbackApp` |
| `src/auth.blood` | `bloodharness.auth` | `auth.json` store (0600), credential resolution, login/logout, refresh under lock |
| `src/session.blood` | `bloodharness.session` | JSONL tree store, active branch, leaf undo/redo, compaction replay, fork, list/latest, cwd scoping, previews |
| `src/context.blood` | `bloodharness.context` | compaction trigger, cut boundaries, summary prompt + call |
| `src/agent.blood` | `bloodharness.agent` | outer/inner loop, retries, overflow recovery, tool execution, permissions, hooks, subagents, abort, events |
| `src/repl.blood` | `bloodharness.repl` | interactive line-mode REPL, slash commands, session picker, streaming display |
| `src/jobs.blood` | `bloodharness.jobs` | Linux inspection workers and token accounting |
| `src/screen.blood` | `bloodharness.screen` | full-screen ANSI status and scrolling transcript |
| `src/checkpoint.blood` | `bloodharness.checkpoint` | in-memory undo for built-in file changes |
| `src/plugins.blood` | `bloodharness.plugins` | trusted local bundle loading |
| `src/cli.blood` | `bloodharness.cli` | `-p/--print`, `exec [--json]`, `exec review`, `init`, `login`, `logout`, `models`, `session`, `skill`, `agent`, `mcp` |
| `src/main.blood` | `bloodharness` | entry point, `--version`, `--help`, `stats`, MCP discovery/injection, `provide` block |

Every module has a sibling `src/<module>_tests.blood` with tests that run offline.

## Seams

- **Provider** is a `service` with one streaming method. `HttpProvider` is the real layer
  (HTTP + SSE + auth resolution); `StubProvider` is a scripted layer for tests and the agent
  loop. Wire adapters are pure: `build_request(req, auth) -> WireRequest` and a stateful
  `*Stream` with `feed(event_name, data) -> Vec<StreamEvent>` and `finish() -> ChatResult`.
- **Tools** are pure schema data plus one `execute` dispatcher. Read-only tools (`read`,
  `grep`, `glob`, `ls`, `skill`) are eligible for parallel execution; `read` and `ls` run in
  parallel via `std.tasks.par_map` in the agent loop, while `grep`/`glob` and mutating tools
  (`bash`, `edit`, `write`, MCP tools, custom tools, `subagent`) run sequentially and pass
  through the approval callback. Results are always assembled in the original call order.
  Tool validation enforces the enabled tool set (`tool not enabled: <name>`).
- **Skills** are discovered from global, `~/.agents`, cwd `.agents` and ancestor
  `.bloodharness/skills` roots (low → high precedence). The catalog is metadata-only; the
  `skill` tool loads the full body on demand. `skill` is auto-enabled only when at least one
  skill is advertised.
- **Commands** are markdown templates discovered from global and project commands
  directories; expansion is pure string work plus optional `` !`shell` `` blocks run through
  `bash -c`. Built-in `/init` and `/review` are embedded templates that custom commands can
  override.
- **MCP** is a stdio JSON-RPC 2.0 client with an exchange-closure transport seam
  (`(line, read, timeout_ns) -> Result<Option<str>, McpError>`), so the same `run_session`
  logic runs against a fake queue in tests and a real `IoChild` in `connect_and_run`. Tool
  specs and server instructions travel through `cfg.tools` as encoded entries
  (`mcp__<server>__<tool>\u{1F}<json>`, `mcp-instructions\u{1F}<json>`), which `tools.specs`
  and `prompt.mcp_instructions_section` parse. `agent.run_live` borrows a pool of linear
  connections across turns. Deferred search keeps server schemas outside the frozen prefix.
- **Hooks** are config-driven shell commands with `_with` variants that take an injected
  `exec` closure for deterministic offline tests; real wrappers spawn `bash -c`. The agent
  runs `before_tool` in a pre-pass, `after_tool` after execution/parallel results,
  `before_prompt` at turn start and `on_compaction` after a successful compaction; `repl` and
  `cli` run `on_start`.
- **Agents** are markdown/config definitions merged over built-ins (`general`, `explore`).
  `subagent` interception in `agent.run_turn` validates args, enforces depth 1, filters
  tools, and runs a synchronous child loop with a fresh in-memory session.
- **Session** is a plain struct + free functions; `Fs` is only needed at the save/load
  boundary. The agent owns the in-memory transcript and appends entries as it goes. Undo/redo
  are append-only `leaf` entries replayed by `open`.
- **Context** is pure math + one `Provider` call for the summary; the agent decides when to
  compact and persists the compaction entry.
- **Platform** is pure helpers taking `std.os.Os` (from compile-time `std.os.target()`), so
  POSIX and Windows behaviour are both unit-testable on Linux.
- **Theme** is pure ANSI string building; the REPL/CLI decide when to enable it (`is_tty`).

## Request lifecycle

1. `config.load_config(args)` parses flags, merges `config.json`, resolves cwd and paths.
2. `main.run` handles `--version`, `--help`, `stats`, invalid args; for `Repl`, `Print`,
   `Exec`, `Stats`, `ExecReview` and `Init` it discovers MCP servers (unless `--no-mcp` or
   `mcp.enabled: false`), prints server/config errors to stderr, and injects MCP tool and
   instruction entries into `cfg.tools`.
3. `cli`/`repl` resolves the session (`--continue`, `--resume [id]`, `--session`, `--fork`,
   the cwd-scoped picker, or new), runs `on_start` hooks, discovers skills/commands/agents,
   builds the frozen system prompt + tool specs once, and creates `AgentState` with
   `session.model_messages(session)`.
4. `agent.run_turn` runs `before_prompt` hooks, appends the user message, checks compaction,
   streams the request with retries, appends the assistant message, executes tool calls
   (each gets a result; `before_tool`/`after_tool` hooks wrap them; `subagent` calls run a
   child loop), appends the tool message, and loops until the model stops calling tools or a
   limit/abort is hit.
5. Every message, compaction and leaf entry is appended to the session JSONL; originals
   survive compaction.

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
- `stats --json` measures the base system prompt (no project context) + enabled built-in
  tool declarations + MCP tool declarations. The prompt already includes the skills catalog.
  `overhead_tokens = prompt_tokens + tools_tokens + mcp_tools_tokens`.
  `tools_*`/`tool_count` cover built-in tools (including `skill`, `subagent` and custom
  tools); `mcp_tools_*` cover MCP tools; `skills_*` cover the catalog only.
- Default: **859 tokens** (prompt 290 + tools 569, 5 tools including `subagent`).
  - One skill (`release`, 60-char description): **1,013 tokens** (prompt 381 including skills 82 + tools 632, 6 tools).
  - MCP mock server (2 tools + instructions): **1,029 tokens** (prompt 351 + tools 569 +
    mcp 109, 5 tools).
  - One skill + MCP: **1,185 tokens** (prompt 444 including skills 82 + tools 632 + mcp 109, 6 tools).
  - `--tools all`: **1,280 tokens** (prompt 347 + tools 933, 8 tools).
- Prefix freeze: the system prompt and tool declarations are built once per session and stored
  in `AgentOptions`; they stay byte-identical for every request until an explicit `/model`,
  `/provider` or `/mcp reload` change rebuilds them (and records a `model_change` entry when
  the model/provider changes). A stable prefix keeps the provider's prompt cache warm
  (`prompt_tokens_details.cached_tokens` on OpenAI, `cache_read_input_tokens` on Anthropic).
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
{"type":"leaf","id":"...","parentId":"...","timestamp":"...","targetId":"...","previousLeaf":"..."}
```

The active branch is leaf → root (reversed to root → leaf). `open` replays entries in file
order: a `leaf` entry sets the active leaf to `targetId` (or `None` when omitted), other
entries advance it to their own id. `/undo` appends a `leaf` entry pointing at the parent of
the last user message; `/redo` appends a `leaf` entry pointing at the undone entry's
`previousLeaf`. `model_messages` applies the latest compaction:
`[compaction_message(summary)]` + messages from `firstKeptEntryId` to the compaction entry +
messages after it. Originals remain in the file.

Session summaries carry `updated` (last entry timestamp), `messages`, `preview` (first user
message, flattened and truncated to 60 chars), `provider`, `model` and `path`. `list_sessions`
sorts newest-first; `sessions_for_cwd` filters by the header `cwd` for `/sessions`,
`session list` and the picker.

## Compaction

- **Trigger** — reserve the configured output (including any increase for Anthropic
  thinking), then the smaller of 2,048 tokens or one eighth of remaining space. Within a
  tool loop, carry forward a positive difference between reported input and the estimate.
- **Cut** — target half the remaining input budget after system and tools, up to 20,000
  tokens. Keep tool calls with their results. If an active task alone takes too much space,
  retain the latest group and include the active request in the summary.
- **Local first** — when successful reads and searches repeat retained output exactly,
  preserve instructions and arguments and reference the matching result. Errors, mutations
  and substantive replies require model summarization. Manual `/compact` uses the model.
- **Summary** — include the previous summary once. Auto mode excerpts the first 3 KiB and
  last 1 KiB of successful read/search outputs exceeding 8 KiB. Errors stay intact.
  The summary request reserves up to 4,096 tokens. Reject an oversized summary request
  before sending. Auto mode only commits a smaller transcript that fits the input budget.
- **Replay** — provider-specific signed thinking or encrypted reasoning travels with
  assistant messages in JSONL. Only the matching adapter and model replay these blocks.
- **Persist:** a `compaction` entry (`summary`, `firstKeptEntryId`, `tokensBefore`); the model
  context becomes `[compaction_message] + kept`. A failed, empty or length-truncated summary
  is never persisted.
- **Overflow:** one forced compaction + retry per user turn; `/compact [instructions]` runs
  the same path manually.
- **Hook:** `on_compaction` runs after a successful compaction with
  `{"event","tokens_before","tokens_after","summary"}` on stdin; exit 2 emits an error event
  but does not undo the compaction.

## Theme

Blood-red palette: crimson `#DC143C` (`\x1b[38;2;220;20;60m`), arterial `#B22234`, dark blood
`#8B0000`, ember `#FF6347`, rose `#FFA0AA`, bone `#F5EBE6`, ash `#8C8282`, with 256-colour
fallbacks (`161`, `124`, `88`, `203`, `217`, `255`, `245`). The banner shows the Caphar
capybara mascot in crimson with the wordmark and tagline. `--theme plain` emits no ANSI;
non-TTY stdout disables colour automatically; `/theme` switches at runtime.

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
