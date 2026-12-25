# bloodharness field guide

Blood 0.0.22 is a young language with a strict effect system and a few sharp edges. This is
the list of things we hit while building bloodharness — language rules, stdlib surprises,
HTTP/SSE details, and the test techniques that keep the suite offline. Copy-pasteable
patterns where they help.

## Toolchain and a small machine

- `source ./env.sh` in every shell that runs `blood`; it puts `blood` (0.0.22), `clang-19` and
  `wasm-ld` on `PATH` and sets `LD_LIBRARY_PATH` and `BLOOD_CC`.
- On a 2 GB machine a cold `blood check` of the whole project can peak around 1.4 GB. Warm the
  module you are editing first (`blood test src/<module>.blood` or `blood check
  src/<module>.blood`), then run the full check.
- One compile at a time. If you run builds in parallel, a memory guard may kill the largest
  `blood` process with no output — wait and retry.
- `blood test` exits **2** when no tests match; a filter that matches nothing looks like a
  failure but is just the exit code.
- `blood test <file.blood>` runs its sibling `<name>_tests.blood`. `blood test -k "<name>"`
  compiles only matching tests (fast inner loop).
- `blood lint` reports advice as well as errors; `blood-lint.json` here allows
  `unwired_export`.

## Language rules that bite

- `let` is mutable; there is no `let mut`. `needs` comes before `fails` in signatures.
- `?` must be inside a `try` block or a `fails` function; tests may use `?` directly.
- Read parameters are borrows. `.clone()` a `str`/struct/`Vec` before moving it into an owned
  value. `for x in vec` borrows elements — clone when you need to keep one.
- `mut` parameters are borrows and cannot be returned; use `move` parameters (e.g.
  `run_turn(move state: AgentState, ...)`) or mutate in place
  (`validate(mut cfg: Config) -> ()`).
- `catch` arms: a catch-all `e =>` only works when the `try` block fails one error type; use
  `_ => ?` to pass other errors through. A `catch` guard cannot mutate.
  For a multi-error function with tail calls, write the `?` explicitly:
  `parse(...)?`, otherwise you get `unhandled_failure`.
- `if cond is .Some(x) { ... }` bindings only live inside that `if`/`match` arm, not in
  following statements.
- `str` has no `+`; use `"${a}${b}"`, `s.push(t)` or `std.text.join`. It is `std.text.lower`,
  not `to_lowercase`.
- Test names share the symbol namespace with functions — don't name a test like a helper.
- `@derive(Copy)` cannot hold `str`. `@derive(std.Json)` works on enums (externally tagged
  `{"Variant":{...}}`) and on unit enums with `@std.Json(rename_all: "snake_case")`.
- `std.path.parent` fails `NotFound` at the root; handle it.
- `std.time.Timestamp.ns` is private: use `std.time.wall_ns()` for epoch nanoseconds.

## Versions and files

- **`write_atomic` is 0644 in 0.0.22**, not 0600. Credential files must be written with
  `std.sys.AtomicFile.create(path, 384)` + `write_all` + `commit` (384 = 0600). Create the
  config directory with `create_dir_mode(dir, 448)` (0700), falling back to `make_dir_all`
  when a parent is missing.
- `Fs.with_lock(path, std.os.FlockMode.Exclusive, || -> Result<...> { ... })` works for the
  token-refresh lock (`auth.lock` stays in the config directory).
- Reading a file that may not exist: `try { .Some(Fs.read_text(path)?) } catch { IoError { .. }
  => .None, Malformed { .. } => .None }`.
- `.gitignore` ignores `.blood/` and the built `./bloodharness` binary; keep scratch outputs
  there.

## JSON

- `std.json.Value.Object { keys, values }` can be iterated and rebuilt with
  `std.json.object()` (`ObjectBuilder.push` / `finish`).
