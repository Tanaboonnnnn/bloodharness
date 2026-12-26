<h1 align="center">bloodharness</h1>

<p align="center"><strong>A lightweight, fast, token-efficient coding-agent harness written entirely in Blood.</strong></p>

<p align="center">
  <a href="https://blood-lang.org"><img src="https://img.shields.io/badge/language-Blood%200.0.22-b91c1c?style=for-the-badge" alt="Language: Blood 0.0.22"></a>
  <a href="#testing--verification"><img src="https://img.shields.io/badge/tests-351%20offline-16a34a?style=for-the-badge" alt="Tests: 351 offline"></a>
  <a href="#what-it-is"><img src="https://img.shields.io/badge/pure-Blood-991b1b?style=for-the-badge" alt="Pure Blood"></a>
  <a href="#token-efficiency--footprint"><img src="https://img.shields.io/badge/overhead-859%20tokens-b22234?style=for-the-badge" alt="Overhead: 859 tokens"></a>
  <a href="#token-efficiency--footprint"><img src="https://img.shields.io/badge/binary-5.16%20MB-7f1d1d?style=for-the-badge" alt="Binary: 5.16 MB"></a>
  <a href="#token-efficiency--footprint"><img src="https://img.shields.io/badge/startup-4%20ms-1d4ed8?style=for-the-badge" alt="Startup: ~4 ms"></a>
  <a href="#token-efficiency--footprint"><img src="https://img.shields.io/badge/RSS-6%20MB-1d4ed8?style=for-the-badge" alt="RSS: 6 MB"></a>
</p>

<p align="center"><img src="docs/shots/banner.png" alt="bloodharness banner — Caphar the capybara, Blood Harness — written in blood"></p>

