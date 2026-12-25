# bloodharness demo

This is the end-to-end walkthrough of bloodharness against a **local scripted mock LLM
server** — no real API keys, no network beyond loopback. The mock implements the three wire
protocols the harness speaks (OpenAI Chat Completions, Anthropic Messages, OpenAI Responses
for Codex OAuth) and answers every request deterministically:

| Request | Mock response |
|---|---|
| tools enabled, 0 tool results | short text + `read {"path":"README.md"}` |
| tools enabled, 1 tool result | short text + `write {"path":".blood/mock-demo.md", …}` |
| tools enabled, 2 tool results | short text + `bash {"command":"wc -l .blood/mock-demo.md"}` |
| tools enabled, ≥3 tool results | final text + usage (`prompt_tokens`, `completion_tokens`, cached tokens) |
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
Recorded 2026-12-25 with `run_demo.sh ./bloodharness` against the scripted mock server:

```text
# bloodharness demo transcript
# date: 2026-12-25T14:18:30Z
# binary: /home/tian-proxy/blood-harness/bloodharness
# mock: http://127.0.0.1:43541 (scripted: read README.md -> write .blood/mock-demo.md -> bash wc -l -> final text)

== 1. version and harness overhead ==
$ /home/tian-proxy/blood-harness/bloodharness --version
bloodharness 0.2.0
[exit 0]
$ /home/tian-proxy/blood-harness/bloodharness stats --json
{"overhead_tokens":859,"prompt_bytes":1159,"prompt_tokens":290,"tools_bytes":2273,"tools_tokens":569,"tool_count":5,"mcp_tools_bytes":0,"mcp_tools_tokens":0,"mcp_tool_count":0,"skills_bytes":0,"skills_tokens":0,"skill_count":0,"estimate":"chars/4"}
[exit 0]

== 2. OpenAI-compatible provider (POST /v1/chat/completions) ==
$ /home/tian-proxy/blood-harness/bloodharness --provider openai --model mock-model --base-url http://127.0.0.1:43541/v1 --yolo --no-context-files exec read README.md
I will start by reading README.md to see what this project does.
  ● read README.md
  ✓ read 1	# bloodharness demo
The README describes a pure-Blood coding-agent harness. I will save a short note.
  ● write .blood/mock-demo.md
  ✓ write Successfully wrote to .blood/mock-demo.md (111 bytes)
--- .blood/mock-demo.md
+++ .blood/mock-demo.md
@@ -0,0 +1,5 @@
+# bloodharness demo note
+
+- pure-Blood coding-agent harness
+- turn 1: read README.md
+- turn 2: wrote this note
Now I will verify the note with a shell command.
  ● bash wc -l .blood/mock-demo.md
  ✓ bash 5 .blood/mock-demo.md
Done. I read README.md, wrote a short note to .blood/mock-demo.md, and verified it with bash.
[exit 0]
$ /home/tian-proxy/blood-harness/bloodharness --provider openai --model mock-model --base-url http://127.0.0.1:43541/v1 --yolo --no-context-files exec read README.md --json
{"type":"turn_start","turn":1}
{"type":"text_delta","text":"I will start b"}
{"type":"text_delta","text":"y reading READ"}
{"type":"text_delta","text":"ME.md to see w"}
{"type":"text_delta","text":"hat this proje"}
{"type":"text_delta","text":"ct does."}
{"type":"usage","input":300,"output":46,"cache_read":512,"cache_write":0,"total":858,"context_tokens":868}
{"type":"tool_call","id":"call_mock_5","name":"read","arguments":"{\"path\":\"README.md\"}"}
{"type":"tool_result","id":"call_mock_5","name":"read","content":"1\t# bloodharness demo\n2\t\n3\tA small README fixture for the headless demo. The scripted mock LLM server asks the agent to:\n4\t\n5\t1. read this file with the `read` tool,\n6\t2. write a short note to `.blood/mock-demo.md` with the `write` tool,\n7\t3. verify the note with `wc -l .blood/mock-demo.md` through the `bash` tool,\n8\t4. answer with a final message.","is_error":false,"diff":""}
{"type":"turn_start","turn":2}
{"type":"text_delta","text":"The README des"}
{"type":"text_delta","text":"cribes a pure-"}
{"type":"text_delta","text":"Blood coding-a"}
{"type":"text_delta","text":"gent harness. "}
{"type":"text_delta","text":"I will save a "}
{"type":"text_delta","text":"short note."}
{"type":"usage","input":270,"output":52,"cache_read":900,"cache_write":0,"total":1222,"context_tokens":995}
{"type":"tool_call","id":"call_mock_6","name":"write","arguments":"{\"path\":\".blood/mock-demo.md\",\"content\":\"# bloodharness demo note\\n\\n- pure-Blood coding-agent harness\\n- turn 1: read README.md\\n- turn 2: wrote this note\\n\"}"}
{"type":"tool_result","id":"call_mock_6","name":"write","content":"Successfully wrote to .blood/mock-demo.md (111 bytes)","is_error":false,"diff":""}
{"type":"turn_start","turn":3}
{"type":"text_delta","text":"Now I will ver"}
{"type":"text_delta","text":"ify the note w"}
{"type":"text_delta","text":"ith a shell co"}
{"type":"text_delta","text":"mmand."}
{"type":"usage","input":240,"output":44,"cache_read":1000,"cache_write":0,"total":1284,"context_tokens":1090}
{"type":"tool_call","id":"call_mock_7","name":"bash","arguments":"{\"command\":\"wc -l .blood/mock-demo.md\"}"}
{"type":"tool_result","id":"call_mock_7","name":"bash","content":"5 .blood/mock-demo.md\n","is_error":false,"diff":""}
{"type":"turn_start","turn":4}
{"type":"text_delta","text":"Done. I read R"}
{"type":"text_delta","text":"EADME.md, wrot"}
{"type":"text_delta","text":"e a short note"}
{"type":"text_delta","text":" to .blood/moc"}
{"type":"text_delta","text":"k-demo.md, and"}
{"type":"text_delta","text":" verified it w"}
{"type":"text_delta","text":"ith bash."}
{"type":"usage","input":196,"output":38,"cache_read":1100,"cache_write":0,"total":1334,"context_tokens":1136}
{"type":"turn_end","stop":"stop"}
{"type":"done","stop":"stop"}
[exit 0]

== 3. Anthropic Messages provider (POST /v1/messages) ==
$ /home/tian-proxy/blood-harness/bloodharness --provider anthropic --model mock-claude --base-url http://127.0.0.1:43541 --yolo --no-context-files exec read README.md
I will start by reading README.md to see what this project does.
  ● read README.md
  ✓ read 1	# bloodharness demo
The README describes a pure-Blood coding-agent harness. I will save a short note.
  ● write .blood/mock-demo.md
  ✓ write Successfully wrote to .blood/mock-demo.md (111 bytes)
Now I will verify the note with a shell command.
  ● bash wc -l .blood/mock-demo.md
  ✓ bash 5 .blood/mock-demo.md
Done. I read README.md, wrote a short note to .blood/mock-demo.md, and verified it with bash.
[exit 0]

== 4. OpenAI Codex provider via OAuth credential (POST /responses) ==
$ /home/tian-proxy/blood-harness/bloodharness --provider openai-codex --model gpt-5.3-codex --base-url http://127.0.0.1:43541 --yolo --no-context-files exec read README.md
I will start by reading README.md to see what this project does.
  ● read README.md
  ✓ read 1	# bloodharness demo
The README describes a pure-Blood coding-agent harness. I will save a short note.
  ● write .blood/mock-demo.md
  ✓ write Successfully wrote to .blood/mock-demo.md (111 bytes)
Now I will verify the note with a shell command.
  ● bash wc -l .blood/mock-demo.md
  ✓ bash 5 .blood/mock-demo.md
Done. I read README.md, wrote a short note to .blood/mock-demo.md, and verified it with bash.
[exit 0]

== 5. -p/--print: final text only ==
$ /home/tian-proxy/blood-harness/bloodharness --provider openai --model mock-model --base-url http://127.0.0.1:43541/v1 --yolo --no-context-files -p hello
  ● read README.md
  ✓ read 1	# bloodharness demo
  ● write .blood/mock-demo.md
  ✓ write Successfully wrote to .blood/mock-demo.md (111 bytes)
  ● bash wc -l .blood/mock-demo.md
  ✓ bash 5 .blood/mock-demo.md
Done. I read README.md, wrote a short note to .blood/mock-demo.md, and verified it with bash.
[exit 0]

== 6. interactive REPL over stdin (turn, /context, /compact, /quit) ==
$ /home/tian-proxy/blood-harness/bloodharness --provider openai --model mock-model --base-url http://127.0.0.1:43541/v1 --yolo --no-context-files --theme plain --session demo-interactive < repl-input.txt
   ▄█▄█▄   ██   ██       bloodharness  v0.2.0
    ▀█▀  ███████████     Caphar the capybara · arterial coding agent
         ████  ██  █     
  ████████████████████▄  type /help for commands, /quit to exit
███████████████████████  
▀▀████████████████████▀  
  ██████████████▄▄       
  ████████████████       
   ██  ██  ██  ██        
   ██  ██  ██  ██        

  model:   mock-model (openai)
  cwd:     /tmp/bloodharness-demo-TwUrjc
  session: demo-interactive
> I will start by reading README.md to see what this project does.
  ● read README.md
  ✓ read 1	# bloodharness demo
The README describes a pure-Blood coding-agent harness. I will save a short note.
  ● write .blood/mock-demo.md
  ✓ write Successfully wrote to .blood/mock-demo.md (111 bytes)
Now I will verify the note with a shell command.
  ● bash wc -l .blood/mock-demo.md
  ✓ bash 5 .blood/mock-demo.md
Done. I read README.md, wrote a short note to .blood/mock-demo.md, and verified it with bash.
in 196 · out 38 · cache 1100 · ctx █░░░░░░░░░░░░░░░░░░░ 0% 1,136/128,000 · 3 tools
> context: 1164 / 128000 tokens (0%) · 8 messages · session demo-interactive
> error: nothing to compact
> [exit 0]

== 7. measurements ==
$ python3 measure_startup.py /home/tian-proxy/blood-harness/bloodharness
startup_ms median=1.17 min=1.15 max=1.22 runs=5 binary_bytes=5063088 binary_kb=4944 version='bloodharness 0.2.0'
goal<=50ms OK
[exit 0]
$ bash measure_rss.sh /home/tian-proxy/blood-harness/bloodharness
I will start by reading README.md to see what this project does.
  ● read README.md
  ✓ read 1	# bloodharness demo
The README describes a pure-Blood coding-agent harness. I will save a short note.
  ● write .blood/mock-demo.md
  ✓ write Successfully wrote to .blood/mock-demo.md (111 bytes)
--- .blood/mock-demo.md
+++ .blood/mock-demo.md
@@ -0,0 +1,5 @@
+# bloodharness demo note
+
+- pure-Blood coding-agent harness
+- turn 1: read README.md
+- turn 2: wrote this note
Now I will verify the note with a shell command.
  ● bash wc -l .blood/mock-demo.md
  ✓ bash 5 .blood/mock-demo.md
Done. I read README.md, wrote a short note to .blood/mock-demo.md, and verified it with bash.
exit=0 peak_rss_mb=6.0
[exit 0]

== 8. mock server log ==
24 requests logged in /tmp/bloodharness-demo-TwUrjc/requests.jsonl
#1 POST /v1/chat/completions provider=openai step=0 tool=read text='I will start by reading README.md to see what th'
#2 POST /v1/chat/completions provider=openai step=1 tool=write text='The README describes a pure-Blood coding-agent h'
#3 POST /v1/chat/completions provider=openai step=2 tool=bash text='Now I will verify the note with a shell command.'
#4 POST /v1/chat/completions provider=openai step=3 tool=None text='Done. I read README.md, wrote a short note to .b'
#5 POST /v1/chat/completions provider=openai step=0 tool=read text='I will start by reading README.md to see what th'
#6 POST /v1/chat/completions provider=openai step=1 tool=write text='The README describes a pure-Blood coding-agent h'
#7 POST /v1/chat/completions provider=openai step=2 tool=bash text='Now I will verify the note with a shell command.'
#8 POST /v1/chat/completions provider=openai step=3 tool=None text='Done. I read README.md, wrote a short note to .b'
#9 POST /v1/messages provider=anthropic step=0 tool=read text='I will start by reading README.md to see what th'
#10 POST /v1/messages provider=anthropic step=1 tool=write text='The README describes a pure-Blood coding-agent h'
#11 POST /v1/messages provider=anthropic step=2 tool=bash text='Now I will verify the note with a shell command.'
#12 POST /v1/messages provider=anthropic step=3 tool=None text='Done. I read README.md, wrote a short note to .b'
#13 POST /responses provider=codex step=0 tool=read text='I will start by reading README.md to see what th'
#14 POST /responses provider=codex step=1 tool=write text='The README describes a pure-Blood coding-agent h'
#15 POST /responses provider=codex step=2 tool=bash text='Now I will verify the note with a shell command.'
#16 POST /responses provider=codex step=3 tool=None text='Done. I read README.md, wrote a short note to .b'
#17 POST /v1/chat/completions provider=openai step=0 tool=read text='I will start by reading README.md to see what th'
#18 POST /v1/chat/completions provider=openai step=1 tool=write text='The README describes a pure-Blood coding-agent h'
#19 POST /v1/chat/completions provider=openai step=2 tool=bash text='Now I will verify the note with a shell command.'
#20 POST /v1/chat/completions provider=openai step=3 tool=None text='Done. I read README.md, wrote a short note to .b'
#21 POST /v1/chat/completions provider=openai step=0 tool=read text='I will start by reading README.md to see what th'
#22 POST /v1/chat/completions provider=openai step=1 tool=write text='The README describes a pure-Blood coding-agent h'
#23 POST /v1/chat/completions provider=openai step=2 tool=bash text='Now I will verify the note with a shell command.'
#24 POST /v1/chat/completions provider=openai step=3 tool=None text='Done. I read README.md, wrote a short note to .b'

# demo complete
```

