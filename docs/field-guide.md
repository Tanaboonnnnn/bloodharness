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