**bloodharness** is a terminal coding agent — a REPL plus a headless `exec`/`-p` mode — written
entirely in [Blood](https://blood-lang.org) (compiler 0.0.22). It talks to OpenAI-compatible
and Anthropic-style APIs, supports a real OpenAI Codex (ChatGPT subscription) OAuth login, and
ships as one native binary with no runtime dependencies. Every line in this repository is
Blood: there is no C, Rust, JavaScript or Python in the source tree.

v0.2 adds the surfaces that make it a full harness: **skills** (`SKILL.md` discovery and a
`skill` tool), **markdown custom commands** (`/deploy`, built-in `/init` and `/review`), an
**MCP stdio client** (`mcp__server__tool`), **shell hooks** (`before_tool`, `after_tool`,
`before_prompt`, `on_start`, `on_compaction`), **config-defined custom tools**, **subagents**
(markdown agents plus built-in `general` and `explore`), a **cwd-scoped session picker** with
undo/redo and session list/export, and a **Windows platform layer** with `install.ps1`.
v0.2.1 adds **reasoning effort** (`--reasoning`, `/reasoning`, `reasoningEffort`) with a
**thinking display toggle** (`--hide-thinking`, `/thinking`, `showThinking`), and **permission
modes** (`ask`/`auto`/`readonly`/`full`) with an **auto review** pass and `allow`/`ask`/`deny`
rules. v0.2.2 adds **live model discovery** (`models [--json] [--refresh]`, `/models
[n|refresh]`) with a 24 h cache and built-in catalog fallback, plus **per-model reasoning
levels** shown by `/reasoning`.

It is built to be **small in every dimension that costs you**: ~859 tokens of harness overhead
instead of thousands, a few-millisecond start-up, 6 MB of RSS, and a frozen prompt prefix so
your input stays in the provider's prompt cache.

## Screenshot

![bloodharness REPL running against the scripted mock LLM server](docs/shots/repl.png)

*The interactive REPL on Linux against the scripted mock LLM server (no real API key): the
Caphar capybara banner with its “Blood Harness — written in blood” tagline and dripping
blood, the bordered input box, the context bar, streaming reply, `read` /
`write` / `bash` tool lines, the unified diff for the written note, the usage footer and
`/context`.*

![bloodharness headless exec running against the scripted mock LLM server](docs/shots/exec.png)

*Headless `exec "read README.md"` against the same mock: the four-step tool loop and final
answer, plain output as scripts see it.*

![bloodharness REPL showing /skills, /agents, /mcp and /sessions](docs/shots/skills.png)

*The v0.2 surfaces in the REPL: `/skills`, `/agents`, `/mcp` and the cwd-scoped `/sessions`
list, with a skill, a custom command, a markdown agent, a config agent and a mock MCP server
configured.*

## Table of contents

- [Screenshot](#screenshot)
- [What it is](#what-it-is)
- [Token efficiency & footprint](#token-efficiency--footprint)
- [Benchmarks](#benchmarks)
- [Features](#features)
- [Install](#install)
- [Quick start](#quick-start)
- [Providers & authentication](#providers--authentication)
- [CLI usage](#cli-usage)
- [Configuration & file paths](#configuration--file-paths)
- [Skills](#skills)
- [Custom commands](#custom-commands)
- [MCP](#mcp)
- [Hooks](#hooks)
- [Custom tools](#custom-tools)
- [Agents & subagents](#agents--subagents)
- [Permissions](#permissions)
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
- **Five default tools** — `read`, `bash`, `edit`, `write`, `subagent` — with `grep`, `glob`,
  `ls` opt-in, `skill` auto-enabled when skills are advertised, plus MCP tools and
  config-defined custom tools.
- **Extensible without code.** Skills (`SKILL.md`), markdown custom commands, MCP stdio
  servers, shell hooks, custom tools and markdown agents are all discovered from config and
  project directories; none of them cost prompt tokens until configured.
- **A real OAuth flow** for ChatGPT/Codex subscriptions: PKCE S256, a localhost callback on
  port 1455 with a pasted-URL fallback, device-code login, token refresh, and a 0600
  `auth.json` store.
- **Sessions as a JSONL tree** you can continue, resume, fork, undo and redo, with a
  cwd-scoped numbered picker, `session list`/`session export`, and automatic compaction that
  keeps the conversation inside the model's context window.
- **Reasoning effort and thinking display.** `--reasoning <none|low|medium|high|max>` (or
  `/reasoning`, `reasoningEffort`) maps to OpenAI `reasoning_effort`, Anthropic
  `thinking.budget_tokens` and Codex `reasoning.effort`; `--hide-thinking` / `/thinking`
  hides streamed thinking while keeping it in history.
- **Live model discovery.** `models [--json] [--refresh]` and `/models [n|refresh]` fetch the
  provider's live model list when credentials exist (cached 24 h, falling back to the cache
  then the built-in catalog), and `/reasoning` reports the current model's supported levels.
- **Permission modes with auto review.** `ask`, `auto`, `readonly`, `full` (`--permission`,
  `/permission`, `--yolo`/`--readonly`), `permissions: { allow, ask, deny }` glob rules, and
  an auto-review pass that escalates risky bash commands and writes outside the cwd.
- **A blood-red terminal theme** with the Caphar capybara mascot, streaming markdown, diff
  colouring, a context bar and a usage footer — or `--theme plain` for scripts.
- **A Windows platform layer** (`src/platform.blood`, `install.ps1`): WSL2 is the tested path;
  native Windows builds are experimental.

## Token efficiency & footprint

Harness overhead is what every request pays before your code or question is even read.
bloodharness keeps it at **859 tokens** with the default five tools (290 system prompt + 569
tool declarations, measured with the same `chars/4` formula everywhere), against a 1,200-token
soft target:

| Metric | Target | Measured | How it is measured |
|---|---|---|---|
| Harness overhead (default 5 tools incl. `subagent`) | ≤ 1,200 tokens | **859 tokens** (prompt 290 + tools 569) | `./bloodharness stats --json` at the repo root |
| Harness overhead (1 skill) | — | **1,013 tokens** (prompt 381 including skills 82 + tools 632, 6 tools) | one `release` skill with a 60-char description |
| Harness overhead (MCP, 2 mock tools) | — | **1,029 tokens** (prompt 351 + tools 569 + mcp 109, 5 tools) | mock MCP server with `echo` + `add` and instructions |
| Harness overhead (1 skill + MCP) | — | **1,185 tokens** (prompt 444 including skills 82 + tools 632 + mcp 109, 6 tools) | both configured |
| Harness overhead (`--tools all`, 8 tools) | — | **1,280 tokens** (prompt 347 + tools 933) | `--tools all` then `stats --json` |
| Binary size | — | **~5.16 MB** (5,161,648 bytes) | `ls -l ./bloodharness` |
| Startup (`--version`, median) | ≤ 50 ms | **~4 ms** (1.2–4.5 ms across runs, median of 5) | wall time of `./bloodharness --version` |
| Peak RSS (headless `exec` vs. a local mock) | ≤ 25 MB | **~6 MB** (6.0–6.1 MB) | `wait4` `ru_maxrss` on the `exec` process |
| Offline tests | — | **351** | `blood test` |

What makes the numbers small:

- **A tiny prompt.** No `<docs>` catalogue, no multi-page instructions. A preamble, the tool
  list, one line of rules per tool, the model and the cwd. Project instructions (`AGENTS.md`)
  are the only addition, and only when present.
- **Features cost zero tokens until configured.** No skills means no catalog and no `skill`
  tool; no MCP servers means no `<mcp_instructions>` and no MCP tool schemas; hooks never
  enter the prompt; custom tools and agents only count when you define them.
- **Compact tool schemas.** Five tools by default; `grep`, `glob`, `ls` cost tokens only when
  you ask for them with `--tools`.
- **Prefix freeze.** The system prompt and tool declarations are built once per session and
  stay byte-identical for every request until you change model, provider or MCP tools.
  Cache reuse depends on model, prefix length, routing and expiration. The official OpenAI
  endpoint gets a session routing key and the official Anthropic endpoint gets automatic
  cache control on tool-enabled requests. Custom gateways retain their existing payloads.
- **Truncation at the source.** `read` caps at 2,000 lines / 50 KB with a continuation notice,
  `bash` keeps the last 50 KB in context and writes the full output to a temp file, `grep`
  returns 100 matches with 500-char lines.
- **Compaction instead of context bloat.** One structured summary replaces old turns; the
  originals stay in the session file.

## Benchmarks

The full, reproducible benchmark document is [docs/benchmarks.md](docs/benchmarks.md):
fixed context overhead across configurations, startup, peak RSS, binary/source/test counts,
scripted 4-step task token accounting, compaction, tool-output caps, a feature matrix and a
labelled comparison against pi, minimax-code, opencode and Claude Code — including what we
cannot claim yet (no real-model eval on this device).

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
  - `subagent` — launches a markdown/config agent (built-in `general` or `explore`) in a
    fresh in-memory session; depth limit 1; see [Agents & subagents](#agents--subagents).
  - `skill` — auto-enabled when at least one skill is advertised; loads a skill's full body
    and supporting files; see [Skills](#skills).
  - Opt-in (`--tools grep,glob,ls` or `--tools all`): `grep` (literal/regex, ignoreCase, glob
    filter, 100 matches, 500-char lines, limit up to 1000), `glob` (gitignore-aware walk,
    sorted, 1,000 results), `ls` (sorted, 500 entries).
  - MCP tools named `mcp__<server>__<tool>` from configured stdio servers; see [MCP](#mcp).
  - Custom tools from `config.json` `tools` object; see [Custom tools](#custom-tools).
- **Agent loop** — outer follow-up and inner tool-call loop; read-only tools (`read`, `ls`)
  run in parallel, mutating and search tools sequentially; every tool call always gets a
  result (unknown tool, invalid arguments, denial, abort, hook block included); up to 3
  retries with exponential backoff (2 s, 4 s, 8 s) for transient provider errors; one
  compact-and-retry when the context overflows; `--max-turns` (default 50) per prompt; Ctrl-C
  aborts a turn without exiting the REPL; tool validation enforces the enabled tool set
  (`tool not enabled: <name>`).
- **Compaction** — reserves output space and a safety margin. It keeps recent call/result
  groups together and can compact within one long task. Auto mode can replace exact duplicate
  observations with local references. Otherwise it asks the model for a
  structured summary: Goal, Constraints & Preferences, Progress (Done / In Progress /
  Blocked), Key Decisions, Next Steps, Critical Context, plus read and modified files.
  `/compact [instructions]` runs it by hand; `on_compaction` hooks fire after a successful
  compaction.
- **Sessions** — append-only JSONL tree under `~/.local/share/bloodharness/sessions/` with
  `message`, `model_change`, `compaction`, `label`, `session_info` and `leaf` entries.
  `--continue`, `--resume [id]`, `--session <id>`, `--fork <id>`; `/undo` and `/redo` persist
  as `leaf` entries; `session list`/`session export`; sessions are scoped to the folder they
  were started in, with `--all` / `/sessions --all` as the escape hatch.
- **Skills, commands, MCP, hooks, custom tools, agents** — see the dedicated sections below.
- **Reasoning & thinking** — `--reasoning <none|low|medium|high|max>` (or `/reasoning`,
  `reasoningEffort`) maps to OpenAI `reasoning_effort`, Anthropic `thinking.budget_tokens`
  and Codex `reasoning.effort`; `--hide-thinking` / `/thinking` hides streamed thinking
  while keeping it in history.
- **Live model discovery** — `models [--json] [--refresh]` and `/models [n|refresh]` fetch
  the provider's live model list when credentials exist, cache it 24 h in
  `~/.config/bloodharness/models-cache.json`, and fall back to the cache then the built-in
  catalog; `/reasoning` shows the current model's supported effort levels.
- **Permissions** — named modes `ask` (prompt `y/N/a`), `auto` (auto-approve with a review
  pass: deny/ask rules and risky-pattern escalation, dim `auto-review:` lines), `readonly`
  (deny mutating tools) and `full` (allow everything); `--permission`, `--yolo`/`--readonly`
  aliases, `/permission`, and `permissions: { allow, ask, deny }` rules. See
  [Permissions](#permissions).
- **Theme** — crimson/arterial truecolor palette with a 256-colour fallback, the Caphar
  capybara banner, streaming markdown via `pkg/md`, coloured tool lines, unified diffs, a
  context bar and a usage footer (`in · out · cache · ctx · tools`). `--theme plain` disables
  ANSI; `/theme` switches at runtime.
- **Headless modes** — `-p/--print` for the final answer only, `exec` for human-readable
  streaming, `exec --json` for one JSON event per line, `exec review` for a working-tree
  diff review, `init` for generating `AGENTS.md`.
- **Windows platform layer** — `src/platform.blood` adapts shell, process kill, browser open,
  temp/config/data dirs and path joins; `install.ps1` installs or builds from source.

## Install

Prebuilt Linux x86_64 binaries are attached to
[GitHub Releases](https://github.com/Tanaboonnnnn/bloodharness/releases).

```sh
curl -fsSL https://raw.githubusercontent.com/Tanaboonnnnn/bloodharness/main/install.sh | sh
```

The script downloads the latest release asset (`bloodharness-linux-x86_64`), installs it to
`${BLOODHARNESS_INSTALL_DIR:-$HOME/.local/bin}/bloodharness`, runs `bloodharness --version`,
and prints a PATH hint if that directory is not on your PATH. Pin a release with
`sh install.sh --version v0.2.2`.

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

On Windows the platform layer (`src/platform.blood`) keeps the same CLI and tool names but
adapts the OS calls:

- the `bash` tool runs `cmd /C <command>` through `%COMSPEC%` (the tool schema says `cmd /C`
  on Windows; POSIX keeps `bash -c`);
- timeouts kill the process tree with `taskkill /T /F /PID <pid>` (POSIX keeps `ps` + `SIGKILL`);
- OAuth login opens the browser with `cmd /C start "" "<url>"` (Linux `xdg-open`, macOS `open`);
- config lives under `%APPDATA%\bloodharness` and sessions under `%LOCALAPPDATA%\bloodharness`
  when `XDG_CONFIG_HOME`/`XDG_DATA_HOME` are unset (falling back to `%USERPROFILE%\AppData`);
- truncated tool output spills to `%TEMP%`, `%TMP%` or `%TMPDIR%`, else `%LOCALAPPDATA%\Temp`;
- path joins and relative paths use native `\` separators.

Limitations: native Windows is not tested on real Windows hardware in this repository's
verification (the platform helpers are unit-tested for both platforms on Linux, and the
Windows target compiles up to the link step, which needs MSVC/Windows SDK import libraries);
Blood's `std.sys.Signals` is Linux/macOS only, so the REPL/agent Ctrl-C watcher is inactive
on Windows and Ctrl-C keeps its default behaviour. No Windows release asset is published yet,
so `install.ps1` builds from source. WSL2 is the tested path today.

## Quick start

Working from a source checkout requires Blood 0.0.22 and Clang 16+.

```sh
source ./env.sh                 # toolchain paths on the reference machine
blood check                     # type/effect check
blood test                      # offline test suite (351 tests)
blood build bloodharness.main -o ./bloodharness

./bloodharness --version        # bloodharness 0.2.2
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
  (none)                    start the interactive REPL
  -p, --print "prompt"      print the final response and exit
  exec "prompt" [--json]    run one prompt headless (JSONL events with --json)
  exec review [--json]      review the working tree git diff headless
  init                      generate AGENTS.md from the repo (built-in /init)
  login openai [--device]   sign in with OpenAI OAuth (ChatGPT/Codex)
  logout [provider]         remove stored credentials
  models [--json] [--refresh]  list models (live when credentials exist; --refresh bypasses cache)
  stats [--json]            report harness overhead tokens
  session list [--json] [--all]  list saved sessions for this folder (--all: every folder)
  session export <id> [path]  export a session JSONL to stdout or a file
  skill list [--json]       list discovered skills
  agent list [--json]       list discovered agents
  mcp list [--json]         list configured MCP servers and tool counts
  mcp test <name>           connect to an MCP server and list its tools
  --version, -v             print "bloodharness 0.2.2"
  --help, -h                help text

options (before or after the command):
  --provider <openai|anthropic|openai-codex>     --model <id>
  --cwd <dir>                                    --max-turns <n>   (default 50)
  --permission <ask|auto|readonly|full>          --yolo  (alias full)
  --readonly  (alias readonly)
  --tools <grep,glob,ls|all|default>             --no-context-files
  --no-mcp                                       --no-skills
  --no-commands                                  --no-hooks
  --base-url <url>                               --theme <blood|plain>
  --reasoning <none|low|medium|high|max>         --hide-thinking
  --refresh                                      (with models) bypass the 24 h model cache
  --continue, -c                                 --resume [id]
  --session <id>                                 --fork <id>
  --all                                          (with session list)
```

Exit codes: `0` on success; `1` for invalid arguments, provider/auth errors, an aborted turn
or a failed command (the message goes to stderr as `error: <message>`).

### Models

`bloodharness models [--json] [--refresh]` lists the models for the active provider. When
credentials exist it fetches the live list from the provider — OpenAI-compatible
`GET /models`, Anthropic `GET /v1/models`, Codex
`GET /backend-api/codex/models?client_version=<VERSION>` — caches it for 24 h in
`~/.config/bloodharness/models-cache.json`, and falls back to the cache then the built-in
catalog on failure. `--refresh` bypasses the cache. Without credentials it uses the built-in
catalog directly. Human output appends `reasoning: low, medium, high` when the model reports
supported levels; JSON entries include `displayName`, `description` and `reasoningLevels`
(empty = unknown).

In the REPL, `/models` uses the cached live list (fetching on first call, falling back to
the catalog), `/models refresh` refetches, and `/models <n>` selects from the live list and
applies its context window. `/reasoning` prints `reasoning: high (supported: low, medium,
high)` when the current model reports levels; setting an unlisted effort is still allowed.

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
{"type":"usage","source":"main","input":10,"output":5,"cache_read":0,"cache_write":0,"total":15,"context_tokens":123}
{"type":"compaction","tokens_before":130000,"tokens_after":21000,"summary":"..."}
{"type":"retry","attempt":1,"delay_ms":2000,"reason":"..."}
{"type":"error","message":"..."}
{"type":"turn_end","stop":"stop"}
{"type":"done","stop":"stop"}
```

Usage events carry a `source` of `main`, `summary`, `subagent` (child total) or `failed_attempt`.
The REPL's `/stats` reports the share of input tokens served from cache during this run.
The denominator includes fresh input, cache reads and cache writes. Missing provider usage
cannot be recovered from estimates.

`stop` is one of `pending`, `stop`, `length`, `tool_use`, `error`, `aborted`.

`exec review` builds a review prompt from the working-tree diff (staged + unstaged, capped at
100,000 chars) and runs the same headless loop; it exits 1 with `not a git repository: <cwd>`
or `no diff to review` when there is nothing to review. `init` resolves the built-in (or a
custom-overridden) `/init` command and runs it headlessly.

### Interactive REPL

The banner shows the model, provider, cwd and session id. Type a prompt and press Enter; the
assistant reply streams in markdown, tool calls print as coloured lines, and a usage footer
closes each turn. Ctrl-C clears the line or aborts the running turn; Ctrl-D exits.

| Slash command | What it does |
|---|---|
| `/help` | list the slash commands and custom commands |
| `/model [id]` | show or change the model (rebuilds the prompt, records a `model_change`) |
| `/models [n\|refresh]` | list models for the provider (live list when credentials exist), `refresh` refetches, or select one by number from the live list |
| `/provider [name]` | show or change the provider |
| `/reasoning [level]` | show or set reasoning effort (`none\|low\|medium\|high\|max`); sent as `reasoning_effort` (OpenAI), `thinking.budget_tokens` (Anthropic) or `reasoning.effort` (Codex); shows `reasoning: <current> (supported: ...)` when the model reports levels, and setting an unlisted effort is still allowed |
| `/thinking [on\|off]` | show or hide streamed model thinking (dim by default; hidden thinking stays in history) |
| `/new` | start a new session |
| `/sessions [n\|--all]` | list sessions for this folder (newest first: number, id, updated, messages, cwd, preview) or resume one by number; `--all` lists every folder |
| `/resume <id\|n>` | resume a session by id or list number (cross-folder ids print a note) |
| `/fork [entry-id]` | fork the current session (optionally at an entry) |
| `/undo` | undo the last turn (persists a `leaf` entry) |
| `/redo` | re-apply the undone turn |
| `/compact [instructions]` | summarize the conversation now |
| `/context` | show context usage for the current session |
| `/stats` | session id, model/provider, turns, tokens, context and overhead split (`prompt · tools · skills · mcp`) |
| `/theme [blood\|plain]` | show or switch the theme at runtime |
| `/permission [mode]` | show or set the permission mode (`ask`, `auto`, `readonly`, `full`) |
| `/btw <question>` | one-off side question with no tools, not added to the session |
| `/tasks` | list subagent tasks in this session with their result summaries |
| `/diff` | show the working-tree git diff (`git diff HEAD`, truncated at 20,000 chars) |
| `/skills [id]` | list skills, or load a skill into the next prompt |
| `/mcp [reload]` | list MCP servers, or re-discover them and rebuild tools/prompt |
| `/agents [name]` | list agents, or show one agent's details |
| `/init` | built-in command: analyze the repo and write `AGENTS.md` |
| `/review` | built-in command: review the current git diff |
| `/export [path]` | write the current transcript (session JSONL) to a file |
| `/quit` (alias `/exit`) | leave the REPL |
| `/<custom>` | any markdown command from the commands directories (see [Custom commands](#custom-commands)) |

Approval prompt for mutating tools: `allow <tool>? [y/N/a]` — `y` allows once, `a` allows
everything for the session, anything else denies (the model receives a denial result and can
continue). The default mode is `ask` interactively and `auto` headless; see
[Permissions](#permissions).

### Session picker

Sessions are scoped to the folder they were started in (the header `cwd`). `--resume` with no
id, or `--continue` when the current folder has no session yet, opens a numbered picker in
the interactive REPL:

```text
  1. demo-repl  2026-12-25T14:18:01Z  8 messages  /work  go
  2. 20261225-141757-450f57  2026-12-25T14:17:57Z  6 messages  /work  go
> 1
```

`/sessions` and `session list` show the same list; `/sessions --all` and
`session list --all` include every folder. `/resume <id>` and `--resume <id>` open any
session by id. In non-interactive modes (`-p`, `exec`) the picker prints the list to stderr
and exits 1 with `session picker requires an interactive terminal; pass --resume <id>`.

## Configuration & file paths

| Path | Purpose |
|---|---|
| `~/.config/bloodharness/config.json` (`$XDG_CONFIG_HOME`) | optional default settings; CLI flags override |
| `~/.config/bloodharness/auth.json` (`$XDG_CONFIG_HOME`, mode 0600) | credentials keyed by provider id |
| `~/.config/bloodharness/skills/` | global skills (`<id>.md` or `<id>/SKILL.md`) |
| `~/.config/bloodharness/commands/` | global markdown custom commands |
| `~/.config/bloodharness/agents/` | global markdown agents |
| `~/.config/bloodharness/models-cache.json` | live model list cache (24 h TTL, keyed by provider + base URL) |
| `~/.local/share/bloodharness/sessions/<id>.jsonl` (`$XDG_DATA_HOME`) | session trees |

On Windows, when `XDG_CONFIG_HOME`/`XDG_DATA_HOME` are unset, config and `auth.json` live
under `%APPDATA%\bloodharness` and sessions under `%LOCALAPPDATA%\bloodharness`.

`config.json` accepts camelCase fields matching the flags: `provider`, `model`, `maxTurns`,
`tools`, `baseUrl`, `theme`, `contextWindow`, `maxTokens`, `temperature`, `reasoningEffort`,
`showThinking`, `permission`, `permissions`, `yolo`, `readonly`, `noContextFiles`, `noSkills`,
`noCommands`, `noHooks`, plus the `mcp`, `hooks` and `agents` objects described below.
Provider selection is top-level (`provider`, `model`, `baseUrl`);
credentials live in `auth.json` or the environment. A missing or malformed file falls back to
defaults.

`tools` is dual-purpose: an **array** of names is the built-in tool list (the v0.1 shape),
while an **object** defines custom tools (see [Custom tools](#custom-tools)).

```json
{
  "provider": "openai",
  "model": "gpt-5.2",
  "theme": "blood",
  "permission": "ask",
  "permissions": {
    "allow": ["read", "bash:git status*"],
    "ask": ["write:.blood/*"],
    "deny": ["bash:rm -rf*", "write:/etc/*"]
  },
  "tools": ["read", "bash", "edit", "write", "grep"],
  "mcp": {
    "enabled": true,
    "timeout": { "startup_ms": 30000, "catalog_ms": 30000, "exec_ms": 600000 },
    "servers": {
      "mock": {
        "command": ["python3", "/path/to/mock_mcp_server.py"],
        "env": { "MOCK_MCP_TOKEN": "{env:TEST_TOKEN}" },
        "cwd": "/tmp",
        "disabled": false,
        "timeout_ms": 30000
      }
    }
  },
  "hooks": {
    "before_tool": [
      { "match": "bash|write|edit|mcp__*", "command": "echo 'blocked' >&2; exit 2", "timeout_ms": 5000 }
    ],
    "after_tool": [{ "match": "bash", "command": "echo 'ran: '$(cat)" }],
    "before_prompt": [{ "command": "echo prompt-check >&2; exit 0" }],
    "on_start": [{ "command": "echo started > on_start.txt" }],
    "on_compaction": [{ "command": "echo compacted" }]
  },
  "agents": {
    "reviewer": {
      "description": "Reviews code",
      "mode": "subagent",
      "model": "anthropic/claude-sonnet-4-5",
      "permissions": { "allow": ["read", "grep"], "deny": ["bash"] },
      "steps": 8,
      "prompt": "You review code carefully."
    }
  }
}
```

Note: the `mcp` sub-object uses snake_case keys (`timeout_ms`, `startup_ms`, `catalog_ms`,
`exec_ms`), while top-level `config.json` fields are camelCase.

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

Feature switches: `--no-mcp`, `--no-skills`, `--no-commands`, `--no-hooks` (or
`mcp.enabled: false`, `noSkills`, `noCommands`, `noHooks` in `config.json`) disable the
corresponding discovery and tools for a run. Malformed `mcp`/`hooks`/`tools`/`agents` config
entries are reported on stderr (`mcp config:`, `hooks config:`, `tools config:`,
`agents config:`) and skipped.

## Skills

A skill is a markdown file with YAML frontmatter that the model can load on demand. Skills
are discovered from these roots, low → high precedence (later roots override earlier ones by
id):

1. `~/.config/bloodharness/skills` (`$XDG_CONFIG_HOME`)
2. `~/.agents/skills`
3. `<cwd>/.agents/skills`
4. `.bloodharness/skills` in the cwd and its ancestors, farthest ancestor first (up to 6
   levels; hidden directories and `node_modules` are skipped)

Both forms are supported: flat `<root>/<id>.md` and nested `<root>/<id>/SKILL.md`. Grouped
directories (`teams/release/SKILL.md`) are scanned recursively and the id is the leaf
directory name (`release`); a directory containing `SKILL.md` is one skill and is not
recursed into.

```markdown
---
name: Release
description: Cut a release with checks and notes
---
# Release

1. Run the full test suite.
2. Tag the release and publish notes.
```

Frontmatter keys: `name`, `description`, and `disable-model-invocation: true` (hides the skill
from the model catalog while keeping it available to `/skills`). Quoted values and folded
(`>`) / literal (`|`) block scalars are supported.

- **Catalog:** when at least one skill is advertised (non-empty description, not hidden), the
  system prompt gets an `<available_skills>` section (descriptions capped at 200 chars) and
  the `skill` tool is enabled automatically. With no advertised skills, neither is emitted
  (0 tokens).
- **`skill` tool:** `{"id": "<skill-id>"}` loads the full body (never truncated) wrapped in
  `<skill_content name="...">`, plus the skill's base directory and up to 10 supporting files
  under the skill directory. It is read-only and needs no approval.
- **`/skills`** lists discovered skills (id, name, description, `[hidden]` /
  `[no description]` flags); **`/skills <id>`** loads the skill and prepends it to the next
  non-slash prompt.
- **CLI:** `bloodharness skill list [--json]` prints discovered skills; `--no-skills` errors
  `skills are disabled`.

## Custom commands

Markdown files in `~/.config/bloodharness/commands/<name>.md` and
`<cwd>/.bloodharness/commands/<name>.md` become slash commands. Nested paths become
namespaced names (`team/review` → `/team/review`); project commands override global ones;
hidden entries and `node_modules` are skipped.

```markdown
---
description: Deploy the app
model: gpt-5.2
---
Deploy the app to $ARGUMENTS now.
```

- Frontmatter: `description` (shown in `/help`), `model` (optional model override for the
  turn; updates the model and appends a `model_change` entry).
- The trimmed body is the prompt template. `$ARGUMENTS` expands to all arguments; `$1`..`$N`
  expand positionally with quoted-group splitting (the highest referenced index consumes the
  remaining tokens; missing positionals are empty). When no placeholder is present, non-empty
  arguments are appended after a blank line.
- `` !`shell` `` blocks run via `bash -c` in the project cwd after argument expansion and
  their stdout is inserted (trailing newlines trimmed; a non-zero exit with empty stdout
  inserts `[shell exited with code N]`; spawn failure inserts `[shell error: ...]`).
- Built-in commands `/init` (analyze the repo and write `AGENTS.md`) and `/review` (review
  the current git diff) are always available; custom commands with the same name override
  them. `--no-commands` (or `noCommands: true`) disables custom commands and the built-ins.
- Custom commands dispatch before built-ins, so a custom command can override `/help`,
  `/quit`, etc.

## MCP

bloodharness is an MCP **client** over stdio: newline-delimited JSON-RPC 2.0, protocol
version `2025-06-18`. For each configured server it performs `initialize` →
`notifications/initialized` → `tools/list` (paginated, up to 100 pages) and exposes the
server's tools as `mcp__<server>__<tool>` (non-alphanumeric characters become `_`; collisions
get `_2`, `_3` suffixes). Tool schemas are passed through as-is; missing or non-object schemas
default to `{"type":"object","properties":{}}`.

```json
{
  "mcp": {
    "enabled": true,
    "timeout": { "startup_ms": 30000, "catalog_ms": 30000, "exec_ms": 600000 },
    "servers": {
      "mock": {
        "command": ["python3", "/path/to/mock_mcp_server.py"],
        "env": { "MOCK_MCP_TOKEN": "{env:TEST_TOKEN}" },
        "cwd": "/tmp",
        "disabled": false,
        "timeout_ms": 30000
      }
    }
  }
}
```

- `command` is an argv array (a bare string is accepted as a one-element argv). `env` (alias
  `environment`) inherits the parent environment and applies overrides; `{env:NAME}` is
  substituted only when it is the whole value, and a missing variable fails that server with
  a config error. `cwd` sets the child's working directory. `disabled: true` skips the server.
- `timeout_ms` (or numeric `timeout`) overrides `startup_ms` and `catalog_ms` for that
  server; `exec_ms` is global (default 10 minutes). Each read/write exchange gets the full
  timeout, bounded by a child backstop of startup + catalog + exec + 5 s.
- **Fresh server per tool call.** Each `mcp__...` call spawns the server, runs
  initialize → initialized → tools/list → tools/call, and closes it (close stdin → 2 s grace
  → SIGTERM → 2 s → kill the process group). This keeps at most one child alive at a time on
  small machines, but means stateful MCP servers do not retain session state across calls and
  each call pays server startup.
- **Permissions:** MCP tools require approval like `bash`/`edit`/`write` (`--yolo` allows,
  `--readonly` denies with `read-only mode: <name> is disabled`). `--no-mcp` or
  `mcp.enabled: false` disables discovery, tools and the prompt section, and refuses
  execution (`MCP is disabled`).
- **Prompt:** when MCP tools or instructions exist, the system prompt gets an
  `<mcp_instructions>` section with a pointer line and `<server name="...">instructions</server>`
  for servers that return instructions. With no MCP entries the section is omitted (0 tokens).
- **CLI:** `mcp list [--json]` prints `name  status  N tools  (error)` (JSON array of
  `{name,status,disabled,tool_count,tools,error,command}`); `mcp list` exits 0 even when a
  server reports an error (status/error are in the output). `mcp test <name>` connects to one
  server and prints protocol, instructions and tools (exit 0/1). `mcp` with no subcommand is
  `mcp list`.
- **REPL:** `/mcp` lists configured servers with status/tool counts; `/mcp reload` re-runs
  discovery and rebuilds the enabled tools, tool specs and system prompt.

## Hooks

Shell hooks run at five points in the agent lifecycle. Configure them under `hooks` in
`config.json`; each entry is `{ "match": "<pattern>", "command": "<shell>", "timeout_ms": 5000,
"disabled": false }` or a bare command string (shorthand for `match: "*"`).

| Event | When | Payload on stdin |
|---|---|---|
| `before_tool` | before every tool call (before approval/execution) | `{"event","tool","arguments"}` |
| `after_tool` | after every tool call (including parallel `read`/`ls` and `subagent`) | `{"event","tool","arguments"}` |
| `before_prompt` | at the start of each turn, before the user message is appended | `{"event","prompt"}` |
| `on_start` | at REPL/`-p`/`exec` startup | `{"event","cwd"}` |
| `on_compaction` | after a successful compaction | `{"event","tokens_before","tokens_after","summary"}` |

- Commands run via `bash -c` in the project cwd with the inherited environment plus
  `BLOODHOOK_EVENT`, `BLOODHOOK_TOOL` and `BLOODHOOK_ARGS` (tool hooks).
- `match` supports regex, glob and mixed patterns such as `bash|write|edit|mcp__*`; empty or
  `*` matches all tools.
- **Exit codes:** `0` passes; `after_tool` stdout is appended to the tool result as
  `\n<annotation>` (stdout from `before_prompt`/`on_start`/`on_compaction` is ignored). Exit
  `2` blocks with the trimmed stderr as the error message. Any other exit code, a spawn
  failure or a timeout (default 5 s, `timeout_ms` override) fails open (passes).
- `before_tool` blocks before approval/execution (the model gets the stderr message as an
  error result). `after_tool` exit 2 turns the result into an error while preserving
  diff/read_files/modified_files. `before_prompt` exit 2 emits an error and ends the turn
  without appending the user message. `on_start` exit 2 aborts startup with exit 1.
  `on_compaction` exit 2 emits an error but does not undo the compaction.
- `--no-hooks` (or `noHooks: true`) disables hooks for the run. Hooks never cost prompt
  tokens.

## Custom tools

Define tools in the `tools` object of `config.json` (an array keeps the v0.1 built-in tool
list shape):

```json
{
  "tools": {
    "deploy": {
      "description": "Deploy the app",
      "parameters": {
        "type": "object",
        "properties": { "env": { "type": "string" } },
        "required": ["env"]
      },
      "command": ["bash", "-c", "printf 'deployed:%s' \"$(cat)\""],
      "timeout_ms": 120000
    }
  }
}
```

- `description` and `parameters` (JSON schema; defaults to
  `{"type":"object","properties":{}}`) become the tool spec. `command` is an argv array (a
  string is accepted as one element); `timeout_ms` defaults to 120 s.
- Names must not collide with built-ins (`read`, `bash`, `edit`, `write`, `grep`, `glob`,
  `ls`, `skill`, `subagent`), start with `mcp__`, contain invalid characters, or duplicate
  another custom tool; errors are reported on stderr (`tools config: ...`).
- Execution writes the arguments JSON to stdin and sets `BLOODTOOL_NAME` and
  `BLOODTOOL_ARGS`. Stdout is the tool result (trailing newlines trimmed; empty becomes
  `(no output)`); a non-zero exit is an error with stderr/stdout and
  `Command exited with code N`; a timeout is an error.
- Basic schema validation checks `required` and top-level property types (`string`,
  `integer`, `number`, `boolean`, `array`, `object`).
- Permissions match `bash`: approval is required unless `--yolo`; `--readonly` denies
  (`read-only mode: <name> is disabled`). Custom tool schemas are counted in `tools_*` in
  `stats --json`.

## Agents & subagents

Agents are markdown files (or `agents` entries in `config.json`) that the `subagent` tool can
launch. Discovery: `~/.config/bloodharness/agents/<name>.md` and
`<cwd>/.bloodharness/agents/<name>.md`; project overrides global, markdown overrides config
and built-ins. Two built-ins always exist: `general` (all parent tools, no nested subagents)
and `explore` (read-only: `read`, `grep`, `glob`, `ls`).

```markdown
---
description: Reviews diffs carefully
mode: subagent
model: anthropic/claude-sonnet-4-5
steps: 8
permissions:
  allow: read, grep
  deny: bash, mcp__*
---
You review code carefully and report concrete findings.
```

- Frontmatter: `description`, `mode: subagent|primary` (default `subagent`; primary-mode
  agents cannot be launched as subagents), `model` (`provider/model` or a model id), `steps`
  (max turns for the child), `permissions`, optional `name`; the body is the system prompt.
- `permissions` accepts inline lists (`allow: read, grep`), JSON-style lists (`[a, b]`),
  block `- item` lists, nested `allow:`/`deny:`, and `!name`/`-name` deny entries. Deny wins;
  an empty allow list means all parent tools; allowed built-in tools are added even if the
  parent did not enable them (so `explore` always gets `read`/`grep`/`glob`/`ls`). `subagent`
  is always removed from child tools.
- The `subagent` tool takes `{ "agent": "<name>", "description": "<short task>", "prompt":
  "<task>" }`. It runs synchronously in a fresh in-memory session with the parent's provider
  (or the agent's model/provider override), the agent's system prompt, filtered tools, and
  inherited hooks/custom tools/agents. The result is the child's final text plus
  `[subagent <name>: N turns, X in / Y out / Z total tokens]`; child errors/aborts set
  `is_error`.
- **Depth limit 1:** a subagent cannot launch another subagent (`subagent depth limit
  reached (1)`). Tool validation also enforces the enabled tool set (`tool not enabled:
  <name>`), so a restricted child cannot call a tool it was not given.
- `subagent` is enabled by default (the fifth default tool). The prompt gets an `<agents>`
  section only when `subagent` is enabled (~9 tokens per agent description, capped at 200
  chars).
- **REPL:** `/agents` lists agents; `/agents <name>` shows mode, description, model, steps,
  allow/deny and system prompt. **CLI:** `agent list [--json]`.

## Permissions

Every tool call is checked against a permission mode and optional rules. Read-only tools
(`read`, `grep`, `glob`, `ls`, `skill`) are auto-allowed in `ask`/`auto`/`readonly`; the
approval-requiring tools are `bash`, `edit`, `write`, `subagent`, MCP tools (`mcp__*`) and
config-defined custom tools.

| Mode | Behaviour |
|---|---|
| `ask` | Read-only tools run; approval-requiring tools prompt `allow <tool>? [y/N/a]` in the REPL. Headless runs deny them with `permission denied: <tool> requires approval in non-interactive mode`. |
| `auto` | Auto-approve with a review pass: deny rules deny with a reason; ask rules escalate to the approval prompt (headless: deny); risky patterns escalate to the prompt (headless: deny); otherwise allow and print a dim `auto-review: allow <tool> <summary>` line in the REPL. `before_tool` hooks still run first and can block. |
| `readonly` | Deny every approval-requiring tool (`read-only mode: <tool> is disabled`). |
| `full` | Allow everything and bypass all rules and risky-pattern checks. |

Defaults: interactive REPL = `ask`; headless (`-p`, `exec`, `exec review`, `init`) = `auto`.
Precedence: `--permission` > `--yolo` (= `full`) > `--readonly` (= `readonly`) > config
`permission` > config `yolo`/`readonly` > default. `/permission [mode]` shows or switches the
mode at runtime.

**Risky patterns** (auto review, approval-requiring calls only): `bash` commands containing
`rm -rf`/`rm -fr`, `sudo`, `curl`/`wget` piped to `sh`/`bash`, `chmod 777`,
`git push --force`/`-f`, `mkfs`, `dd of=/dev/`, `shutdown`/`reboot`; `write`/`edit` paths that
resolve outside the working directory.

**Rules** live in `config.json` under `permissions: { allow: [...], ask: [...], deny: [...] }`.
Each entry is `tool` or `tool:glob`:

- `bash:git status*` — glob matches the command string.
- `write:/etc/*`, `edit:src/*`, `read:/etc/*` — glob matches the path (raw or resolved
  against cwd).
- `mcp__server__tool`, `deploy`, `mcp__gh__*` — tool name (glob allowed).

Precedence is **deny > ask > allow**; rules apply in `ask`, `auto` and `readonly` (`full`
bypasses them). An explicit `allow` rule overrides the risky-pattern heuristic. Example:

```json
{
  "permission": "auto",
  "permissions": {
    "allow": ["read", "bash:git status*", "bash:npm test*"],
    "ask": ["write:.blood/*", "bash:git push*"],
    "deny": ["bash:rm -rf*", "write:/etc/*", "mcp__prod__*"]
  }
}
```

## Architecture

```mermaid
flowchart TD
    CLI["CLI args / stdin"] --> CFG["config: flags + config.json + paths"]
    CFG --> MAIN["main: version / help / stats / dispatch"]
    MAIN --> MODE["cli / repl: print · exec · review · init · login · logout · models · session · skill · agent · mcp · REPL"]
    MODE --> PROMPT["prompt: frozen system prompt + AGENTS.md + skills catalog + MCP instructions + agents"]
    MODE --> TOOLS["tools: built-in + skill + subagent + MCP + custom tools"]
    MODE --> SESS["session: JSONL tree, active branch, leaf undo/redo, fork, picker"]
    MODE --> AGENT["agent.run_turn: loop, retries, compaction, permissions, hooks, subagents"]
    MODE --> SKILLS["skills: SKILL.md discovery, catalog, loader"]
    MODE --> CMDS["commands: markdown commands, expansion, /init /review"]
    MODE --> MCP["mcp: stdio JSON-RPC client, tool discovery, execute"]
    MODE --> HOOKS["hooks: before/after tool, prompt, start, compaction"]
    MODE --> AGENTS["agents: markdown/config agents, permissions, filtering"]
    MODE --> MODELS["models: live model discovery, 24 h cache, catalog fallback"]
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
    AGENT --> HOOKS
    AGENT --> AGENTS
    TOOLS --> MCP
    TOOLS --> SKILLS
    TOOLS --> HOOKS
    CFG --> PLATFORM["platform: host OS, paths, shell, taskkill, browser, dirs"]
    MODE --> THEME["theme: blood-red palette, mascot, diffs, markdown"]
```

Flat layout: `src/<module>.blood` with `namespace bloodharness.<module>`, sibling tests in
`src/<module>_tests.blood`, and no imports — cross-module names are written in full. See
[docs/architecture.md](docs/architecture.md) for the module contracts, request lifecycle,
session format and compaction rules.

| Module | Role |
|---|---|
| `main` (`namespace bloodharness`) | entry point, `--version`, `--help`, `stats --json`, MCP discovery/injection, `provide` block |
| `config` | CLI parsing, `config.json`, paths, model catalog, defaults, feature switches |
| `types` | transcript blocks, usage, stop reasons, provider errors, wire requests, `VERSION` |
| `platform` | host OS detection, path joins, shell command, taskkill, browser open, temp/config/data dirs |
| `prompt` | system prompt sections, AGENTS.md discovery, skills catalog, MCP instructions, agents section |
| `tools` | tool schemas, validation, execution, truncation, permissions, custom tools, MCP routing |
| `skills` | `SKILL.md` discovery, frontmatter, catalog, supporting files, body loader |
| `commands` | markdown custom commands, template expansion, shell injection, built-in `/init` `/review` |
| `mcp` | MCP config, JSON-RPC framing, stdio transport, tool naming, discovery, execution |
| `hooks` | hook config, tool matching, payloads, process capture, exit-code semantics |
| `agents` | markdown/config agents, built-ins, permissions, tool filtering |
| `models` | live model discovery per provider, 24 h cache, catalog fallback, reasoning levels |
| `provider` | `Provider` service, `StubProvider`, `HttpProvider` (HTTP + SSE + auth) |
| `wire_openai` | Chat Completions request builder + SSE parser |
| `wire_anthropic` | Messages request builder + SSE parser |
| `wire_codex` | Responses (Codex) request builder + SSE parser |
| `oauth` | PKCE, authorize URL, callback parsing, JWT account id, token exchange/refresh, device flow, callback app |
| `auth` | `auth.json` store (0600), credential resolution, login/logout, refresh under lock |
| `session` | JSONL tree store, active branch, leaf undo/redo, compaction replay, fork, list/latest, cwd scoping |
| `context` | token estimation, compaction trigger, cut boundaries, summary prompt + call |
| `agent` | outer/inner loop, retries, overflow recovery, tool execution, permissions, hooks, subagents, abort, events |
| `theme` | blood-red palette, Caphar mascot, diff lines, streaming markdown, usage footer |
| `repl` | interactive line-mode REPL, slash commands, session picker, streaming display |
| `cli` | `-p/--print`, `exec [--json]`, `exec review`, `init`, `login`, `logout`, `models`, `session`, `skill`, `agent`, `mcp` |
| `stats` | `chars/4` token estimate and `stats --json` (prompt, tools, MCP, skills split) |

## Testing & verification

The test suite is fully offline: providers are exercised through `StubProvider`, the
in-process loopback `http.App` test server and `http.Client.Stub`, filesystem needs through
`MemFs`/`TempDir`, and time/randomness through Blood's test layers. No network, no real API
keys. `blood test` runs **351 tests**.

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
- MCP tests use an injected exchange closure (no child process); hooks/custom tools have
  offline `_with` tests plus real-bash tests under `SystemProcess` + `TempDir`.
- `./bloodharness stats --json` is the canonical overhead check
  (`overhead_tokens <= 1200` for the default configuration).

End-to-end demo: [docs/demo.md](docs/demo.md) records the headless flow for all three
providers, `exec --json`, `-p`, the interactive REPL, the v0.2 feature walkthrough (skills,
MCP, hooks, custom tools, subagents, session picker) and the footprint measurements against a
local scripted mock server. Blood language gotchas we hit building this are collected in
[docs/field-guide.md](docs/field-guide.md).

## Limitations & roadmap

- **Line-mode REPL, not a full-screen TUI.** The prompt, streaming output and slash commands
  run in a plain terminal with ANSI colour; there are no panes or mouse support.
- **MCP servers are spawned per tool call.** Stateful MCP servers do not retain session state
  across calls, and each call pays server startup; at most one child is alive at a time.
- **Context estimates** use UTF-8 bytes divided by four. The agent adds any observed
  undercount within a tool loop. Very large prompts can still require smaller inputs.
  A tool batch shares up to one third of the input space left after the fixed prefix.
  Bounded results enter the transcript. JSON tool events retain the original tool output.
- **Subagents are synchronous and depth-1.** A child runs to completion before the parent
  continues; nested subagents are refused.
- **Model-assisted compaction.** The summary is only persisted when the model returns a
  complete, non-empty summary; a failed summary leaves the original context intact.
- **In parallel tool execution, `read` and `ls` are the parallel ones.** `grep`, `glob` and
  mutating tools run sequentially in call order.
- **Live model discovery needs credentials and network.** Without credentials `models` uses
  the built-in catalog; live fetches have a 5 s timeout and fall back to the 24 h cache then
  the catalog. Any model id is still accepted with `--model`.
- **Codex OAuth uses the public CLI client id** and the fixed `auth.openai.com` /
  `chatgpt.com` endpoints; for a local mock, seed `auth.json` with a fresh credential and
  override the base URL with `--base-url`.
- **Native Windows is experimental and untested on real Windows hardware.** WSL2 is the
  tested path; no Windows release asset is published yet, so `install.ps1` builds from
  source.

## Credits

- **Caphar (Capy)**, the capybara — mascot and banner art, drawn in blood red.
- Built with [Blood](https://blood-lang.org) and its first-party packages: `http`, `http.tls`,
  `walk`, `regex`, `fuzzy`, `diff`, `md`, `syntax`.
- The wire formats follow the public OpenAI Chat Completions / Responses and Anthropic
  Messages APIs, and the Codex OAuth flow follows the public Codex CLI login flow.