<!-- DEMO-TRANSCRIPT-END -->

## v0.2 feature walkthrough

The transcript above exercises the v0.1 core (three providers, `exec --json`, `-p`, REPL,
measurements). The v0.2 surfaces are exercised against the same scripted mock LLM plus a
small mock MCP stdio server (kept outside this repository, like `mock_llm.py`). The sandbox
config used below:

```json
{
  "mcp": {
    "servers": {
      "mock": {
        "command": ["python3", "/path/to/mock_mcp_server.py"],
        "env": { "MOCK_MCP_TOKEN": "{env:TEST_TOKEN}" }
      }
    }
  },
  "hooks": {
    "before_tool": [{ "match": "bash", "command": "echo 'bash blocked by hook' >&2; exit 2" }],
    "after_tool": [{ "match": "deploy", "command": "echo 'hook annotated'" }],
    "on_start": [{ "command": "echo started > on_start.txt" }]
  },
  "tools": {
    "deploy": {
      "description": "Deploy the app",
      "parameters": {
        "type": "object",
        "properties": { "env": { "type": "string" } },
        "required": ["env"]
      },
      "command": ["bash", "-c", "printf 'deployed:%s' \"$(cat)\""]
    }
  },
  "agents": {
    "reviewer": {
      "description": "Reviews code",
      "mode": "subagent",
      "model": "gpt-4o",
      "permissions": { "allow": ["read", "grep"], "deny": ["bash"] },
      "steps": 8,
      "prompt": "You review code carefully."
    }
  }
}
```