- `Value.get` fails `NotFound`; `get_view` returns `Option`. Views are cheap; use
  `x.as_str() ?? ""`, `x.as_u64() ?? 0`.
- `??` defaults a failure/Option to a value of the unwrapped type, not to another Option —
  chain defaults explicitly.
- `std.json.decode<T>(text)` fails `std.json.Bad`; wrap and fall back to defaults for config
  files.

## Effects, concurrency, abort

- `std.tasks.par_map` / `fork` workers can only reach **shareable** services. `std.sys.Fs` and
  `std.sys.Process` are shareable; `std.sys.Env` and `std.sys.Signals` are not — so
  `tools.execute` (which needs `Env`) cannot run inside `par_map`. That is why the agent loop
  parallelizes `read` and `ls` (Fs-only) and runs everything else sequentially.
- Calling `par_map` with a closure literal in a function that also captures an `on_event`
  closure parameter can trip a BIR `UseUninit` lowering bug on the loop back-edge. Isolate
  `par_map` in a helper and call the helper.
- `fork` tasks are linear: consume them on every exit path (`Task.join_ok(move t)`).
- `CancelToken.is_cancelled` and `HttpStream.next_sse_with_cancel` both need
  `std.tasks.Tasks`, so any layer that honors cancellation must declare `Tasks` even if a
  signature list forgets it.
- Signal watchers (`std.sys.SignalWatcher`) are linear; consume the `Option<SignalWatcher>`
  with `match` and `Signals.close(move w)`. The CLI uses `Signals.try_recv` plus a
  `CancelSource` token passed to the provider stream; a scoped watcher task cannot use
  `Signals` because it is not shareable.

## HTTP client and SSE

- `std.sys.Host` already includes `Signals`, `Fs`, `Process`, `Env`, `Stdio`, `Clock`,
  `Random`, `Net`, `Poll`. `std.os.args()[0]` is the first CLI argument.
- Default stream configs refuse cleartext and private IPs. For local/plain-HTTP endpoints set
  `allow_http: true, allow_private_ips: true, max_body_bytes: .None`. `main` provides
  `http.ClientFetch(http.ClientFetchConfig { allow_http: true, allow_private_ips: true })`,
  `http.DnsLookup`, `http.tls.Live` and `http.TlsNone` is available for in-process test
  servers.
- `HttpStream` is linear: `defer http.HttpStream.close(move s)`. Read events with
  `next_sse(mut stream, mut parser)` (or `next_sse_with_cancel`); each step returns
  `Option<http.SseEvent>` with `.event` (the `event:` line, empty when absent) and `.data`.
- SSE wire format: events are `event: <name>\ndata: <json>\n\n`; OpenAI additionally terminates
  the stream with `data: [DONE]`. Servers that omit `event:` lines are handled: the Anthropic
  and Codex adapters fall back to the JSON `type` field when `event` is empty.
- A streaming response with `Connection: close` and no `Content-Length` works for a close-
  delimited body; use `Content-Type: text/event-stream`, flush every event, and stop the
  server when the client disconnects.
- Non-2xx responses: read the body for the message and map 401/403 → `Auth`, 429/5xx →
  retryable `Http`, context-length text → `Overflow`, rest → `Protocol`. A mid-stream
  transport error is retryable `Network`.
- OpenAI finish reasons: `stop`/`end` → stop, `length` → length, `tool_calls`/`function_call`
  → tool use, anything else (including `content_filter`) → error. Anthropic stop reasons:
  `end_turn`/`stop_sequence`/`pause_turn` → stop, `max_tokens` → length, `tool_use` → tool use,
  `refusal`/`sensitive` → protocol error, `schema_enforcement_failed` → retryable.
