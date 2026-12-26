# bloodharness benchmarks

These historical measurements predate adaptive compaction. The v0.2.2 overhead totals
counted the skill catalog twice. See [current accounting](architecture.md#token-budget).

Measured on `tian-proxy` (Linux x86_64, 2 cores, ~2 GB RAM, no Node, no LLM API key) on
2026-12-25 against bloodharness **v0.2.2** (`14d182f` + release commit, binary 5,161,648
bytes). Token estimates use **chars/4** (ceil over UTF-8 bytes) everywhere.

Labels: **[measured]** re-measured here on the current binary; **[recorded]** from a
recorded run in this repo/artifacts; **[source]** read from source; **[report]** published
report number. Reference harnesses (pi, minimax-code, opencode, Claude Code) could not be
run on this device (no Node/Bun, no API key); their numbers are from source or reports.

## 1. Measured on tian-proxy

### Fixed context overhead (`stats --json`) [measured]

Run from the repo root with `XDG_CONFIG_HOME` pointing at a fixture directory (fixtures
live outside the repo in `~/.capy/artifacts/captain-caphar/handoffs/benchmarks/fixtures/`):

| Configuration | Prompt | Tools | Skills | MCP | Total | Tools |
|---|---:|---:|---:|---:|---:|---:|
| Default (4 built-ins + `subagent`) | 290 | 569 | 0 | 0 | **859** | 5 |
| All 7 built-ins (+ `subagent`) | 347 | 933 | 0 | 0 | **1,280** | 8 |
| 1 skill (`release`, 58-char description) | 383 | 632 | 82 | 0 | **1,097** | 6 |
| MCP mock (2 tools + instructions) | 344 | 569 | 0 | 109 | **1,022** | 5 |
| 1 skill + MCP mock | 436 | 632 | 82 | 109 | **1,259** | 6 |
| Custom tool (`deploy`) | 290 | 603 | 0 | 0 | **893** | 6 |
| Custom agent (`reviewer`) | 296 | 569 | 0 | 0 | **865** | 5 |

Prompt bytes include the cwd path and model/provider line, so fixture/cwd differences move
the total by a few tokens (README's canonical 859 / 1,095 / 1,029 / 1,267 use the same
fixtures with slightly different text/cwd). `stats --json` counts tool schemas without the
OpenAI `{"type":"function","function":...}` wrapper; the wire request is larger (see below).

### Startup [measured]

`python3 .../measure_startup.py ./bloodharness` (one warm-up run excluded, median of 5):

- Final run: **1.15 ms** median (min 1.14, max 1.21); five consecutive runs: 1.13–1.22 ms.
- Demo run (`run_demo.sh`): 1.35 ms median.
- Occasional 4.4 ms median when measured immediately after other heavy work (cold page
  cache / load); goal ≤ 50 ms.
- Warm page cache only: cold-cache startup was not measured (`drop_caches` needs root).

### Peak RSS [measured]

- `measure_rss.sh` headless `exec "read README.md"` vs local mock: **6.0 MB** (`exit=0`).
- `run_demo.sh` (different README fixture): **5.6 MB**; recorded runs: 5.6–6.1 MB. Goal ≤ 25 MB.
- Memory contrast, not a harness number: headless Chromium on example.com = 213.7 MB single
  process / 1,590.9 MB total across processes [recorded, Capmurk measurement].

### Binary, source, tests [measured]

| Metric | Value |
|---|---|
| Binary | 5,161,648 bytes (5.16 MB / 5,040 KiB), stripped ELF x86-64, dynamically linked libc |
| Source | 50 `.blood` files, 23,829 lines (25 non-test files / 14,461 lines; 25 test files / 9,368 lines) |
| Tests (debug) | `blood test` → 344 passed, 0 failed |
| Tests (release) | `blood test --release` → 344 passed, 0 failed |

### Scripted 4-step task token accounting [measured]

Task: `read README.md` → `write .blood/mock-demo.md` → `bash wc -l .blood/mock-demo.md` →
final text, against `mock_llm.py` (OpenAI Chat Completions, default 5 tools, sandbox cwd,
`--no-context-files`). Computed from the mock request log bodies (compact JSON, chars/4),
not from the mock's scripted usage numbers:

| Request | Tool call | System | Tools | History | Total | Fixed share |
|---:|---|---:|---:|---:|---:|---:|
| 1 | `read` | 291 | 607 | 11 | 909 | 98.8% |
| 2 | `write` | 291 | 607 | 172 | 1,070 | 83.9% |
| 3 | `bash` | 291 | 607 | 295 | 1,193 | 75.3% |
| 4 | final | 291 | 607 | 371 | 1,269 | 70.8% |
| **Total** | 4 requests | **1,164** | **2,428** | **849** | **4,441** | **80.9%** |

- Fixed overhead per real request is **898 tokens** (291 system + 607 wire tools), not 859:
  the OpenAI wire wraps each schema in `{"type":"function","function":...}` (2,428 chars vs
  2,273 in `stats --json`). System is 1,161 chars vs 1,159 in `stats` (sandbox cwd +
  `mock-model`).
- No trimming or compaction occurred: max context 1,269 tokens vs trigger 111,616
  (`128,000 - 16,384`). These numbers therefore equal a no-trimming baseline; history adds
  849 tokens (19.1%), and without history the four requests would be 3,592 tokens. Tool
  output caps were not hit (README 350 chars, write result 50, bash 18).

### Compaction [source + recorded]

- Trigger: `contextWindow - 16,384` (128,000 → 111,616; 20,000 → 3,616); keep ~20,000 recent
  tokens; cut only at user/assistant boundaries, never tool results; structured summary
  (Goal, Constraints & Preferences, Progress, Key Decisions, Next Steps, Critical Context,
  read/modified files); originals stay in the session file.
- Recorded scripted run (`contextWindow: 20000`, 81 KB `big.txt`, mock summary): auto
  compaction **26,341 → 695 tokens**; manual `/compact` **26,331 → 685 tokens** [recorded,
  BLOO-13]. The summary was mock text, not a real-model summary.

### Tool output caps [source]

| Tool | Cap |
|---|---|
| `read` | 2,000 lines / 50 KB head, continuation notice, `offset`/`limit` |
| `bash` | last 50 KB tail; full output spilled to `$TMPDIR/bloodharness-bash-<pid>-<n>.log` |
| `grep` | 100 matches, 500 chars per line |
| `glob` | 1,000 results |
| `ls` | 500 entries |

## 2. Comparison with references

| Harness | Fixed prompt + tools | Full-task tokens | Runtime / size | Source |
|---|---|---|---|---|
| **bloodharness v0.2.2** | **859** stats / **898** wire (default 5 tools) [measured] | 4,441 for the 4-step mock task [measured] | 5.16 MB native binary, 6.0 MB RSS, 1.15 ms startup [measured] | this repo |
| **pi 1.11.0** | **~1,292** (2,456 prompt + 2,712 tools chars, chars/4); **~975** without `<docs>` [source, re-run `measure.py`] | 17.35M/task in minimax report [report] | Node/TS; 4 default tools (8 built-ins); loop 159 lines [source] | `earendil-works/pi` @ `e722c253` |
| **minimax-code 0.8.5** | not measured here | **20.68M/task** (MiniMax) vs 48.23M (Claude Code) vs 17.35M (pi); 2.3x spread, 230 tasks, M4 [report] | Node/TS; full TUI + desktop; PTC `run_code` −23%/−44% tokens; prefix freeze −95.9% uncached input [report] | arXiv 2612.13801 (v0.8.0) |
| **opencode 2.6.7** | not measured here | not measured here | Node/Bun/TS; skills, MCP, plugins, agents, commands [source] | `anomalyco/opencode` @ `fe8458b1` |
| **Claude Code 2.1.280** | not measured here | **48.23M/task** in minimax report [report] | Chromium headless 213.7 MB RSS single process is a memory contrast, not a harness number [recorded] | minimax report / Capmurk |

What is and is not comparable:

- The only like-for-like number is fixed prompt + tool overhead at chars/4: bloodharness
  **859** (stats) / **898** (wire) vs pi **~1,292** default (~33% less) and **~975** without
  pi's `<docs>` section (~12% less). Both use the same chars/4 estimate.
- The minimax/Claude/pi **millions of tokens per task** are full-task totals on 230 real
  tasks with a different model (M4) and benchmark; they are not comparable to our 4,441-token
  mock task. Use them as directional evidence that context accounting dominates cost, not as
  a head-to-head score.
- minimax-code's compaction reserves 16,384 + safety 2,048 and keeps 20,000 recent tokens
  [report]; bloodharness uses 16,384 reserve and ~20,000 keep [source]. Its PTC and prefix
  freeze are mechanisms we do not implement (we do freeze the prompt/tool prefix per session).

## 3. Feature matrix

Reference columns are [source] from the research docs unless marked [report]; bloodharness
is [measured/source].

| Feature | bloodharness v0.2.2 | pi 1.11.0 | minimax-code 0.8.5 | opencode 2.6.7 |
|---|---|---|---|---|
| Providers | OpenAI-compatible, Anthropic Messages, OpenAI Responses via Codex OAuth; any compatible `--base-url` | OpenAI-compatible, Anthropic, Responses/Codex, ~40 providers (Google, Bedrock, Mistral, Azure, …) | MiniMax OAuth, Codex OAuth, Anthropic OAuth, BYOK over 4 protocols (Anthropic, OpenAI completions/responses, Gemini) | multi-provider via models.dev/AI SDK; `auth login` key/OAuth |
| Tools | 4 default (`read`,`bash`,`edit`,`write`) + `subagent`; opt-in `grep`,`glob`,`ls`; `skill`; MCP; custom tools | 8 built-ins (`read`,`bash`,`powershell`,`edit`,`write`,`grep`,`find`,`ls`), 4 default; extensions; optional codemode/tool_search | core tools + MCP + PTC `run_code` + browser/computer-use + desktop tools | read/edit/shell/grep/glob/webfetch/websearch + MCP + Code Mode `execute` |
| Skills | `SKILL.md`, metadata-only catalog, `skill` tool, `/skills`, `skill list` | `SKILL.md`, metadata-only, `/skill:name` | portable `SKILL.md`, budgeted catalog | `SKILL.md`, metadata-only, `skill` tool, `/skills`, HTTP catalogs, MCP skills |
| MCP | stdio client; fresh server per tool call (stateless); tools + instructions | stdio + Streamable HTTP + OAuth (`packages/mcp`) | MCP with deferred Tool Search, remote OAuth, `mcp login` | local stdio + remote Streamable HTTP + OAuth/PKCE; Code Mode default; pools |
| Hooks / plugins | shell hooks at 5 points (`before_tool`,`after_tool`,`before_prompt`,`on_start`,`on_compaction`); config custom tools; no JS runtime | TypeScript extensions (~40 lifecycle events, tool/command/shortcut/provider registration), packages | plugins bundling skills/MCP/hooks/subagents/Mini Apps; marketplace | JS/TS V2 plugins (hook domains + transforms), npm/local packages, `plugin` CLI |
| Custom commands | markdown commands global/project, `$ARGUMENTS`/`$1..$N`, `` !`shell` ``, built-in `/init` `/review` | markdown prompt templates (`$1`, `$@`, defaults), extension commands | plugins/skills; no markdown command files found in research | markdown commands global/project, `$ARGUMENTS`/`$1..$N`, `` !`shell` ``, frontmatter agent/model/subagent; MCP prompts |
| Subagents | markdown/config agents + built-in `general`/`explore`; synchronous, depth 1; `subagent` default tool | none built in (extensions can add) | built-in `explore`/`worker`/`verifier`, depth 1, background tasks, Bunny coordinator/worker | built-in `build`/`plan`/`general`/`explore`; markdown agents; background child sessions; depth 1 |
| Sessions / undo / picker | JSONL tree; `--continue`/`--resume`/`--fork`; cwd-scoped numbered picker; `/undo` `/redo`; `session list`/`export` | JSONL v3 tree; `--continue`/`--resume` picker/`--fork`; `/tree` `/fork` `/clone`; `/export` HTML/JSONL; `/share` | sessions; `/fork` `/rewind` `/tasks`; SQLite/JSONL store | `session list/delete/export/import`; `/sessions` `/fork` `/undo` `/redo` `/timeline` `/find` `/worktrees` |
| Compaction | `contextWindow - 16,384`, keep ~20k, 6-section summary + file lists, originals kept, `/compact`, overflow retry | `contextWindow - 16,384`, keep ~20k, structured summary + file lists, iterative update, branch summary, overflow recovery | reserve 16,384 + safety 2,048, keepRecent 20,000; 8-section checkpoint + last 2 user queries + retrieval; candidate ladder; usage anchor | compaction agent + `/compact`; session compaction hook; formula not measured in our research |
| Permissions | named modes `ask`/`auto`/`readonly`/`full` (`--permission`, `/permission`, `--yolo`/`--readonly`); auto review of risky bash and out-of-cwd writes; `allow`/`ask`/`deny` glob rules (deny > ask > allow); agent allow/deny | no built-in permission system/sandbox; extension `tool_call` hook; project trust gate | modes `default`/`acceptEdits`/`bypassPermissions`/`auto`/`off`; allow/deny/ask rules; protected roots; trash-delete; macOS-only sandbox in OSS | ordered allow/ask/deny rules per action/resource; agent permissions; `--auto`/`--yolo` |
| TUI | line-mode REPL (ANSI colour, streaming markdown, context bar, usage footer); no panes/mouse | full-screen TUI (fullscreen/regular), component library, keybindings, images | full-screen TUI + desktop app; Plan Mode, dialogs, diff viewer | full-screen TUI + server/web/desktop; dialogs, diff viewer, worktrees |
| Windows | platform layer + `install.ps1`; WSL2 tested; native Windows experimental/untested; no Windows asset | Node/TS; Windows supported (`powershell` tool) | Node/TS; cross-platform (trash-delete macOS/Windows/Linux) | Node/Bun/TS; cross-platform |
| Binary / runtime | single native ELF binary, no runtime deps | Node/TS npm package | Node/TS npm package | Node/Bun/TS |
| Tests | 344 offline, debug + release pass [measured] | vitest suites in repo; not run here (no Node) | tests in repo; not run here (no Node) | tests in repo; not run here (no Node) |

## 4. What we cannot claim yet

- **No real-model task benchmark.** There is no LLM API key on this device, and the mock is
  deterministic with scripted usage numbers. Our 4-step accounting is computed from request
  bodies with chars/4, not a real tokenizer or a real model's output.
- **Reference harnesses were not run here.** There is no Node/Bun on tian-proxy, so pi,
  minimax-code and opencode numbers are from source or the published report.
- **Windows native is untested.** WSL2 is the tested path; native cross-compile reaches the
  link step but lacks MSVC/Windows SDK import libs, and `install.ps1` was not executed.
- **Cold-cache startup was not measured** (`drop_caches` needs root); all startup numbers are
  warm page cache.
- **Compaction numbers are from a recorded scripted run** with a mock summary, not a
  real-model summary or a long real session.

A real eval would need: (1) an API key in the environment (`OPENAI_API_KEY` or
`ANTHROPIC_API_KEY`), (2) a task suite with verifiers (e.g. a small repo-fix set), and (3) a
runner that executes each task in a clean sandbox and records provider usage. Once available:

```sh
export OPENAI_API_KEY=...
./bloodharness --provider openai --model <model> --yolo exec "<task>" --json
```

Run the same tasks/model against pi, minimax-code and opencode on a machine with Node/Bun,
then compare pass rate, tokens/task (input, output, cache) and cost. Until then, only the
fixed-overhead and footprint numbers above are directly comparable.

## Reproduce

```sh
source /home/tian-proxy/bloodbrowser/env.sh
cd /home/tian-proxy/blood-harness
./bloodharness stats --json
./bloodharness --tools all stats --json
XDG_CONFIG_HOME=<fixture>/config ./bloodharness stats --json
python3 ~/.capy/artifacts/captain-caphar/handoffs/docs/measure_startup.py ./bloodharness
bash ~/.capy/artifacts/captain-caphar/handoffs/docs/measure_rss.sh ./bloodharness
bash ~/.capy/artifacts/captain-caphar/handoffs/benchmarks/run_task_accounting.sh ./bloodharness
blood test && blood test --release
```

Fixtures and the task-accounting script live outside the repo in
`~/.capy/artifacts/captain-caphar/handoffs/benchmarks/`; the repo stays pure Blood.