Plus a skill at `$XDG_CONFIG_HOME/bloodharness/skills/release/SKILL.md`, a custom command at
`$XDG_CONFIG_HOME/bloodharness/commands/deploy.md` (`Deploy the app to $ARGUMENTS now.`), and
a markdown agent `explorer.md`. `TEST_TOKEN=secret-token` satisfies the MCP `{env:...}`
substitution.

### Skills, custom commands and agents

```text
$ ./bloodharness skill list
  release  Release  Cut a release with checks and notes
$ ./bloodharness agent list
  explore  subagent  Read-only exploration subagent for searching and reading code.  [built-in]
  explorer  subagent  Explores the repo
  general  subagent  General-purpose subagent with all tools for multi-step tasks.  [built-in]
  reviewer  subagent  Reviews code  model=gpt-4o
$ printf '/skills\n/skills release\n/help\n/agents\n/agents reviewer\n/mcp\n/quit\n' | \
    ./bloodharness --provider openai --model mock-model --base-url http://127.0.0.1:8765/v1 \
    --yolo --no-context-files --theme plain --session demo-repl
...
> skills (1):
  release  Release  Cut a release with checks and notes
> loaded skill release (will be included in the next prompt)
> commands:
  ...
  /skills [id]             list skills or load a skill into the next prompt
  /mcp [reload]            list MCP servers or reload them
  /agents [name]           list agents or show one agent's details
  /init                    analyze the repo and write AGENTS.md
  /review                  review the current git diff
  /quit, /exit             exit

custom commands:
  /deploy  Deploy the app
> agents (4):
  explore  subagent  Read-only exploration subagent for searching and reading code.  [built-in]
  explorer  subagent  Explores the repo
  general  subagent  General-purpose subagent with all tools for multi-step tasks.  [built-in]
  reviewer  subagent  Reviews code  model=gpt-4o
> agent: reviewer
mode: subagent
description: Reviews code
model: gpt-4o
steps: 8
allow: read, grep
deny: bash
system prompt:
You review code carefully.
> mcp servers (1):
  mock  ok  2 tools
```