- OpenAI usage maps `prompt_tokens - cached_tokens` to input; cached tokens come from
  `prompt_tokens_details.cached_tokens` (falling back to `prompt_cache_hit_tokens`). Anthropic
  reports `input_tokens`, `cache_read_input_tokens`, `cache_creation_input_tokens` in
  `message_start` and `output_tokens` in `message_delta`. Codex reports `input_tokens`,
  `input_tokens_details.cached_tokens`, `output_tokens`, `total_tokens` in
  `response.completed`.
- Streaming adapters start with `stop = .Pending` so `finish()` can infer `ToolUse` from the
  presence of tool calls when the server never sends a finish reason; empty streams still
  finish as `Stop`. Codex keeps an `ended` list so `ToolCallEnd` is emitted once across
  `response.function_call_arguments.done` and `response.output_item.done`.

## Tools and the agent loop

- `bash` runs with a command budget that must outlive the wait deadline by a small grace (1 s
  here): `wait_within` drains output into internal buffers that `read_*_within` only flushes
  if the budget has not expired, so a timeout needs the grace to recover partial output before
  `abort`. It then collects descendants (`ps -axo pid=,ppid=`) and SIGKILLs survivors.
- `run_bash` checks `std.sys.allows_native_spawn()`: under `Process.Test` it falls back to
  `Process.run_status`.
- `edit` strips a BOM and normalizes CRLF for matching, then restores them on write. Every
  `oldText` must be non-empty and match exactly once; overlaps are rejected; any failure
  writes nothing and names the edit index. The result carries a unified diff.
- `write` and `edit` report modified files so compaction can list them.
- `read` treats NUL bytes or invalid UTF-8 as a binary file, counts rendered bytes (including
  the line-number prefix), never splits a line, and appends
  `\n[Showing lines A-B of N. Use offset=K to continue.]`.
- Every tool call must produce a result — unknown tool, invalid JSON/args, read-only denial,
  approval denial, abort — so the transcript stays valid for the next request.
- Approval is a callback from the agent loop: `yolo` → Allow, `readonly` → Deny, otherwise ask
  `allow <name>? [y/N/a]` on stderr. `AllowAll` flips the session to yolo.
- Per the spec, retries are 3 retries after the initial attempt with delays 2 s / 4 s / 8 s
  (`retry_delay_ms(1..3)`), only for retryable errors. A `ChatResult.error` is authoritative:
  Auth, Protocol and Aborted are never retried.
- `Usage.context_tokens` is recomputed after a forced compaction so the footer reflects the
  request that was actually sent.

## OAuth specifics

- The Codex OAuth endpoints are constants (`auth.openai.com`, `chatgpt.com`), so the live
  login flow needs real network; the tests cover the flows with mock token URLs and an
  in-process loopback server. For a local demo, seed `auth.json` with a fresh credential
  (`expires` more than 5 minutes ahead) and override the API base with `--base-url`.
- `resolve` refreshes when `now_ms + 300_000 >= expires` under `auth.lock`, re-reads after
  taking the lock, keeps the stored `account_id` when the refreshed token has none, and fails
  `Auth` (no env fallback) if the refresh fails.
- `new_pkce()` needs `std.sys.Random`, so every function that starts a login (`login_browser`,
  `login_codex`, `cli.cmd_login`) declares `Random` in `needs`.
- `login_browser` serves the callback on `127.0.0.1:1455`; if the port is taken it prints the
  URL and reads the pasted redirect URL from stdin. `serve_callback` uses
  `http.ServeOptions { tick_ms: .Some(50), drain_ms: 200 }` so the server stops quickly once
  the code lands.
- The device flow polls every `interval` seconds (default 5), treats 403/404 and
  `deviceauth_authorization_pending` as "keep waiting", adds 5 s on `slow_down`, and gives up
  after 15 minutes.

## Testing offline

