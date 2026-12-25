<h1 align="center">bloodharness</h1>

<p align="center"><strong>A lightweight, fast, token-efficient coding-agent harness written entirely in Blood.</strong></p>

<p align="center">
  <a href="https://blood-lang.org"><img src="https://img.shields.io/badge/language-Blood%200.0.22-b91c1c?style=for-the-badge" alt="Language: Blood 0.0.22"></a>
  <a href="#testing--verification"><img src="https://img.shields.io/badge/tests-182%20offline-16a34a?style=for-the-badge" alt="Tests: 182 offline"></a>
  <a href="#what-it-is"><img src="https://img.shields.io/badge/pure-Blood-991b1b?style=for-the-badge" alt="Pure Blood"></a>
  <a href="#token-efficiency--footprint"><img src="https://img.shields.io/badge/overhead-644%20tokens-b22234?style=for-the-badge" alt="Overhead: 644 tokens"></a>
  <a href="#token-efficiency--footprint"><img src="https://img.shields.io/badge/binary-4.4%20MB-7f1d1d?style=for-the-badge" alt="Binary: 4.4 MB"></a>
  <a href="#token-efficiency--footprint"><img src="https://img.shields.io/badge/startup-3%20ms-1d4ed8?style=for-the-badge" alt="Startup: ~3 ms"></a>
  <a href="#token-efficiency--footprint"><img src="https://img.shields.io/badge/RSS-5.5%20MB-1d4ed8?style=for-the-badge" alt="RSS: 5.5 MB"></a>
</p>

```
   ▄█▄█▄   ██   ██       bloodharness  v0.1.0
    ▀█▀  ███████████     Caphar the capybara · arterial coding agent
         ████  ██  █
  ████████████████████▄  type /help for commands, /quit to exit
███████████████████████
▀▀████████████████████▀
  ██████████████▄▄
  ████████████████
   ██  ██  ██  ██
   ██  ██  ██  ██
```