### MCP

```text
$ ./bloodharness mcp list
mock  ok  2 tools
$ ./bloodharness mcp test mock
server: mock
protocol: 2025-06-18
instructions: Mock MCP server: use echo to repeat text and add to sum two integers.
tools (2):
  - mcp__mock__echo  Echo text back with an echo: prefix.
  - mcp__mock__add  Add two integers.
```

With the mock LLM scripted to call `deploy` then `mcp__mock__echo`, `exec --json` shows the
custom tool and the MCP tool in the same loop:

```json
{"type":"tool_call","id":"call_mock_1","name":"deploy","arguments":"{\"env\":\"prod\"}"}
{"type":"tool_result","id":"call_mock_1","name":"deploy","content":"deployed:{\"env\":\"prod\"}\nhook annotated","is_error":false,"diff":""}
{"type":"tool_call","id":"call_mock_2","name":"mcp__mock__echo","arguments":"{\"text\":\"hello mcp\"}"}
{"type":"tool_result","id":"call_mock_2","name":"mcp__mock__echo","content":"echo: hello mcp","is_error":false,"diff":""}
```

### Hooks and custom tools

The same run shows `on_start` writing `on_start.txt` (`started`), the `after_tool` hook
appending `hook annotated` to the `deploy` result, and the `before_tool` hook blocking `bash`:

```json
{"type":"tool_call","id":"call_mock_7","name":"bash","arguments":"{\"command\":\"echo hi\"}"}
{"type":"tool_result","id":"call_mock_7","name":"bash","content":"bash blocked by hook","is_error":true,"diff":""}
```

### Subagents

With the mock scripted so the parent delegates to the built-in `explore` agent, the child
runs its own turns (its `subagent` call is refused by the depth limit and `bash` is not in
its tool set), then the parent continues:

```json
{"type":"tool_call","id":"call_mock_1","name":"subagent","arguments":"{\"agent\":\"explore\",\"description\":\"inspect readme\",\"prompt\":\"Read README.md and report what this project is.\"}"}
{"type":"tool_result","id":"call_mock_1","name":"subagent","content":"Done. Delegated, read, and verified.\n\n[subagent explore: 4 turns, 1230 in / 108 out / 3938 total tokens]","is_error":false,"diff":""}
```

`/tasks` lists the delegated task after the turn:

```text
> tasks (1):
  1. explore  inspect readme  ✓ Done. Delegated, read, and verified.
```

### Session picker, undo/redo, stats and diff

```text
$ printf 'go\n/sessions\n/undo\n/redo\n/stats\n/tasks\n/diff\n/btw what is this?\n/quit\n' | \
    ./bloodharness --provider openai --model mock-model --base-url http://127.0.0.1:8765/v1 \
    --yolo --no-context-files --theme plain --session demo-repl
...
>   1. demo-repl  2026-12-25T14:18:01.635379388Z  8 messages  /tmp/bh-v02-demo/work  go
  2. 20261225-141757-450f57  2026-12-25T14:17:57.339113464Z  6 messages  /tmp/bh-v02-demo/work  go
...
> undone 8 messages (user: "go")
> redone 8 messages
> session: demo-repl
model: mock-model (openai)
turns: 1
tokens: in 1230 · out 108 · cache read 2600 · cache write 0
context: 1,400/128,000 tokens (1%) · 8 messages
overhead: 1294 tokens (prompt 443 · tools 666 · skills 76 · mcp 109)
> tasks (1):
  1. explore  inspect readme  ✓ Done. Delegated, read, and verified.
> not a git repository: /tmp/bh-v02-demo/work
> Hello! This is a scripted mock reply from the bloodharness mock server.
```