| Need | Layer |
|---|---|
| Provider replies | `StubProvider`, `http.Client.Stub`, in-process loopback `http.App` |
| Credentials | `std.sys.MemFs` + `Env.Test` |
| Filesystem | `TempDir` + `SystemFs`; `MemFs` for pure paths |
| Commands | `Process.Test` (plus `SystemProcess` for real bash tests) |
| Clock | `Clock.Fixed` / `Clock.Test` (virtual sleep) / `Clock.Live` |
| Randomness | `Random.Fixed` (deterministic) / `Random.Live` |
| Stdin/stdout | `Stdio.Capture` |

- In-process `http.App` servers need `Clock.Test` or `Clock.Live`: with `Clock.Fixed` the
  server's tick never fires. With `Clock.Test`, client sleeps advance the shared clock —
  nudge it (e.g. 10 ms) after the client finishes so the server's tick sees the done flag and
  stops; otherwise `serve_on` can wait forever.
- `http.Client.Stub` is ideal for request-shape assertions (exchange/refresh, redirects);
  real loopback tests need `http.ClientFetch(allow_http: true, allow_private_ips: true)` +
  `http.tls.Live` + `http.DnsLookup` + `std.sys.Dns.Live` + `std.sys.TlsRoots.Live` +
  `std.tasks.PoolTasks`.
- `Stdio.Capture.read_in` returns 0 immediately when its buffer is empty (unlike a terminal);
  pre-feed stdin for fallback-path tests.
- `Random.Fixed` produces duplicate entry ids across appends; use `Random.Live` in any test
  that appends several session entries, otherwise `session.active_branch` (which walks by id)
  breaks.
- `Option<std.os.Fd>` is linear: consume it with `let .Some(fd) = blocker else { return }`
  before `defer close(move fd)`.
- `Retry`s with `Clock.Test` assert exact virtual elapsed time (e.g. 6 s for 2 s + 4 s).

## v0.2 seams: skills, commands, MCP, hooks, agents, platform

### MCP

- **A fresh server is spawned per tool call.** `tools.execute` only has `Fs/Process/Env`
  needs and no persistent client handle, so each `mcp__...` call runs initialize →
  initialized → tools/list → tools/call → close. Stateful MCP servers do not retain session
  state across calls, and each call pays server startup; on the 2 GB device this keeps at
  most one child alive at a time. The transport seam is an exchange closure
  `(line, read, timeout_ns) -> Result<Option<str>, McpError>`: tests drive `run_session`
  with a fake queue, `connect_and_run` drives a real `IoChild`.
- **MCP specs/instructions travel through `cfg.tools` as encoded entries**
  (`mcp__<server>__<tool>\u{1F}<json>` and `mcp-instructions\u{1F}<json>`). `tools.specs`
  parses tool entries, `prompt.mcp_instructions_section` parses instruction entries, and
  `main.blood` injects them after discovery. `--no-mcp` is detected inside `tools.execute` by
  scanning `std.os.args()` (and `mcp.enabled: false` in config), because `tools.execute` does
  not receive `cfg`.
- `config.json` top-level keys are camelCase (`baseUrl`, `maxTurns`, …), but the `mcp`
  sub-object is parsed manually and uses snake_case (`timeout_ms`, `startup_ms`, `catalog_ms`,
  `exec_ms`). A manual test using `base_url` silently falls back to the real endpoint.
- `std.sys.IoChild` is linear: every exit path must consume it (`close`, `abort`, or
  `detach`). `wait_within` returns `Option<Exit>` and fails `IoError`, so inside `try` it
  needs `?` (`try { child.wait_within(...)? } catch { ... }`).
- `std.sys.argv_command(argv)` + `cmd.env = .Some(entries)` spawns the child;
  `std.sys.Env.vars()` gives inherited `(key, value)` pairs. `SpawnOptions.piped()` sets
  `own_group = true`, so `IoChild.abort` kills the whole process group.
- `std.Vec.remove(0)` in a loop triggers `remove_front_in_loop`; use `std.VecDeque`
  (`push_back`/`pop_front`) for pending lines.
