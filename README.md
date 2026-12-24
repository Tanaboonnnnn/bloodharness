# bloodharness

A pure-[Blood](https://blood-lang.org) terminal coding-agent harness: light, fast,
token-efficient, and fully featured. One static binary, no runtime dependencies, no desktop app.

```
        .-~~~-.          bloodharness  v0.1.0
      .'  . .  '.        Caphar the capybara · arterial coding agent
     /  (o   o)  \
    |  .-------.  |
    | (  .---.  ) |
     \ '-------' /
      '-._____.-'
        _|   |_
```

## Highlights

- **Three providers, one loop**
  - `openai` — OpenAI-compatible Chat Completions (`/chat/completions` SSE + `tool_calls`)
  - `anthropic` — Anthropic Messages (`/v1/messages` SSE + `tool_use` / `tool_result`)
  - `openai-codex` — OpenAI OAuth (ChatGPT/Codex subscription): PKCE S256 + localhost callback
    `http://localhost:1455/auth/callback`, token exchange/refresh at `auth.openai.com`, account
    id from the JWT claim, then the OpenAI Responses API at
    `chatgpt.com/backend-api/codex/responses`
- **Token-efficient by construction** — the default system prompt + 4 tool schemas cost
  **644 tokens** at chars/4 (goal: ≤ 1,200). `grep`, `glob`, `ls` are opt-in (`--tools`).
  The system prompt and tool declarations are frozen for the session (prefix cache friendly).
- **Four default tools** — `read` (2000 lines / 50 KB head, line numbers, continuation notice),
  `bash` (last 50 KB tail + full output to a temp file), `edit` (exact unique non-overlapping
  `edits[{oldText,newText}]`), `write`. Opt-in: `grep` (100 matches, 500 chars/line), `glob`
  (1000 results), `ls` (500 entries).
- **Agent loop** — outer follow-up + inner tool-call loop; parallel read-only tools, sequential
  mutating tools; every tool call gets a result (unknown tool, invalid args, denial, abort
  included); 3 retries with 2 s base exponential backoff capped at 60 s for transient errors;
  one compact-and-retry on context overflow; max turns; Ctrl-C abort.
- **Compaction** — auto-compacts at `contextWindow − 16384`, keeps ~20k recent tokens, cuts
  only at user/assistant boundaries (never tool results), writes a structured summary
  (Goal / Constraints & Preferences / Progress / Key Decisions / Next Steps / Critical Context
  + read/modified files). Originals stay in the session file. `/compact` for manual runs.
- **Sessions** — JSONL tree at `~/.local/share/bloodharness/sessions/<id>.jsonl` with
  `message`, `model_change`, `compaction`, `label`, `session_info` entries. `--continue`,
  `--resume <id>`, `--session <id>`, `--fork <id>`.
- **Blood-red theme** — crimson/arterial truecolor with a 256-colour fallback, streaming
  markdown via `pkg/md`, diff colouring, tool lines, usage footer. `--theme plain` disables
  ANSI.
- **Permissions** — interactive mode asks `y/N/a` for `bash`/`edit`/`write`; `--yolo` allows
  all; `--readonly` denies mutating tools; headless `exec` auto-approves unless `--readonly`.

## Build

Requires Blood 0.0.22 and Clang 16+ (see `env.sh` for the toolchain paths on this machine).

```sh
source ./env.sh
blood check
blood test
blood build bloodharness.main -o ./bloodharness
./bloodharness --version
./bloodharness stats --json
```

## Usage

```sh
# interactive REPL
./bloodharness
./bloodharness --provider anthropic --model claude-sonnet-4-5
./bloodharness --provider openai-codex --model gpt-5.3-codex

# headless
./bloodharness -p "summarize src/main.blood"
./bloodharness exec "fix the failing test" --json

# OAuth login (ChatGPT/Codex subscription)
./bloodharness login openai            # browser PKCE on http://localhost:1455/auth/callback
./bloodharness login openai --device   # device-code fallback
./bloodharness logout

# models and overhead
./bloodharness models [--json]
./bloodharness stats [--json]
```

### Options

```
--provider <openai|anthropic|openai-codex>   --model <id>
--cwd <dir>                                  --max-turns <n>       (default 50)
--yolo                                       --readonly
--tools <grep,glob,ls|all|default>           --no-context-files
--base-url <url>                             --theme <blood|plain>
--continue                                   --resume <id>
--session <id>                               --fork <id>
--version, -v                                --help, -h
```

### REPL slash commands

`/help` · `/model [id]` · `/provider [name]` · `/new` · `/resume <id>` · `/fork [entry-id]` ·
`/compact [instructions]` · `/context` · `/export [path]` · `/quit`

### Headless output

- `-p/--print "prompt"` prints only the final assistant text.
- `exec "prompt"` streams human-readable text and tool lines.
- `exec "prompt" --json` emits one JSON object per line: `turn_start`, `text_delta`,
  `thinking_delta`, `tool_call`, `tool_result`, `usage`, `compaction`, `retry`, `error`,
  `turn_end`, `done`.

## Configuration

- `~/.config/bloodharness/config.json` — optional camelCase settings: `provider`, `model`,
  `maxTurns`, `tools`, `baseUrl`, `theme`, `contextWindow`, `maxTokens`, `temperature`, `yolo`,
  `readonly`, `noContextFiles`. CLI flags override the file.
- `~/.config/bloodharness/auth.json` — credentials, mode 0600, keyed by provider id. API keys
  can also come from `OPENAI_API_KEY` / `ANTHROPIC_API_KEY`.
- `~/.local/share/bloodharness/sessions/<id>.jsonl` — session trees.
- Project context: `AGENTS.override.md`, `AGENTS.md`, or `CLAUDE.md` from the agent config
  directory and the cwd ancestors (root → cwd), wrapped as `<project_instructions>`.
  `--no-context-files` disables discovery.

## Token budget

`./bloodharness stats --json` reports the harness overhead measured with one formula everywhere
(`chars/4`, ceil over UTF-8 bytes):

```json
{"overhead_tokens":644,"prompt_bytes":784,"prompt_tokens":196,"tools_bytes":1791,"tools_tokens":448,"tool_count":4,"estimate":"chars/4"}
```

- `prompt_bytes`/`prompt_tokens`: base system prompt (preamble, tools list, per-tool rules,
  model, cwd) without project context.
- `tools_bytes`/`tools_tokens`: compact JSON declarations of the enabled tools.
- `overhead_tokens = prompt_tokens + tools_tokens` (goal ≤ 1,200; 1,066 with all seven tools).

## Architecture

Flat layout: `src/<module>.blood` with `namespace bloodharness.<module>` and sibling
`src/<module>_tests.blood`. See [docs/architecture.md](docs/architecture.md) for the module
map and the full contract in the project spec.

| Module | Role |
|---|---|
| `main` | entry point, arg parsing, `--version`, `--help`, `stats` |
| `config` | flags, `config.json`, paths, model catalog |
| `types` | transcript blocks, usage, stop reasons, provider errors, wire requests |
| `prompt` | system prompt sections, AGENTS.md discovery |
| `tools` | tool schemas, validation, execution, truncation, permissions |
| `provider` | `Provider` service, `StubProvider`, `HttpProvider` |
| `wire_openai` / `wire_anthropic` / `wire_codex` | wire request builders + SSE parsers |
| `oauth` / `auth` | PKCE, callback app, token exchange/refresh, credential store |
| `session` | JSONL tree store, active branch, compaction replay, fork |
| `context` | token estimation, compaction trigger/cut/summary |
| `agent` | the loop: retries, overflow, tools, permissions, abort, events |
| `theme` | blood-red palette, Caphar mascot, diff lines, streaming markdown |
| `repl` / `cli` | interactive REPL + slash commands; headless print/exec/login/logout/models |
| `stats` | chars/4 estimate and `stats --json` |

## Credits

- Mascot: **Caphar (Capy)**, the capybara — drawn in blood red.
- Built with [Blood](https://blood-lang.org) and its first-party packages (`http`, `http.tls`,
  `walk`, `regex`, `fuzzy`, `diff`, `md`, `syntax`).

## Status

Skeleton + contracts landed; provider wire adapters, tool execution, OAuth flows, the agent
loop, the REPL and headless commands are implemented in Wave 2 against the spec.