`session list` and `session export` expose the same data from the CLI:

```text
$ ./bloodharness session list
  1. demo-repl  2026-12-25T14:18:01.635881269Z  8 messages  /tmp/bh-v02-demo/work  go
...
$ ./bloodharness session export demo-repl | head -2
{"type":"session","version":1,"id":"demo-repl","timestamp":"2026-12-25T14:18:01.569500473Z","cwd":"/tmp/bh-v02-demo/work","provider":"openai","model":"mock-model"}
{"type":"message","id":"95064175","timestamp":"2026-12-25T14:18:01.623648228Z","message":{"role":"user","content":[{"text":{"text":"go"}}]}}
```

In a git repository, `exec review` runs the review prompt headlessly and `/diff` prints the
working-tree diff:

```text
$ ./bloodharness ... exec review
...
$ printf '/diff\n/quit\n' | ./bloodharness ... --theme plain
> diff --git a/note.txt b/note.txt
index 2d00bd5..e5c5c55 100644
--- a/note.txt
+++ b/note.txt
@@ -1 +1,2 @@
 line one
+line two
```

Non-interactive `--resume` without an id prints the picker list to stderr and exits 1:

```text
$ ./bloodharness --resume -p hi
  1. 20261225-141806-8dbf4b  2026-12-25T14:18:06.114989303Z  0 messages  /tmp/bh-v02-demo/gitrepo  (no prompt)
error: session picker requires an interactive terminal; pass --resume <id> (use --all to list other folders)
```

Note: the exact `overhead` split in `/stats` depends on the configured skill description and
cwd path length; the canonical `stats --json` numbers are in the transcript above.

## What to look for

- **Three providers, one flow.** Each of the three provider runs reads `README.md`, writes
  `.blood/mock-demo.md`, verifies it with `bash` (`wc -l .blood/mock-demo.md`) and ends with
  `Done. I read README.md …`. The mock logs one request per model turn: four per provider run
  (read → write → bash → final text).
- **`exec --json`** emits `turn_start`, `text_delta`, `tool_call`, `tool_result`, `usage`,
  `turn_end` and `done` — one JSON object per line, diagnostics on stderr.
- **`-p`** prints only the final assistant text on stdout (tool lines go to stderr).
- **The interactive REPL** shows the blood-red banner, streams the turn, then `/context`
  (token usage) and `/compact` (nothing to compact in a short session, or the compaction
  confirmation) before `/quit` exits 0.
- **Footprint measurements** — the transcript ends with `stats --json` (overhead 859 tokens
  default: 290 prompt + 569 tools, 5 tools including `subagent`), the median `--version`
  startup (a few ms), and the peak RSS of a headless `exec` run (~6 MB).