- `McpTimeouts` holds only `u64`s; `@derive(Copy)` keeps reads copying and avoids lint.
- `std.sys.Env.Test.push_arg("--no-mcp")` covers the `--no-mcp` execution path offline.
- `mcp list` exits 0 even when a server reports an error (status/error are in the output);
  `mcp test` exits 0/1 and accepts the exact configured server name (not the normalized one).
- `stats --json` keeps `tools_*`/`tool_count` for built-in tools only; MCP is reported in
  `mcp_tools_bytes`/`mcp_tools_tokens`/`mcp_tool_count`, and `overhead_tokens` includes both.

### Hooks and custom tools

- **`match` is a Blood keyword.** The `Hook` struct field is named `pattern`; the config key
  remains `match`.
- Blood string interpolation treats `$BLOODHOOK_EVENT` / `$BLOODTOOL_NAME` as variable
  references: use `$$BLOODHOOK_EVENT` in normal strings or raw strings for bash `$VAR`
  literals.
- `std.sys.Process.Test` makes `spawn_io` fail with `native process spawn is not available`;
  hooks and custom tools fail open there. Real process tests use
  `std.sys.SystemFs, std.sys.SystemProcess, std.sys.Env.Test` + `TempDir` and must seed
  `PATH` in `Env.Test` (env entries replace the child environment).
- `std.sys.Env.vars()` is needed to inherit env for hooks/custom tools; `cmd.env = .Some(...)`
  replaces the whole environment, so `PATH` must be present.
- `std.sys.Stdio.Capture.stdout_text()` does not drain; call `clear_stdout()` between multiple
  `cmd_stats` calls in one test. There is no `clear_stderr()`.
- Closures cannot live in locals; pass inline closures capturing local `Vec`s for the `_with`
  seams.
- `FileConfig.tools` is `Option<std.json.Value>`: an array is the built-in tool list, an
  object is custom tools. Custom tool entries are encoded into `Config.tools` as
  `customtool\u{1F}<json>` so `tools.specs`/`stats`/`repl`/`main` see them without new
  plumbing; `Config.custom_tools` carries definitions for execution.
- Custom tool names are rejected if they collide with built-ins (`read/bash/edit/write/grep/
  glob/ls/skill/subagent`), start with `mcp__`, contain invalid characters, or duplicate
  another custom tool. Args JSON goes on stdin; env also has `BLOODTOOL_NAME`/`BLOODTOOL_ARGS`.
- `blood test src/config.blood` also runs transitive `main_tests`; update expected
  `tool_count` when adding default tools.

### Agents and subagents

- Agent `mode` defaults to `subagent`; primary-mode agents are refused by the subagent tool
  (`agent <name> is primary-mode and cannot be launched as a subagent`).
- `subagent` is auto-enabled by default (the fifth default tool), because built-in `general`
  and `explore` always exist. `all_tools()` stays 7 and `is_builtin("subagent")` is true.
- Subagent runs are synchronous (one tool result with final text + usage summary), not
  background; child events are suppressed. The child gets a fresh in-memory session, the
  parent provider, the agent's model/provider override, `steps` as max turns, filtered tools,
  inherited hooks/custom tools/agents, and depth+1. Depth limit is enforced both by removing
  `subagent` from child tools and by an explicit `subagent depth limit reached (1)` error.
- Tool validation enforces `enabled_tools` (`tool not enabled: <name>`), which is required
  for restricted subagent tools and also blocks hallucinated calls to disabled tools.
- Permissions: deny wins; empty allow = all parent tools; allowed built-in tools are added
  even if the parent did not enable them (so `explore` always gets `read`/`grep`/`glob`/`ls`).
- `Vec` indexing returns a view; `.clone()` when storing/returning elements (e.g.
  `agents[0].clone()`).
- `stats.blood` was not changed for hooks/agents: custom tool tokens count in `tools_*` and
  agent descriptions in `prompt_*` via `compute_with_features`.

