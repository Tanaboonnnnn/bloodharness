# bloodharness demo

This is the end-to-end walkthrough of bloodharness against a **local scripted mock LLM
server** — no real API keys, no network beyond loopback. The mock implements the three wire
protocols the harness speaks (OpenAI Chat Completions, Anthropic Messages, OpenAI Responses
for Codex OAuth) and answers every request deterministically:

| Request | Mock response |
|---|---|
| tools enabled, 0 tool results | short text + `read {"path":"README.md"}` |
| tools enabled, 1 tool result | short text + `write {"path":".blood/mock-demo.md", …}` |
| tools enabled, ≥2 tool results | final text + usage (`prompt_tokens`, `completion_tokens`, cached tokens) |
| no tools (`-p`, compaction summary) | one direct text reply |

The demo runs in a throw-away sandbox with its own README fixture, `XDG_CONFIG_HOME` and
`XDG_DATA_HOME`, so the repository and your real sessions/credentials are never touched. The
mock is stopped when the run ends.

## Reproduce

```sh
source ./env.sh
blood check && blood test
blood build bloodharness.main -o ./bloodharness
```

Then, from the directory that holds the mock server script (kept outside this repository):

```sh
python3 mock_llm.py --port 8765 --log /tmp/mock-requests.jsonl &   # kill it when done
export OPENAI_API_KEY=mock-openai-key ANTHROPIC_API_KEY=mock-anthropic-key
./bloodharness --version
./bloodharness stats --json
./bloodharness --provider openai --model mock-model --base-url http://127.0.0.1:8765/v1 \
  --yolo --no-context-files exec "read README.md"
./bloodharness --provider openai --model mock-model --base-url http://127.0.0.1:8765/v1 \
  --yolo --no-context-files exec "read README.md" --json
./bloodharness --provider anthropic --model mock-claude --base-url http://127.0.0.1:8765 \
  --yolo --no-context-files exec "read README.md"
./bloodharness --provider openai-codex --model gpt-5.3-codex --base-url http://127.0.0.1:8765 \
  --yolo --no-context-files exec "read README.md"      # needs a seeded auth.json (below)
printf 'read the project\n/context\n/compact\n/quit\n' | \
  ./bloodharness --provider openai --model mock-model --base-url http://127.0.0.1:8765/v1 \
  --yolo --no-context-files --theme plain --session demo-interactive
```

The Codex run reads a stored OAuth credential from `$XDG_CONFIG_HOME/bloodharness/auth.json`
with `expires` more than five minutes ahead so no refresh hits `auth.openai.com`:

```json
{"openai-codex": {"type": "oauth", "access": "mock-access", "refresh": "mock-refresh",
  "expires": 9999999999999, "accountId": "acct_mock_caphar",
  "clientId": "app_EMoamEEZ73f0CkXaXp7hrann"}}
```

## Transcript

<!-- DEMO-TRANSCRIPT-START -->
**Pending.** Paste the recorded transcript of the demo run here. The S6 handoff includes a
`run_demo.sh` driver that produces exactly this sequence (version, `stats --json`, OpenAI
`exec`, `exec --json`, Anthropic, Codex, `-p`, interactive REPL, startup/RSS measurements,
and the mock request log summary):

```sh
./run_demo.sh /path/to/bloodharness > demo-transcript.txt 2>&1
```

Replace this block with the contents of `demo-transcript.txt` after the integration build
passes. If a step fails, paste the failure here instead and note what was fixed.
<!-- DEMO-TRANSCRIPT-END -->

## What to look for

- **Three providers, one flow.** Each of the three provider runs reads `README.md`, writes
  `.blood/mock-demo.md` and ends with `Done. I read README.md …`. The mock logs one request
  per model turn: three per provider run (tools → tool result → tool result).
- **`exec --json`** emits `turn_start`, `text_delta`, `tool_call`, `tool_result`, `usage`,
  `turn_end` and `done` — one JSON object per line, diagnostics on stderr.
- **`-p`** prints only the final assistant text (no streaming, no tool lines).
- **The interactive REPL** shows the blood-red banner, streams the turn, then `/context`
  (token usage) and `/compact` (nothing to compact in a short session, or the compaction
  confirmation) before `/quit` exits 0.
- **Footprint measurements** — the transcript ends with `stats --json` (overhead 644 tokens
  default / 1,066 with all tools), the median `--version` startup (~2 ms), and the peak RSS of
  a headless `exec` run (~5.5 MB).