**bloodharness** is a terminal coding agent — a REPL plus a headless `exec`/`-p` mode — written
entirely in [Blood](https://blood-lang.org) (compiler 0.0.22). It talks to OpenAI-compatible
and Anthropic-style APIs, supports a real OpenAI Codex (ChatGPT subscription) OAuth login, and
ships as one native binary with no runtime dependencies. Every line in this repository is
Blood: there is no C, Rust, JavaScript or Python in the source tree.

It is built to be **small in every dimension that costs you**: ~644 tokens of harness overhead
instead of thousands, a few-millisecond start-up, 5.5 MB of RSS, and a frozen prompt prefix so
your input stays in the provider's prompt cache.

## Screenshot

![bloodharness REPL running against the scripted mock LLM server](docs/shots/repl.png)

*The interactive REPL on Linux against the scripted mock LLM server (no real API key): the
Caphar capybara banner, the bordered input box, streaming reply, `read` / `write` / `bash`
tool lines, the unified diff for the written note, the usage footer and `/context`.*

![bloodharness headless exec running against the scripted mock LLM server](docs/shots/exec.png)

*Headless `exec "read README.md"` against the same mock: the four-step tool loop and final
answer, plain output as scripts see it.*

## Table of contents

- [Screenshot](#screenshot)
- [What it is](#what-it-is)
- [Token efficiency & footprint](#token-efficiency--footprint)
- [Features](#features)
- [Install](#install)
- [Quick start](#quick-start)
- [Providers & authentication](#providers--authentication)
- [CLI usage](#cli-usage)
- [Configuration & file paths](#configuration--file-paths)
- [Architecture](#architecture)
- [Testing & verification](#testing--verification)
- [Limitations & roadmap](#limitations--roadmap)
- [Credits](#credits)

## What it is

A coding-agent harness is the loop between a terminal and an LLM: it builds a system prompt,
declares tools, streams the model's reply, runs the tools the model asks for, feeds results
back, and persists the conversation. bloodharness does exactly that, in one static binary:

- **Three wire protocols, one agent loop.** OpenAI Chat Completions, Anthropic Messages, and
  the OpenAI Responses API for Codex OAuth — each with its own streaming SSE parser and tool
  call format, all feeding the same loop.
- **Four default tools** — `read`, `bash`, `edit`, `write` — with `grep`, `glob`, `ls` opt-in.
- **A real OAuth flow** for ChatGPT/Codex subscriptions: PKCE S256, a localhost callback on
  port 1455 with a pasted-URL fallback, device-code login, token refresh, and a 0600
  `auth.json` store.
- **Sessions as a JSONL tree** you can continue, resume and fork, with automatic compaction
  that keeps the conversation inside the model's context window.
- **A blood-red terminal theme** with the Caphar capybara mascot, streaming markdown, diff
  colouring and a usage footer — or `--theme plain` for scripts.

## Token efficiency & footprint

Harness overhead is what every request pays before your code or question is even read.
bloodharness keeps it at **644 tokens** with the default four tools (196 system prompt + 448
tool declarations, measured with the same `chars/4` formula everywhere), against a 1,200-token
goal:

| Metric | Target | Measured | How it is measured |
|---|---|---|---|
| Harness overhead (default 4 tools) | ≤ 1,200 tokens | **644 tokens** (prompt 196 + tools 448) | `./bloodharness stats --json` |
| Harness overhead (all 7 tools) | — | **1,066 tokens** | `--tools all` then `stats --json` |
| Binary size | — | **~4.4 MB** (4,549,744 bytes) | `ls -l ./bloodharness` |
| Startup (`--version`, median) | ≤ 50 ms | **~1.3–4.5 ms** (median of 5 runs) | wall time of `./bloodharness --version` |
| Peak RSS (headless `exec` vs. a local mock) | ≤ 25 MB | **~5.5 MB** | `wait4` `ru_maxrss` on the `exec` process |

What makes the numbers small:

- **A tiny prompt.** No `<docs>` catalogue, no multi-page instructions. A preamble, the tool
  list, one line of rules per tool, the model and the cwd. Project instructions (`AGENTS.md`)
  are the only addition, and only when present.
- **Compact tool schemas.** Four tools by default; `grep`, `glob`, `ls` cost tokens only when
  you ask for them with `--tools`.
- **Prefix freeze.** The system prompt and tool declarations are built once per session and
  stay byte-identical for every request until you change model or provider — so the
  provider's prompt cache hits on every turn.
- **Truncation at the source.** `read` caps at 2,000 lines / 50 KB with a continuation notice,
  `bash` keeps the last 50 KB in context and writes the full output to a temp file, `grep`
  returns 100 matches with 500-char lines.
- **Compaction instead of context bloat.** One structured summary replaces old turns; the
  originals stay in the session file.

## Features

- **Providers**
  - `openai` — OpenAI-compatible Chat Completions: `POST <base>/chat/completions`, `stream:
    true`, `stream_options.include_usage`, delta `content` / `reasoning_content`,
    `delta.tool_calls` by index, `finish_reason`, `data: [DONE]`, usage with cached tokens.
  - `anthropic` — Anthropic Messages: `POST <base>/v1/messages`, `system` text block,
    `text` / `tool_use` content blocks, `tool_result` user blocks, `message_start` /
    `content_block_*` / `message_delta` / `message_stop` events, cache-read input tokens.
  - `openai-codex` — OpenAI OAuth (ChatGPT/Codex subscription): PKCE S256 login with localhost
    callback `http://localhost:1455/auth/callback`, token exchange/refresh at
    `auth.openai.com`, `chatgpt_account_id` from the JWT claim, then the Responses API at
    `https://chatgpt.com/backend-api/codex/responses` with `chatgpt-account-id`,
    `OpenAI-Beta: responses=experimental`, `function_call` items and `function_call_output`.
  - Any OpenAI-compatible or Anthropic-compatible endpoint via `--base-url` (local
    gateways, proxies, mocks).
- **Tools**
  - `read` — numbered lines, 2,000-line / 50 KB head cap, `offset`/`limit`, continuation
    notice, binary-file detection.
  - `bash` — runs `bash -c` in the cwd, concatenates stdout/stderr, appends the exit code,
    120 s default timeout (up to 600 s), tail-trims output to the last 50 KB and spills the
    full log to `$TMPDIR/bloodharness-bash-<pid>-<n>.log`.
  - `edit` — exact-match replacements from `edits[{oldText,newText}]`; every `oldText` must
    match exactly once and edits must not overlap; BOM/CRLF preserved; unified diff returned.
  - `write` — creates parent directories, writes atomically, returns a unified diff.
  - Opt-in (`--tools grep,glob,ls` or `--tools all`): `grep` (literal/regex, ignoreCase, glob
    filter, 100 matches, 500-char lines, limit up to 1000), `glob` (gitignore-aware walk,
    sorted, 1,000 results), `ls` (sorted, 500 entries).
- **Agent loop** — outer follow-up and inner tool-call loop; read-only tools (`read`, `ls`)
  run in parallel, mutating and search tools sequentially; every tool call always gets a
  result (unknown tool, invalid arguments, denial, abort included); up to 3 retries with
  exponential backoff (2 s, 4 s, 8 s) for transient provider errors; one compact-and-retry
  when the context overflows; `--max-turns` (default 50) per prompt; Ctrl-C aborts a turn
  without exiting the REPL.
- **Compaction** — triggers at `contextWindow − 16,384` tokens, cuts back ~20,000 tokens at
  user/assistant boundaries (never in the middle of a tool result), and asks the model for a
  structured summary: Goal, Constraints & Preferences, Progress (Done / In Progress /
  Blocked), Key Decisions, Next Steps, Critical Context, plus read and modified files.
  `/compact [instructions]` runs it by hand.
- **Sessions** — append-only JSONL tree under `~/.local/share/bloodharness/sessions/` with
  `message`, `model_change`, `compaction`, `label` and `session_info` entries. `--continue`,
  `--resume <id>`, `--session <id>`, `--fork <id>`.
- **Permissions** — the interactive REPL asks `y/N/a` before `bash`, `edit` and `write`;
  `--yolo` allows everything; `--readonly` denies every mutating tool; headless runs
  auto-approve unless `--readonly` is set.
- **Theme** — crimson/arterial truecolor palette with a 256-colour fallback, the Caphar
  capybara banner, streaming markdown via `pkg/md`, coloured tool lines, unified diffs and a
  usage footer (`in · out · cache · ctx · tools`). `--theme plain` disables ANSI.
- **Headless modes** — `-p/--print` for the final answer only, `exec` for human-readable
  streaming, `exec --json` for one JSON event per line.

## Install

Prebuilt Linux x86_64 binaries are attached to
[GitHub Releases](https://github.com/Tanaboonnnnn/bloodharness/releases).

```sh
curl -fsSL https://raw.githubusercontent.com/Tanaboonnnnn/bloodharness/main/install.sh | sh
```

The script downloads the latest release asset (`bloodharness-linux-x86_64`), installs it to
`${BLOODHARNESS_INSTALL_DIR:-$HOME/.local/bin}/bloodharness`, runs `bloodharness --version`,
and prints a PATH hint if that directory is not on your PATH. Pin a release with
`sh install.sh --version v0.1.0`.

Manual download:

```sh
curl -fsSL -o bloodharness https://github.com/Tanaboonnnnn/bloodharness/releases/latest/download/bloodharness-linux-x86_64
chmod +x bloodharness
mv bloodharness ~/.local/bin/
```

Build from source instead (requires the **Blood 0.0.22** toolchain and **clang-19**):

```sh
git clone https://github.com/Tanaboonnnnn/bloodharness.git && cd bloodharness
sh install.sh --from-source     # or: source ./env.sh && blood build bloodharness.main -o ./bloodharness
```

### Windows

**WSL2 (works today).** Run the Linux binary inside WSL2: follow the Linux install above in
your WSL2 shell. The `bash` tool then runs Linux commands, Windows drives are visible under
`/mnt/c`, and the POSIX config/data paths apply.

**Native Windows (experimental).** Blood 0.0.22 supports Windows only experimentally: native
builds need PowerShell 7, Clang 16+, `lld-link`, MSVC C++ Build Tools and the Windows SDK
(see Blood's `docs/windows-bootstrap.md`). `install.sh` detects MINGW/MSYS/CYGWIN and points
you to `install.ps1` or WSL2.

```powershell
pwsh -File install.ps1
```

`install.ps1` downloads the `bloodharness-windows-x86_64.exe` release asset if one is
published, otherwise builds from source with
`blood build bloodharness.main -o bloodharness.exe`, installs to
`%LOCALAPPDATA%\bloodharness\bin\bloodharness.exe`, runs `bloodharness --version` and prints
a PATH hint. Pass `-FromSource` to skip the download, `-Version vX.Y.Z` to pin a release, or
`-InstallDir DIR` to change the target directory.

On Windows the platform layer keeps the same CLI and tool names but adapts the OS calls:

- the `bash` tool runs `cmd /C <command>` through `%COMSPEC%` (the tool schema says `cmd /C`
  on Windows; POSIX keeps `bash -c`);
- timeouts kill the process tree with `taskkill /T /F /PID <pid>` (POSIX keeps `ps` + `SIGKILL`);
- OAuth login opens the browser with `cmd /C start "" "<url>"` (Linux `xdg-open`, macOS `open`);
- config lives under `%APPDATA%\bloodharness` and sessions under `%LOCALAPPDATA%\bloodharness`
  when `XDG_CONFIG_HOME`/`XDG_DATA_HOME` are unset (falling back to `%USERPROFILE%\AppData`);
- truncated tool output spills to `%TEMP%`, `%TMP%` or `%TMPDIR%`, else `%LOCALAPPDATA%\Temp`;
- path joins and relative paths use native `\` separators.

Limitations: native Windows is not tested on real Windows hardware in this repository's
verification (the platform helpers are unit-tested for both platforms on Linux); Blood's
`std.sys.Signals` is Linux/macOS only, so the REPL/agent Ctrl-C watcher is inactive on Windows
and Ctrl-C keeps its default behaviour. WSL2 is the tested path today.

## Quick start

Working from a source checkout requires Blood 0.0.22 and Clang 16+.

```sh
source ./env.sh                 # toolchain paths on the reference machine
blood check                     # type/effect check
blood test                      # offline test suite
blood build bloodharness.main -o ./bloodharness

./bloodharness --version        # bloodharness 0.1.0
./bloodharness stats --json     # harness overhead
```

Set a key and start talking:

```sh
export OPENAI_API_KEY=sk-...    # or ANTHROPIC_API_KEY=sk-ant-...
./bloodharness -p "summarize src/main.blood"
./bloodharness                  # interactive REPL
```

> `blood check` on a cold project on a 2 GB machine can peak around 1.4 GB. Warm the modules
> you are editing first (`blood check src/<module>.blood`) and see
> [docs/field-guide.md](docs/field-guide.md) for the rest of the Blood gotchas we hit.

## Providers & authentication

| Provider | Endpoint | Credential | Where it comes from |
|---|---|---|---|
| `openai` | `<base>/chat/completions` (default `https://api.openai.com/v1`) | `Authorization: Bearer <key>` | `auth.json` → `OPENAI_API_KEY` |
| `anthropic` | `<base>/v1/messages` (default `https://api.anthropic.com`) | `x-api-key: <key>` | `auth.json` → `ANTHROPIC_API_KEY` |
| `openai-codex` | `<base>/responses` (default `https://chatgpt.com/backend-api/codex`) | `Authorization: Bearer <access>` + `chatgpt-account-id` | OAuth login stored in `auth.json`, refreshed automatically |

**Precedence:** a stored credential owns the provider — it beats the environment variable,
and a failed refresh never silently falls back to an env key. API keys can be placed in
`auth.json` as `{"type":"api_key","key":"..."}` (see below) or simply exported.

### OpenAI (API key)

```sh
export OPENAI_API_KEY=sk-...
./bloodharness --provider openai --model gpt-5.2
```

### Anthropic (API key)

```sh
export ANTHROPIC_API_KEY=sk-ant-...
./bloodharness --provider anthropic --model claude-sonnet-4-5
```

Anthropic OAuth-style tokens (`sk-ant-oat…`) are sent as `Authorization: Bearer` with
`anthropic-beta: claude-code-20250219,oauth-2025-04-20` instead of `x-api-key`.

### OpenAI Codex (ChatGPT subscription, OAuth)

```sh
./bloodharness login openai            # browser PKCE: opens auth.openai.com, callback on http://localhost:1455/auth/callback
./bloodharness login openai --device   # no browser? print a code, enter it at auth.openai.com/codex/device
./bloodharness --provider openai-codex --model gpt-5.3-codex
./bloodharness logout                  # remove stored credentials (or: logout openai)
```

- PKCE S256 with a random verifier and state; the client id is the public ChatGPT/Codex CLI
  client id.
- The local callback server listens on `127.0.0.1:1455` at `/auth/callback`. If the port is
  busy, the login prints the authorize URL and accepts the pasted redirect URL on stdin.
- The token response must contain `access_token`, `refresh_token` and `expires_in`; the
  account id is read from the `https://api.openai.com/auth` → `chatgpt_account_id` JWT claim.
- Tokens refresh automatically when less than 5 minutes remain, under a lock file, and the
  refreshed credential is persisted.
- Requests carry `Authorization: Bearer`, `chatgpt-account-id`, `OpenAI-Beta:
  responses=experimental`, `originator: bloodharness`, and `session-id` /
  `x-client-request-id` headers.

### Custom endpoints

```sh
./bloodharness --provider openai --base-url http://127.0.0.1:8080/v1 --model local-model
./bloodharness --provider anthropic --base-url https://gateway.example.com
```

A `--base-url` ending in `/chat/completions`, `/v1/messages` or `/responses` is used as-is.

## CLI usage

```text
bloodharness [options] [command]
  (none)                    interactive line-mode REPL
  -p, --print "prompt"      print the final response and exit
  exec "prompt" [--json]    one prompt headless; --json emits JSONL events on stdout
  login openai [--device]   OpenAI OAuth login (browser PKCE or device code)
  logout [provider]         remove stored credentials (all when no provider)
  models [--json]           list known models for the configured provider
  stats [--json]            harness overhead measurement
  --version, -v             print "bloodharness 0.1.0"
  --help, -h                help text

options (before or after the command):
  --provider <openai|anthropic|openai-codex>     --model <id>
  --cwd <dir>                                    --max-turns <n>   (default 50)
  --yolo                                         --readonly
  --tools <grep,glob,ls|all|default>             --no-context-files
  --base-url <url>                               --theme <blood|plain>
  --continue, -c                                 --resume <id>
  --session <id>                                 --fork <id>
```

Exit codes: `0` on success; `1` for invalid arguments, provider/auth errors, an aborted turn
or a failed command (the message goes to stderr as `error: <message>`).

### Headless output

- `-p/--print "prompt"` writes only the final assistant text to stdout; tool lines and errors
  go to stderr. No ANSI.
- `exec "prompt"` streams readable text, tool lines and a usage footer.
- `exec "prompt" --json` writes one JSON object per line on stdout:

```json
{"type":"turn_start","turn":1}
{"type":"text_delta","text":"..."}
{"type":"thinking_delta","text":"..."}
{"type":"tool_call","id":"call_1","name":"read","arguments":"{\"path\":\"a.txt\"}"}
{"type":"tool_result","id":"call_1","name":"read","content":"...","is_error":false,"diff":""}
{"type":"usage","input":10,"output":5,"cache_read":0,"cache_write":0,"total":15,"context_tokens":123}
{"type":"compaction","tokens_before":130000,"tokens_after":21000,"summary":"..."}
{"type":"retry","attempt":1,"delay_ms":2000,"reason":"..."}
{"type":"error","message":"..."}
{"type":"turn_end","stop":"stop"}
{"type":"done","stop":"stop"}
```

`stop` is one of `pending`, `stop`, `length`, `tool_use`, `error`, `aborted`.

### Interactive REPL

The banner shows the model, provider, cwd and session id. Type a prompt and press Enter; the
assistant reply streams in markdown, tool calls print as coloured lines, and a usage footer
closes each turn. Ctrl-C clears the line or aborts the running turn; Ctrl-D exits.

| Slash command | What it does |
|---|---|
| `/help` | list the slash commands |
| `/model [id]` | show or change the model (rebuilds the prompt, records a `model_change`) |
| `/provider [name]` | show or change the provider |
| `/new` | start a new session |
| `/resume <id>` | open an existing session |
| `/fork [entry-id]` | fork the current session (optionally at an entry) |
| `/compact [instructions]` | summarize the conversation now |
| `/context` | show context usage for the current session |
| `/export [path]` | write the current transcript to a file |
| `/quit` (alias `/exit`) | leave the REPL |

Approval prompt for mutating tools: `allow <tool>? [y/N/a]` — `y` allows once, `a` allows
everything for the session, anything else denies (the model receives a denial result and can
continue).

## Configuration & file paths

| Path | Purpose |
|---|---|
| `~/.config/bloodharness/config.json` (`$XDG_CONFIG_HOME`) | optional default settings; CLI flags override |
| `~/.config/bloodharness/auth.json` (`$XDG_CONFIG_HOME`, mode 0600) | credentials keyed by provider id |
| `~/.local/share/bloodharness/sessions/<id>.jsonl` (`$XDG_DATA_HOME`) | session trees |

On Windows, when `XDG_CONFIG_HOME`/`XDG_DATA_HOME` are unset, config and `auth.json` live
under `%APPDATA%\bloodharness` and sessions under `%LOCALAPPDATA%\bloodharness`.

`config.json` accepts camelCase fields matching the flags: `provider`, `model`, `maxTurns`,
`tools` (array of names), `baseUrl`, `theme`, `contextWindow`, `maxTokens`, `temperature`,
`yolo`, `readonly`, `noContextFiles`. A missing or malformed file falls back to defaults.

`auth.json` shape:

```json
{
  "openai-codex": {
    "type": "oauth",
    "access": "...",
    "refresh": "...",
    "expires": 1767225600000,
    "accountId": "acct_...",
    "clientId": "app_EMoamEEZ73f0CkXaXp7hrann"
  },
  "openai": { "type": "api_key", "key": "sk-..." },
  "anthropic": { "type": "api_key", "key": "sk-ant-..." }
}
```

`expires` is epoch milliseconds. The file is written atomically with mode 0600 in a 0700
directory.

Project context: `AGENTS.override.md`, `AGENTS.md` or `CLAUDE.md` found in the agent config
directory and the cwd ancestors (root → cwd) are wrapped in `<project_instructions>` and
appended to the system prompt. Pass `--no-context-files` to skip discovery.

## Architecture

```mermaid
flowchart TD
    CLI["CLI args / stdin"] --> CFG["config: flags + config.json + paths"]
    CFG --> MAIN["main: version / help / stats / dispatch"]
    MAIN --> MODE["cli / repl: print · exec · login · logout · models · REPL"]
    MODE --> PROMPT["prompt: frozen system prompt + AGENTS.md"]
    MODE --> TOOLS["tools: schemas + execute"]
    MODE --> SESS["session: JSONL tree, active branch, fork"]
    MODE --> AGENT["agent.run_turn: loop, retries, compaction, permissions"]
    AGENT --> CTX["context: token estimate, cut, summary"]
    AGENT --> PROV["provider: HttpProvider.stream"]
    PROV --> AUTH["auth: auth.json → env → OAuth refresh"]
    PROV --> W1["wire_openai: Chat Completions SSE"]
    PROV --> W2["wire_anthropic: Messages SSE"]
    PROV --> W3["wire_codex: Responses SSE"]
    W1 --> STREAM["StreamEvent stream"]
    W2 --> STREAM
    W3 --> STREAM
    STREAM --> AGENT
    AGENT --> TOOLS
    AGENT --> SESS
    MODE --> THEME["theme: blood-red palette, mascot, diffs, markdown"]
```

Flat layout: `src/<module>.blood` with `namespace bloodharness.<module>`, sibling tests in
`src/<module>_tests.blood`, and no imports — cross-module names are written in full. See
[docs/architecture.md](docs/architecture.md) for the module contracts, request lifecycle,
session format and compaction rules.

| Module | Role |
|---|---|
| `main` (`namespace bloodharness`) | entry point, `--version`, `--help`, `stats --json`, `provide` block |
| `config` | CLI parsing, `config.json`, paths, model catalog, defaults |
| `types` | transcript blocks, usage, stop reasons, provider errors, wire requests |
| `prompt` | system prompt sections, AGENTS.md discovery |
| `tools` | tool schemas, validation, execution, truncation, permissions |
| `provider` | `Provider` service, `StubProvider`, `HttpProvider` (HTTP + SSE + auth) |
| `wire_openai` | Chat Completions request builder + SSE parser |
| `wire_anthropic` | Messages request builder + SSE parser |
| `wire_codex` | Responses (Codex) request builder + SSE parser |
| `oauth` | PKCE, authorize URL, callback parsing, JWT account id, token exchange/refresh, device flow, callback app |
| `auth` | `auth.json` store (0600), credential resolution, login/logout, refresh under lock |
| `session` | JSONL tree store, active branch, compaction replay, fork, list/latest |
| `context` | token estimation, compaction trigger, cut boundaries, summary prompt + call |
| `agent` | outer/inner loop, retries, overflow recovery, tool execution, permissions, abort, events |
| `theme` | blood-red palette, Caphar mascot, diff lines, streaming markdown, usage footer |
| `repl` | interactive line-mode REPL, slash commands, streaming display |
| `cli` | `-p/--print`, `exec [--json]`, `login`, `logout`, `models` |
| `stats` | `chars/4` token estimate and `stats --json` |

## Testing & verification

The test suite is fully offline: providers are exercised through `StubProvider`, the
in-process loopback `http.App` test server and `http.Client.Stub`, filesystem needs through
`MemFs`/`TempDir`, and time/randomness through Blood's test layers. No network, no real API
keys. `blood test` runs **182 tests** (all passing in both debug and `--release` builds).

```sh
source ./env.sh
blood check                       # full project
blood test                        # every sibling *_tests.blood
blood test src/agent.blood        # one module (fast inner loop)
blood test -k "compaction"        # filter by test name
blood lint src/agent.blood
blood build bloodharness.main -o ./bloodharness
```

Seam checks worth knowing:

- `blood test <file.blood>` runs the sibling `<name>_tests.blood`; `blood test` exits 2 when no
  tests match.
- `HttpProvider`, `oauth` browser login and the CLI integration tests spin up ephemeral
  in-process servers on loopback ports and stop them before returning.
- `./bloodharness stats --json` is the canonical overhead check
  (`overhead_tokens <= 1200`).

End-to-end demo: [docs/demo.md](docs/demo.md) records the headless flow for all three
providers, `exec --json`, `-p`, the interactive REPL and the footprint measurements against a
local scripted mock server. Blood language gotchas we hit building this are collected in
[docs/field-guide.md](docs/field-guide.md).

## Limitations & roadmap

- **Line-mode REPL, not a full-screen TUI.** The prompt, streaming output and slash commands
  run in a plain terminal with ANSI colour; there are no panes or mouse support.
- **No MCP client yet.** Tools are the built-in file/shell set; an MCP bridge over stdio is
  the natural next step.
- **No subagents or plan mode.** One agent loop, one session, one model at a time.
- **Compaction is LLM-summarized.** The summary is only persisted when the model returns a
  complete, non-empty summary; a failed summary leaves the original context intact.
- **In parallel tool execution, `read` and `ls` are the parallel ones.** `grep`, `glob` and
  mutating tools run sequentially in call order.
- **Anthropic/OpenAI model catalogues are static** (a small built-in list for `models`);
  any model id is still accepted with `--model`.
- **Codex OAuth uses the public CLI client id** and the fixed `auth.openai.com` /
  `chatgpt.com` endpoints; for a local mock, seed `auth.json` with a fresh credential and
  override the base URL with `--base-url`.

## Credits

- **Caphar (Capy)**, the capybara — mascot and banner art, drawn in blood red.
- Built with [Blood](https://blood-lang.org) and its first-party packages: `http`, `http.tls`,
  `walk`, `regex`, `fuzzy`, `diff`, `md`, `syntax`.
- The wire formats follow the public OpenAI Chat Completions / Responses and Anthropic
  Messages APIs, and the Codex OAuth flow follows the public Codex CLI login flow.