### Skills and commands

- Blood string interpolation treats `$ARGUMENTS` in normal strings as a variable reference:
  use `$$ARGUMENTS` in normal strings or raw `r"$ARGUMENTS"` in code. `$1`/`$5` literals are
  fine.
- `std.text.push_char` requires the refined `std.text.Char(c)` constructor when iterating
  `chars()` as `u32`.
- Vec-mutating helpers need `mut` on the parameter and `mut` at every call site; `for` loop
  elements are borrowed views, so return/store `.clone()`.
- `split_frontmatter` must clone both slices before returning to avoid a live-view borrow
  error.
- `assert x is .Some(v)` standalone is rejected in tests; use `is .Some(_)` or the `&&` form.
- Nested skill IDs use the leaf directory name (`teams/release/SKILL.md` → `release`); flat
  skills use the filename stem. A directory containing `SKILL.md` is one skill and is not
  recursed into.
- The `skill` tool is auto-enabled only when at least one skill is advertised (non-empty
  description, not hidden), keeping 0 tokens when no skills exist. `is_builtin("skill")` is
  true so `--tools skill` can force it, but `all_tools()` stays the original 7.
- Stats split: `skills_bytes`/`skills_tokens` measure the catalog section only; the `skill`
  tool schema is counted in `tools_bytes`/`tools_tokens`/`tool_count` (5 with skills).
- Command discovery is global + cwd project only (no ancestor walk for commands; skills walk
  ancestors depth 6). Shell injection runs `bash -c` with a 30 s timeout; non-zero exit with
  empty stdout inserts `[shell exited with code N]`.
- `--no-commands` disables custom commands and the built-in `/init`/`/review` templates;
  `--no-skills` disables discovery, catalog, the `skill` tool and `/skills`.

### Platform and Windows

- Blood 0.0.22 exposes compile-time `std.os.target()` / `std.os.windows()` /
  `std.os.macos()` and `std.path.host_flavor()`; `std.sys.Command.win_shell(comspec, raw)`
  builds the Windows `cmd.exe /d /s /c "<raw>"` command (constructible on Linux, so it is
  unit-testable).
