# Workbench

All harness code and tests are Blood. Start in a trusted project directory.

```sh
bloodharness --tui --mode build --tools grep,glob,ls,batch,repo_map,tool_search
bloodharness --mode plan --token-budget 20000 exec "Plan the configuration migration"
bloodharness --mode verify exec "Review error paths in the migration"
```

Plan and verify expose only inspection tools and disable hooks, skills, custom commands,
MCP and plugins. Verify reviews code and evidence. Use build to run tests or change files
under the usual permission rules. Inspection modes allow host file reads. For OS isolation
see below.

## Keep requests small

The default tool list stays small. Name the new tools explicitly even with older workflows
that used `--tools all`. Compare `stats --json` with and without `--tools tool_search` against
your own MCP configuration. Stats estimate prefix size. Actual cache usage depends on
the provider and is shown by `/stats`.

* `batch` runs 1–12 enabled inspection calls in order, checking permissions and hooks
  for each. Approval prompts inside a batch are refused. The optional substring filter
  keeps matching lines. This is a declarative tool call with bounded model output.
* `repo_map` and `/map [query]` scan declarations and paths on demand with gitignore
  handling. The scan stops after 3,000 source files or 200 matches and skips files larger
  than 512 KiB. Prefix matching can miss multiline declarations and aliases.
* Successful `read` results over 512 bytes are compared with visible earlier results
  for identical arguments. Matching text is replaced in model history with a reference.
  The disk is reread and tool events still contain the output. Reread after compaction
  if the original has left the context.
* `tool_search` keeps MCP schemas and server instructions out of the initial prompt.
  Discovery still starts the configured servers. A query returns up to five schemas.
  Calling a match uses the real tool name for permissions and hooks. Active server
  processes retain state across calls. Reload with `/mcp reload`. Failed connections
  are dropped without automatically repeating a potentially mutating operation.

Example arguments for `batch`, followed by two separate calls to `tool_search` for
a hypothetical tracker server.

```json
{"calls":[{"name":"repo_map","arguments":{"query":"AgentState"}},{"name":"read","arguments":{"path":"README.md"},"contains":"MCP"}]}
```

```json
{"query":"issue"}
```

```json
{"name":"mcp__tracker__issue","arguments":{"id":42}}
```

## Terminal and workers

`--tui` uses an alternate screen with a scrolling transcript, status, shortcuts and
line input. Resize is sampled between prompts. Use `/clear` to redraw and `/quit` to exit.
Pipes and short terminals fall back to line mode.

```text
/bg 8000 Trace retries in the provider
/parallel 20000 Inspect the parser | Review the corresponding tests
/jobs
/result <id>
/cancel <id>
```

On Linux these commands start up to six independent read-only copies of the executable
via /proc/self/exe. The parallel command splits its own budget equally, rounding down.
Each worker uses a new history and the current model and provider. Avoid secrets in
prompts because they travel in process arguments. Results are displayed on collection
and usage is added to session totals. They are not automatically sent to the model.
Collect or cancel before switching sessions. Exiting stops workers and removes their
private output directories. An abrupt kill can leave directories in the data folder.

`--token-budget N` checks reported tokens and estimated input before the next main loop
request and limits requested generation where supported. It is a soft limit. Estimates,
summaries, retries, concurrent jobs, and provider accounting can cause overshoot.
The synchronous subagent tool inherits the remaining budget.

## Undo and isolation

Use `/checkpoint` before built-in edits or writes. `/rollback` checks all tracked files
for content conflicts before restoring earlier text and deleting newly created files.
Use `/checkpoint discard` to keep changes. The group lives in memory and covers up to
16 regular project-relative UTF-8 files, with a 2 MiB snapshot limit per file. Avoid
concurrent edits. Restoration is per file and an I/O failure can leave a partial undo.
Shell, MCP, hook, plugin and child changes are outside the group.

```sh
bloodharness --sandbox --permission ask
```

This Linux option exposes only bash to the model. It requires /usr/bin/bwrap, namespace
support and a merged /usr layout. The shell sees a writable project at /work, read-only
/usr, temporary /tmp, a separate network namespace and a minimal environment. Failure
to launch returns a tool error. There is no unconfined fallback. Use a disposable
checkout without secrets, sockets or sensitive mounts. The host CLI, project instructions,
interactive commands and model client remain outside. This does not limit CPU, memory
or disk usage. Production isolation needs independent review.

## Trusted plugins

Use `--plugin path/to/manifest.json` once per local bundle. The manifest requires
name and version. Optional tools, agents and hooks use the existing configuration
formats. Duplicate tool and agent names are rejected. The following bundle adds a local tool.

```json
{"name":"local-checks","version":"1","tools":{"ping":{"description":"Check command dispatch","command":["echo","pong"]}}}
```

Review every manifest and its executable dependencies. Hooks and tools can run host
commands. Bundles are explicitly loaded, with no registry, signature validation or
automatic installation. Plugins are disabled in plan, verify and sandbox modes.

## Local smoke measurements

On Linux x86-64 with Blood 0.0.22, a loopback MCP fixture exposed short descriptions
and empty object input schemas. In the same checkout, the estimated overhead from
`stats --json` changed as follows.

| Mock MCP tools | Eager | With tool_search |
|---|---:|---:|
| 1 | 911 | 931 |
| 50 | 2,147 | 931 |

The search schema has a fixed cost. Enable it for larger catalogs. These estimates
exclude subsequent search results and do not measure provider cache hits or billing.
