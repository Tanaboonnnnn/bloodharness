# Blood runtime preview

Branch implementation, pending compiler and integration checks. The changes are Blood.
The Linux workers use the existing executable, Git and bubblewrap as indicated below.

## Tool programs and context

Enable `--tools batch,grep,glob,ls,repo_map`. A batch is a bounded sequence of inspection
and transformation steps. References are one-based and must point backwards. Only the
first 64 KiB per intermediate step is retained. The last result is always visible.

```json
{"calls":[{"name":"read","arguments":{"path":"README.md"},"emit":"hide"},{"name":"filter","from":1,"contains":"MCP","skip":0,"take":20,"emit":"hide"},{"name":"count","from":2}]}
```

The filters apply before skip and take. Checks for enabled tools, permissions and
hooks remain in effect. This is a limited dataflow language without arbitrary code.
For disk sessions, results over 16 KiB through 4 MiB may be saved next to the session
as private .result-ID files. The model sees a bounded preview. Use `/output ID 100`
to skip the first 100 lines. The tool itself may already have truncated its input.
Treat saved content as sensitive. Sidecars currently require manual cleanup.

Automatic summaries refer back to identical large results within the new delta.
Recent messages are retained. Local summaries can carry short failures and saved
result references. Only the summary input is reduced, leaving session history intact.

Use `/cache` for observed cached input, main requests reporting cached reads, changes
to the model/provider/system/tool prefix, omitted bytes and admission credits.
A prefix change is a clue, not a provider-reported miss reason. Default OpenAI and
Anthropic endpoints also enable their existing cache controls for tool-free system
prompts of at least 4096 bytes. Codex keeps its existing session key.

## Admission and recovery

```sh
bloodharness --strict-budget --token-budget 80000
bloodharness --budget-micros 1000000 --rate-micros 20
```

The second example permits 50,000 local credits. Supply your own worst-case integer
price in millionths of a currency unit per token. Strict admission debits serialized
message and tool bytes, system bytes, 1024 units of overhead and the output allowance
before each attempt, including retries. Unused reservations are not refunded. This is
a process-local credit cap. It cannot guarantee provider charges or tokenizer counts.
Restarting resets the ledger. Strict mode refuses Codex and explicit reasoning efforts,
side questions, synchronous delegation and model-backed compaction. Local compaction
remains available. Bound real spend with provider account limits as well.

The loop shares three transient retries across a prompt. Partial display text can
remain visible. A retry restarts the request, without dispatching partial calls.
Identical calls or alternating pairs stop on repeated observation prefixes.
After a crash, resume the original session and send the next prompt. Unpaired
assistant calls get explicit unknown-outcome results. Inspect files before repeating
an operation. No automatic replay or exactly-once execution is promised.

Use `/checkpoint` before built-in edits and writes. A private .undo file is updated
before and after mutation. Resume the same session in the same directory for recovery.
Use `/rollback` or `/checkpoint discard`. A crash between mutation and journal update
can require manual reconciliation. The original file limits, conflict checks and
exclusions for external commands still apply.

## Coordination and steering

```text
/team 60000 Inspect parser | Review tests
/jobs
/relay FINISHED_ID RUNNING_ID
/collect
```

Each Linux team worker gets a detached worktree of committed HEAD. Use a trusted
repository. Worktrees share Git metadata and do not provide OS isolation. Workers
remain inspection-only. Collection attempts non-forced removal and reports any
retained checkout. Use `git worktree list` after crashes. Existing `/parallel` and
`/bg` use the current checkout. Allocation is reserved when workers start.

In a second writable REPL use `/steer SESSION_ID new guidance` to guide a running
session or worker under the same data directory. One pending message per target.
A message received during streaming can suppress the pending tool group. Delivery
occurs between requests, never inside an already executing command. A late message
may wait until the next prompt. Use one sender per target to avoid races.
Relay is user-initiated and passes a bounded untrusted report between workers.

Use `/memory note` to append a project note and `/memory --clear` to erase notes.
The .bloodharness-memory file is ordinary project data, limited to 8192 bytes.
Keep secrets out of it. Notes enter the next prompt rebuild unless context files
are disabled or the sandbox is active. Linux sandbox mode additionally drops all
capabilities and requests disabled nested user namespaces. Unsupported bubblewrap
versions fail closed. The writable project and host CLI remain outside this protection
against modification and resource exhaustion, respectively.