- `std.path.join` always joins with `/` even on Windows; `std.path.join_in(.Windows, …)` uses
  `\`. `std.path.parent`/`relative`/`normalize` are POSIX-only; use `parent_in`/`relative_in`/
  `normalize_in` with `host_flavor()`. `std.path.parent_in` fails `std.NotFound`, so callers
  need `?` inside `try`.
- Returning a view from an `Option<str>` pattern (`if v is .Some(s) { return .Some(s) }`) is
  rejected (`view_escapes`); clone it. `tmpdir ?? "/tmp"` also returns a view — clone.
- `std.sys.Env.Test` provides fresh env per `provide` block; `Env.Test.set` works for both
  POSIX and Windows variable names.
- `blood lint` flags a `catch` arm that returns `()` as `empty_catch_swallow`; assign the try
  result to a `_`-prefixed binding instead.
- Cross-compiling with `blood build bloodharness.main --target x86_64-pc-windows-msvc`
  compiles the whole project and reaches the link step, then fails on missing MSVC/Windows
  SDK import libraries (`kernel32.lib`, `ws2_32.lib`, …). No Windows binary is produced on
  Linux; `install.ps1` falls back to building from source until a Windows asset is published.
- Blood 0.0.22 `std.sys.Signals.Live` is Linux/macOS only (`ENOSYS` elsewhere), so the
  REPL/agent Ctrl-C watcher is inactive on Windows (already guarded with `catch IoError =>
  None`); Ctrl-C keeps its default behaviour.
- `oauth.login_browser` needs `std.sys.Env` (for `%COMSPEC%`); any new caller must provide it.
- `tools.spec_for("bash")` returns a Windows-specific schema on Windows (`cmd /C`); POSIX
  output is unchanged, so Linux token counts are unchanged.

### Session tree and UX

- `leaf` entries (`{type:"leaf", targetId, previousLeaf}`) implement undo/redo; `open` replays
  entries in file order so existing session files remain readable. `append_leaf` must set
  `s.leaf = target` after `append` (which sets the leaf to the new entry id). A `leaf` entry
  with `targetId` omitted (undo before the first entry) yields `leaf = None`; `redo_target`
  still finds `previousLeaf`.
- `sort_summaries_newest` needs `mut out` at the call site (`sort_summaries_newest(mut out)`),
  not just `mut` in the signature.
- `MemFs` is fresh per `provide { ... }` block in tests; cross-provide persistence tests must
  run both calls inside one `provide` (or use `SystemFs`/`TempDir`).
- `blood test src/session.blood` also compiles/executes transitive `repl_tests` cases that
  touch sessions; keep both green.
- `git init` in tests needs `-c user.email=... -c user.name=... -c commit.gpgsign=false` for a
  deterministic commit; `git diff HEAD` exits non-zero on an unborn HEAD, so the fallback path
  matters.
- `--resume` no longer requires a value; `--resume --continue` sets both picker and continue
  (picker wins). Non-interactive picker output goes to stderr so `-p`/`exec --json` stdout
  stays clean.
- `repl.resolve_session` needs `std.sys.Stdio` (for picker list/hint and cross-folder notes);
  `repl.run` uses `resolve_session_interactive(cfg, mut reader)` while `cli.cmd_print`/
  `cmd_exec` keep calling the non-interactive `resolve_session`.
- `Config` gained `resume_picker`; `CliArgs` gained `resume_picker` and `all_sessions`;
  `Command.SessionList` is `{ json, all }`.

### Reasoning effort and permissions (v0.2.1)

- **Reasoning effort** is `--reasoning <none|low|medium|high|max>`, config `reasoningEffort`
  or `/reasoning [level]`; the value rides `ProviderOptions.reasoning_effort` →
  `AgentOptions.reasoning_effort` into each wire builder and subagents inherit it. Unset or
  `none` omits the field everywhere. Mapping: OpenAI `reasoning_effort` (`max` → `high`);
  Anthropic `thinking: {type:"enabled", budget_tokens}` (low 1024, medium 4096, high 8192,
  max 16384, bumping `max_tokens` to `budget + 1024` when needed); Codex
  `reasoning: {effort, summary:"auto"}`. Compaction summaries force `reasoning_effort: ""`
  so they never enable thinking.
- **Thinking display** is `--hide-thinking`, config `showThinking` (default `true`) or
  `/thinking [on|off]`. Hiding is presentation-only: the REPL skips printing
  `ThinkingDelta`, but the `Thinking` block stays in the message and session history. `-p`
  and human `exec` stay thinking-free; `exec --json` still emits `thinking_delta`.
- **Permission modes** are `--permission <ask|auto|readonly|full>`, config `permission` or
  `/permission [mode]`; `--yolo` = `full`, `--readonly` = `readonly`. Defaults: interactive
  REPL `ask`, headless (`-p`, `exec`, `exec review`, `init`) `auto` via
  `config.command_is_interactive(cmd)`. Precedence: `--permission` > `--yolo` >
  `--readonly` > config `permission` > config `yolo`/`readonly` > default.
- **Rules** live in config `permissions: { allow, ask, deny }`; entries are `tool` or
  `tool:glob` (bash command glob, write/edit/read path glob raw or resolved, MCP/custom tool
  name). Precedence is deny > ask > allow; rules apply in `ask`/`auto`/`readonly` and `full`
  bypasses them. An explicit `allow` overrides the risky-pattern heuristic.
- **Auto review** (`auto`): deny rules deny with a reason; ask rules escalate to the prompt
  (headless: deny); risky bash (`rm -rf`, `sudo`, `curl`/`wget` piped to `sh`/`bash`,
  `chmod 777`, `git push --force`/`-f`, `mkfs`, `dd of=/dev/`, `shutdown`/`reboot`) and
  `write`/`edit` outside the cwd escalate to the prompt (headless: deny); otherwise allow
  and emit a dim `auto-review: allow <tool> <summary>` line. `before_tool` hooks run first
  and can still block.
- `AgentEvent.PermissionReview { text }` carries the review line: human `exec` prints it to
  stdout, `-p` to stderr, and `exec --json` ignores it so the JSONL schema is unchanged.
  `repl.approve_tool(reader, t, call)` now only prompts; the agent decides Allow/Ask/Deny
  first. `AllowAll` must update the loop-local mode as well as `state.options.permission`,
  and parallel `read`/`ls` execution is gated on `evaluate_permission(...).action is .Allow`
  so deny/ask rules on `read`/`ls` are honored.
- `ProviderOptions` and `AgentOptions` gained fields (`reasoning_effort`; `permission`,
  `permission_rules`, `interactive`); any struct literal constructing them must set them.

### Live model discovery (v0.2.2)

- `src/models.blood` (`bloodharness.models`) owns discovery: `fetch_models(provider, base_url,
  auth)` with a 5 s timeout on connect/headers/total/idle, and `list_models(provider, base_url,
  refresh)` which resolves credentials via `auth.resolve`, reads/writes the cache, and falls
  back to stale cache then the static catalog. No credentials → static catalog directly.
- Endpoints: OpenAI-compatible `GET {base_url}/models` (`Authorization: Bearer`), Anthropic
  `GET {base_url}/v1/models` (`x-api-key` + `anthropic-version: 2023-06-01`), Codex
  `GET https://chatgpt.com/backend-api/codex/models?client_version=<VERSION>`
  (`Authorization: Bearer` + `chatgpt-account-id`). Bases ending in `/v1` or `/models` are
  not doubled. Codex keeps `visibility` missing/empty/`list`/`visible`, reads
  `supported_reasoning_levels` as `{effort, description}` objects or plain strings (deduped in
  order), and accepts `models[]` or `data[]`.
- Cache: `<config_dir>/models-cache.json` (`ModelsCache { entries: [CacheEntry { provider,
  baseUrl, fetchedAtMs, models }] }`), 24 h TTL (`CACHE_TTL_MS`), keyed by provider +
  effective base URL. `--refresh` / `/models refresh` bypasses a fresh cache; a failed fetch
  falls back to stale cache, then the static catalog.
- `ModelInfo` gained `display_name`, `description`, `reasoning_levels: Vec<str>` (defaults
  `""`, `""`, `[]`); live entries enrich context/max_output/reasoning from the static catalog
  when the id matches, else 128000 / 8192 / false. CLI `models [--json] [--refresh]` appends
  `reasoning: low, medium, high` when levels are known; JSON includes `displayName`,
  `description`, `reasoningLevels` (empty = unknown). REPL `/models [n|refresh]` selects from
  the live list and applies its context window; `/reasoning` prints
  `reasoning: <current> (supported: low, medium, high)` when levels are known, and setting an
  unlisted effort is still allowed.
- `Command.Models` is `{ json, refresh }`, `CliArgs` gained `refresh`; `repl.handle_slash`
  needs `http.Client` for `/models` and `/reasoning`. Tests stub `http.Client.Stub` (path
  matching ignores `?client_version=`) and `std.sys.Clock.Fixed`; TTL expiry is tested through
  pure `cache_get(..., now_ms, ttl_ms)`.

### Version bump

- `VERSION` lives in `src/types.blood`; `package.blood` carries the package version. Tests
  asserting the version string live in `config_tests.blood`, `main_tests.blood`,
  `repl_tests.blood` (banner) and `theme_tests.blood` (banner literal) — update all of them
  together, then rebuild and run `blood test`.
