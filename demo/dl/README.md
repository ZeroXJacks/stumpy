# Ara

An AI agent for your terminal, in Rust. One binary, any provider, and a
permission check plus an audit record in front of every action the agent takes.

Status: 0.5.0. Everything described below works and is tested. What is not
there is named in "What is not built" rather than left for you to discover.

## Landing a change

Nothing lands on `main` from a tree that has not been built. One script decides
what that means: `scripts/check.sh` builds the crate and runs the whole suite -
the binary's own tests and every integration suite under `tests/` - under a
clock, so a hang fails with the name of the test that stopped instead of never
reporting.

CI does not do this, and an earlier version of this file said it did. This
organisation has used up its included GitHub Actions compute for the month
($12 on the Free plan: $17.23 of Linux, Windows and macOS minutes by 14
December) and has no payment method on file, so every run is refused before it
starts: the job ends in about seven seconds with zero steps and no logs,
annotated "The job was not started because recent account payments have failed
or your spending limit needs to be increased" (run 50908180091 on 2e8d231).
212 runs have failed that way since 14 December 12:27 UTC, 154 of them in one
evening. The workflows are kept because they are correct and run again when the
allowance resets or the repository is made public - standard runners in a public
repository are free - but they prove nothing today, and `main` has no
server-side gate.

What protects `main` today:

- `scripts/check.sh` - the single definition of green. The hook calls it, and
  `scripts/land.sh` calls it.
- `.githooks/pre-push` - refuses a push that updates `main` (or `master`) from a
  tree this machine has not built: the commit being pushed has to be the one
  checked out, with no uncommitted changes to tracked files, and
  `scripts/check.sh` has to pass on it first. It refuses to delete `main` too.
- `scripts/setup-hooks.sh` - a fresh clone runs this once. It sets
  `core.hooksPath` to `.githooks`, because hooks are not carried by a clone.
- `scripts/land.sh` - runs the check, then pushes `HEAD` to `main`. Use it
  instead of `git push origin main`; it guards the push even where git hooks are
  switched off.

What does not protect `main`: `git push --no-verify` skips the hook, and a clone
that never ran `scripts/setup-hooks.sh` has no hook at all. A sandbox that
exports `GIT_CONFIG_PARAMETERS` with `core.hooksPath=/dev/null` switches hooks
off for every git command it runs; `scripts/setup-hooks.sh` says so when it sees
that, and `scripts/land.sh` still works there because it does not depend on a
hook. The only real server-side gate would be branch protection with a required
check, which needs a runner that stays up: a self-hosted runner spends no
Actions minutes, but there is no machine here that is always on. So the guard is
a script and a hook and a habit, not a gate - and it is worth knowing which of
those you have.

### Getting the token to git

The repository is private, and a token pasted into a remote URL is a token in
`.git/config`, in the shell history, and in every transcript or log that shows
either. So the token never goes in a URL and never in a command line. It comes
from the vault, into a file, and git asks for it:

```sh
tools vault write-file \
  --name "GitHub token for ara-ai-dev repository creation and push" \
  --key password --return-channel none
export ARA_GIT_TOKEN_FILE=/home/sandbox/.vault/<item>-<suffix>/password
GIT_ASKPASS=scripts/git-askpass.sh GIT_TERMINAL_PROMPT=0 \
  git clone https://github.com/ara-ai-dev/ara.git
```

`scripts/git-askpass.sh` holds no secret: it prints `x-access-token` for the
username and the contents of `ARA_GIT_TOKEN_FILE` for the password. The same two
variables carry a push: `GIT_ASKPASS=scripts/git-askpass.sh scripts/land.sh`.
A URL with a token in it is the thing this replaces, not a shortcut to it.

## Binaries

<!-- bin-table:start -->
| asset | target | sha256 |
| --- | --- | --- |
| `ara-v0.4.1-linux-x86_64.tar.gz` | x86_64-unknown-linux-gnu | `7e2379ac88f244cb5c1136d6cd3ed136fc36567572e4cd67b97cb856ca9017b4` |
| `ara-v0.4.1-windows-x86_64.zip` | x86_64-pc-windows-gnu | `9d4f9da6ebffc5fc6ba55ce610ea3dd71bf7f23b1bc1fd286f870dcda0474023` |
| `ara-v0.4.1-android-arm64.apk` | aarch64-linux-android | `67b80d3d81ed227fdc6d3a2ac0e251944cde424d2549b5ad469e38a62c6b4cc3` |
<!-- bin-table:end -->

Download from the project's page, https://ara-ai-dev.github.io/ara-site/, which serves
`dl/ara-v0.4.1-linux-x86_64.tar.gz`, `dl/ara-v0.4.1-windows-x86_64.zip` and
`dl/ara-v0.4.1-android-arm64.apk` beside their
`.sha256` files. There is no GitHub Releases page: GitHub Actions on the project's
organisation cannot start a runner (the month's included compute is used up and there
is no payment method on file), so every release is built and published by hand and
this site is where the files live. The binaries are not in the tree, they are
build output, and the table above is generated from `SHA256SUMS`, which is the single
source of truth: a test fails if the two disagree.

The Linux binary was built and run here. The Windows binary was cross-compiled here, its
icon resource was checked by reading the resource directory of the shipped exe, and the
version string (`ara 0.4.1`) is inside the binary; there is no VERSION
resource in it. It has **never been executed**, on Windows or under Wine. See "Windows"
below for what that leaves unproven.

## Install

```sh
cargo build --release        # or: cargo install --path .
./target/release/ara
```

No runtime dependencies beyond a C toolchain for the build.

From a release tarball, which also puts the icon and the menu entry where a
desktop reads them:

```sh
mkdir ara && tar xzf ara-vX.Y.Z-linux-x86_64.tar.gz -C ara && cd ara
./install.sh                 # ~/.local; PREFIX=/usr/local ./install.sh for a system prefix
```

`ara` then appears in the application menu and runs `ara ui`, which opens the
window in your browser. The macOS bundle is built from source on a Mac with
`packaging/macos/build-app.sh`; there is no Mac download. What each platform
gets, and what is verified, is in `docs/packaging.md`.

## First run, under two minutes

```sh
ara
```

With no config it walks you through one screen of setup: pick a provider, paste
a key, done. It then checks the connection and tells you if the model name you
picked is not in the list the provider returns. After that, `ara` opens a
conversation.

One-shot instead of interactive:

```sh
ara "what is in this directory and what does it build?"
```

## Providers: none is bundled, none is required

`kind = "openai"` speaks the OpenAI chat-completions protocol, which is what
OpenAI, OpenRouter, Groq, DeepSeek, Together, Fireworks, vLLM, Ollama and
LM Studio all serve. `kind = "anthropic"` speaks the Messages API. Switching is
a config change, not a code change:

```sh
ara model use openrouter --model openai/gpt-4o-mini
```

or `/model anthropic` inside a conversation. `ara model` lists what you have.

Your key is read from the environment variable the profile names, or from
`~/.config/ara/credentials.toml` (mode 600). It is never logged.

## Permissions

Every tool call is classified and checked against `~/.config/ara/policy.toml`
before it runs. The classes are `read` (`read_file`, `list_dir`), `search`
(`grep`, `glob`), `web` (`web_search`, `web_fetch`, `deep_research`), `write`
(`write_file`, `edit_file`), `exec` (`shell`), `agent` (`spawn_agent`), `memory`
(`remember`), `scan` (`jx_scan`, `http_send`), `mcp`, `plugin`, and the security
workbench's own `security_admin`, `security_import`, `security_review` and
`security_read`. A class you have not set defaults to asking, except `read` and
`search`, which are allowed:

```toml
[defaults]
read = "allow"
search = "allow"
write = "ask"
exec = "ask"

[[rules]]
tool = "shell"
pattern = "cargo *"
decision = "allow"
```

`search` is `grep` and `glob`: allowed inside the working directory and denied
outside it, whatever the file says, unless a rule allows that path by name.

First matching rule wins. "ask" means the agent stops and shows you the exact
command or path; you answer once, always for that tool, or no, in the words of
the interface language, and the numbered keys `1`, `2`, `3` always work. Every
answer goes through one approval slot, so the question and the answer are
written to the audit log whatever surface asked them: the page, the terminal,
the TUI, an add-on install, a scan, or the workbench. "always" is a rule saved
to the policy file, not a session flag: it survives a restart and you can see
and revoke it. A refusal ends the turn; the model does not get to try again.
`--yes` auto-approves everything the policy would ask about, and still logs
each one. With no terminal to ask on, an "ask" is a denial.

`ara policy` prints what is in effect. `ara tools` prints the tools, their
class, and the default for that class.

## Audit log

Every decision and result is appended to `~/.local/share/ara/audit.jsonl`
before the tool runs: sequence number, timestamp, session, tool, target,
what the policy said, what you answered, whether it ran. Each record carries the
SHA-256 hash of the previous one, so a deleted or edited line is detectable:

```sh
ara audit --tail 20
ara audit --verify     # chain intact / line N was edited
```

## Undo

Before `write_file` or `edit_file` runs, the bytes it is about to replace are
kept, and the audit record for that call carries the snapshot id, so the log goes
from "this call changed this file" to "here is what it was":

```sh
ara undo               # the last call that changed a file, after showing the diff
ara undo --list        # the recent changes, and which can still be undone
ara undo s_1a2b3c4d    # one change, by the id from the record
```

The approval card says which of the two it is, before you answer: a write can be
undone, a `shell` command, an MCP tool or a plugin cannot, and the card says so in
that case instead of leaving you to find out from the docs.

Undo is a change like any other: it shows the diff, goes through the same policy
and the same approval slot, and is recorded. It **refuses** when the file has
changed since the snapshot, because overwriting a newer edit is the one thing it
must never do. Undoing a creation removes the file. In the web UI the activity
row for such a call carries a revert control that asks the same way.

The store is content-addressed, under `~/.local/share/ara/snapshots`, and
capped: `[snapshots] max_bytes` (256 MiB by default, `ara config set
snapshots.max_bytes 104857600`), oldest pruned first, newest always kept. A real
run of 15 edits across five 4 KB files cost 83 KiB. Only Ara's own file tools are
covered: a `shell` command can change any file it likes and there is nothing
honest to snapshot. Details and measurements: `docs/snapshots.md`.

## Tools

| tool | class | what it does |
| --- | --- | --- |
| `read_file` | read | read a UTF-8 text file, paged with offset/limit, capped at 200 KB |
| `list_dir` | read | list a directory with types and sizes |
| `grep` | search | regex search across the working directory: `.gitignore` respected, binary files skipped and counted, capped with a marker |
| `glob` | search | list the files whose path matches a glob (`**/*.rs`), same ignore rules, same cap |
| `write_file` | write | write a whole UTF-8 file, creating parent directories |
| `edit_file` | write | replace one exact block; the diff is shown before it applies |
| `spawn_agent` | agent | hand a task to a sub-agent: a role, its own context, its own record, foreground or background |
| `agent_status` | agent | what each sub-agent is doing: state, revision, its own last tool call, the question it waits on |
| `wait_agents` | agent | wait for sub-agent runs and collect their answers |
| `stop_agent` | agent | ask a run to stop at its next boundary; what it already did stays recorded |
| `edit_agent` | agent | change a sub-agent's instructions as a new revision, for the next run or the one in flight |
| `web_search` | web | search the open web: rank, title, URL and excerpt, in the backend's order |
| `web_fetch` | web | read one public http(s) page as text, with a guard against local addresses |
| `deep_research` | web | research a question across pages and answer it with a checked quote on every claim |
| `remember` | memory | write a fact to the agent's editable memory page |
| `jx_scan` | scan | one read-only, scope-gated scan of a target, with replayable evidence |
| `http_send` | scan | one request through the workbench's scope engine, with both hashes recorded |
| `shell` | exec | `sh -c`, own process group, timeout kills the tree, output capped |
| `propose_plan` | plan | offer a numbered plan for the turn; approving it runs nothing by itself |
| `hunt_*` | scan | the ten tools of the security hunter: start, map, auth, send, test, plan, step, note, state, report |

Binary files are refused rather than garbled. Shell output includes the exit
code. A timeout kills the process group, not just the shell wrapper.

`grep` and `glob` are their own class (`search`), separate from `read`, so you
can allow repository search while file reads stay off, or the other way round.
Both are read-only, both stop at the edge of the working directory, neither
follows a symlink out of the tree, and a capped result set ends with a
`[truncated: ...]` line instead of a shorter answer that looks complete.

## Web search and fetch

An agent that cannot look anything up can only talk about its training data.
`web_search` and `web_fetch` are the two tools that reach the open web, and they
are the only built-in tools that bring outside text into a conversation.

Both are in their own policy class, `web`, which asks by default:

```toml
[defaults]
web = "ask"     # ask   - the normal setting: a request leaves the machine
                # allow - run without asking
                # deny  - refuse without asking; both tools then refuse, still
                #         through the gate, and a refusal still ends the turn
```

A rule can narrow it to one host, and the first matching rule wins:

```toml
[[rules]]
tool = "web_fetch"
pattern = "https://docs.rs/*"
decision = "allow"
```

Every call goes through the same approval slot as every other tool: the terminal
prompt, the web page, the TUI, the same `tool_decision` and `tool_result` records
in the hash-chained audit log, and a refusal ends the turn like any other.

**Search.** The default backend needs no key and returns real results today: it
reads Bing's own RSS rendering of a results page (`format=rss`), which is plain
XML with the destination URLs in it rather than tracking wrappers. Microsoft's
terms for that feed allow rendering the results in an RSS reader for personal,
non-commercial use, which is narrower than a search API sells; if you ship Ara
commercially, point it at a keyed backend:

```toml
[web]
search_backend = "brave"          # bing (default, no key), brave, tavily, searxng
max_results = 8                   # 1-20
# searxng_url = "https://searx.example.com"   # for search_backend = "searxng"
```

Keys live in the secrets file, never in the config, never in the repository:
`ara config secret set web:brave` (or `web:tavily`), or the environment variable
`BRAVE_SEARCH_API_KEY` / `TAVILY_API_KEY`. A backend that needs a key and has
none refuses with a message saying where the key goes, instead of quietly
answering from a different engine. `searxng` uses an instance you run yourself
and needs no key.

**Fetch.** `web_fetch` reads one page and returns its text with the title, the
status and the final URL. It refuses, in words, when the destination is not the
public web:

- any scheme other than `http` and `https` (`file:`, `ftp:`, `data:` ...);
- loopback (`127.0.0.0/8`, `::1`), private ranges (10/8, 172.16/12, 192.168/16,
  `fc00::/7`), link-local (169.254/16, which is where the cloud metadata service
  sits, and `fe80::/10`), carrier-grade NAT, multicast, reserved and
  documentation ranges, and IPv4-mapped spellings of any of them;
- the names that mean this machine or this network: `localhost`, `*.localhost`,
  `*.local`, `*.internal`, the cloud metadata names;
- a URL with a username or password in it;
- **every one of the above again on every redirect hop**, and the hop is refused
  before it is contacted;
- a name that *resolves* to one of those addresses: the check is inside the
  resolver, so the address that was checked is the address connected to, and a
  public name cannot be re-pointed at 127.0.0.1 between the check and the
  connection.

**Research.** `deep_research` runs a bounded pass over the same two tools: plan a
few queries, search, read the pages that look right, follow what they raise, and
answer with a citation on every claim. Each claim carries a verbatim quote that
is checked, in code, against the text of the page that was read and hashed; a
claim with no quote, a quote under six words or forty characters, or a quote that
is not on the page is refused by name and listed under the answer instead of
being printed as a finding. A pass that read no page is an error, not an answer.

It reads robots.txt before the first page on an origin, obeys `Disallow` per
path (longest match wins, `Allow` beats `Disallow` at a tie, `*` and `$` work),
never downloads a page it is not allowed to read, and keeps one second between
page reads on the same host. The budget is spent by the loop, not by the model:
`research_searches`, `research_pages`, `depth` (1-3) and `research_seconds`. A
pass that stops with a question still open says so.

The body is capped (2 MB by default) and the text handed to the model is capped
separately (40 000 characters), each with its own marker saying which cap was
hit, because "the page was bigger than we read" and "the page was read and cut
for the conversation" are different facts. A non-text body is refused rather
than garbled. Timeouts and the redirect count are configurable:

```toml
[web]
fetch_max_bytes = 2000000
fetch_timeout_secs = 15
fetch_max_redirects = 5
```

**The text is data.** Everything the two tools return is labelled `UNTRUSTED WEB
CONTENT` in the tool result, and the system prompt says the same thing: a page
that tells the agent to ignore its rules, run a command, reveal a key or contact
someone is a page saying something, not the user asking. There is a test for
exactly that (`a_page_that_tells_the_agent_what_to_do_comes_back_as_data`), and
another for a search excerpt doing it.

## MCP servers

Ara speaks MCP over stdio. Add a server to the config and its tools appear in
the model's tool list as `mcp__<server>__<tool>`, in the `mcp` policy class
(default: ask):

```toml
[mcp.files]
command = "npx"
args = ["-y", "@modelcontextprotocol/server-filesystem", "/tmp"]
```

`ara mcp` starts the configured servers and lists what they offer. A server
that fails to start is reported and skipped; it never blocks a conversation.
Every MCP call goes through the same policy check and the same audit record as
a built-in tool.

## Web UI

```sh
ara ui            # opens http://127.0.0.1:<port>/?t=<token>
```

One HTTP server in the same binary: no Electron, no Node, no second stack. It
drives the same Agent, the same sessions, the same policy and the same audit log
as the terminal. The page has Chat, Home (what answers and where it runs), the
model list, Memory, the decision record, Tools, Permissions, Settings,
Connections and Add-ons; the mode decides how much of that is on screen.

- Binds to 127.0.0.1 only, on an ephemeral port, and every data request must
  carry the token printed with the URL, so another page in the browser cannot
  drive it.
- `read-only` and `allow writes` are switches in the header. Turning writes on is
  a decision by the person at the browser and is written to the audit log as
  `web_mode`.
- Approvals: there is no terminal to ask on, so a call the policy would ask about
  is refused and the page shows why. A rule, or the writes toggle, is how you
  allow it.
- Requests are handled one at a time. This is a single-user local interface, not
  a server for a team, and it is not hardened for one.
- Arabic switches the whole page to RTL (header, tabs, messages, labels).

## Telegram

The bot talks to the same agent, and its button opens the same web UI as a
Telegram Mini App. Nothing is duplicated: one page, one core.

What you must supply, and nothing is in this repository:

1. **A bot token from BotFather.** Export it; it is read from the environment
   and never written to a config file:
   ```sh
   export TELEGRAM_BOT_TOKEN=...
   ```
2. **Your numeric chat id**, in the config. The bot refuses to start without it,
   because an open bot is an open shell on the machine running it:
   ```toml
   [telegram]
   allowed_chat_ids = [123456789]
   ```
3. **A public HTTPS URL for the Mini App**, which a loopback server cannot
   provide. Run a tunnel (cloudflared, ngrok, tailscale funnel) and put its
   origin in the config:
   ```toml
   [telegram]
   public_url = "https://your-tunnel.example"
   ```
   Without `public_url` the bot still works: replies are plain text and there is
   no button, because Telegram only accepts `web_app` buttons over HTTPS.

Run it:

```sh
ara telegram              # polling; also serves the Mini App page
ara telegram --webhook    # registers the webhook and serves /tg/<secret>
```

Security: the token is environment-only, the chat allowlist is mandatory, a
chat that is not on the list gets no reply and is recorded as `telegram_refused`
in the audit log, and the webhook rejects a request whose secret header does not
match. The bot's conversation is session `telegram`; the Mini App page is
session `web`.

## Memory

`~/.local/share/ara/memory.json`, shown and editable in the Memory pane and in
the model's instructions. Every item carries its kind, where it came from and
when it changed. The agent can add one with the `remember` tool (policy class
`memory`, allowed by default because you can see and delete everything it adds).
Nothing is remembered silently and nothing is summarised into a black box.

## The project file

`/init` in the terminal asks the model to read the project and write `.ara.md`:
what the project is, how to build and test it, the conventions, the traps. Every
session then reads it, so the brief is context instead of a note to nobody:

- **Where.** The file in the working directory; failing that, the nearest one up
  to the repository root. One file, not a chain.
- **How much.** Up to 16 KiB. Past the cap the file is cut at a line boundary,
  and both the model and you are told it was cut.
- **As what.** It goes in the model's instructions labelled as the project's
  file, with its path and line count, never as something you typed.
- **Shown.** One line in the terminal and one in the page says which file was
  read and how many lines came from it. A context you cannot see is a context
  you cannot correct.
- **Never permission.** A line that tries to grant a standing permission, change
  the policy or run a tool without asking is refused as an instruction, kept out
  of the text the model sees, and reported to you. The permission gate is not
  reachable from the file: every tool call still stops at it, and a refusal
  still ends the turn.

## Sandbox, read-only mode, CSV

Shell commands run in a container when one is actually available, and say so
when it is not:

```toml
[sandbox]
mode = "auto"          # auto | docker | local
image = "debian:stable-slim"
network = false        # the container gets no network by default
```

- `auto`: a container if docker or podman answers, otherwise local with an
  explicit warning. Every shell result is labelled `[sandbox: ...]`, so you can
  always see which one ran: `local (no isolation)` or `docker <image>, network off`.
- `docker`: refuse to run shell at all if there is no runtime. Never silently
  falls back.
- `local`: exactly what it says.
- `ara sandbox` prints what will actually happen, and what is mounted (the
  working directory at /work, nothing else).

Read-only mode denies every write and shell command for the session, whatever
the policy file says:

```sh
ara --read-only          # banner says so, and every write/exec is refused
```

`ara audit --csv` exports the audit log as CSV (one row per record, fixed
columns), which is the shape an auditor opens in a spreadsheet.

## Local models

```sh
ara models local          # what fits this machine, and what is installed
ara models local --all    # include the ones that do not fit
ara model pull qwen2.5:0.5b
ara model use qwen2.5:0.5b
```

- Runtime: Ollama first (one HTTP endpoint, and the thing most likely already
  installed), llama.cpp second, and it says plainly when neither is there.
- The catalogue lists parameter count, approximate download size, quantization
  and an estimated tokens/sec for your detected tier. The estimate is labelled
  as an estimate everywhere it appears.
- Models that do not fit are hidden by default, per doc 03 §2b. The fit test uses
  real free memory, or real VRAM when a GPU reports it.
- `pull` checks free disk before starting and refuses with the numbers instead of
  failing halfway; progress is streamed from the runtime.
- `ara model use <tag>` creates a keyless profile pointing at the runtime's
  OpenAI-compatible endpoint, so nothing else in the agent changes.

### The window Ara starts

The llama.cpp server Ara runs for itself is started with a window that holds
Ara's own prompt: the instructions, the tool definitions, and room for a real
conversation on top (measured at this tree: 406 tokens of instructions, 1742 of
tool definitions, 4096 of room, and the whole thing sized at one and a half
times the estimate because a model's own tokenizer costs more on JSON than an
English-prose estimate assumes; the same request measured 2313 tokens with a
real tokenizer). At this commit that is a 7424-token floor,
which is also the minimum the memory tier can lower it to: a 2048 window chosen
from RAM alone was smaller than the prompt, so the first question failed with the
server's own HTTP 400.

When a model's window really is too small - an older profile, a small local
model, a provider that reports a smaller context - the request is not sent, and
the answer is a sentence with both numbers in it, in the interface's language:

```
ara: This model's context is too small for this request: the prompt, the tools
and room to answer need about 3180 tokens, and this model's window is 2048.
Pick a model with a larger context, or raise this profile's context with
`ara config set profile.context <n>`.
```

A server's own "context is full" answer is turned into the same sentence rather
than passed through, so nobody has to read an HTTP status from a server they
never chose.

### Running a model bigger than this machine

```sh
ara serve                      # the recommended model, split for this machine
ara serve --plan               # the split it would choose, and the arithmetic
ara serve --bench              # start it, measure the speed, stop it
ara serve --file big.gguf --ctx 8192
ara serve --stop
```

A model does not have to fit in the card, or even in memory all at once: the
layers that fit go on the card, the rest run from RAM, and the window is sized
to what is left. What a launch reports is read back from the runtime's own load
lines, not assumed from the flags:

```
model    qwen2.5-0.5b-instruct
         Q4_K_M · dense · 24 layers · 32k ctx trained · 0.46 GB · 0.6B params
machine  Intel Xeon 6975P-C · 1 threads · 1094 MB usable for the model
gpu      none detected
plan     0 on the GPU, 24 in RAM · 9728 tokens of context
         ram: 462 MB + 114 MB = 576 MB of what is usable
         no GPU with readable memory: every layer runs on the CPU

load     all 24 layers are in system memory, as planned
split    0 on the GPU, 24 in RAM · 9728 tokens of context
speed    16.2 tok/s measured (32 tokens generated), prompt 69.6 tok/s
         ceiling 33 tok/s from 15.8 GB/s of measured memory bandwidth
verdict  usable
```

The split comes from the file's own header and this machine's real free memory,
including what the card already has in use. The KV cache for the window is
counted before any layer is placed, which is the failure this replaces: filling
the card with weights and then failing to allocate the cache. Below 3 tok/s it
says the model is unusable at this size instead of presenting it as runnable,
and a model that cannot be held at any split is refused with the numbers.

What is measured and what is planned is kept apart: the speed is one real
generation timed by the server, and a GPU split that has not been run on a card
is a plan. `docs/offload.md` says how to read a load log, including why
`offloaded N/M layers to GPU` is not evidence that a GPU was used.

## Free models

```sh
ara models free     # models the provider prices at zero, fetched live
ara model auto      # switch to a configured profile that needs no key
```

The free list comes from the provider's own catalogue with prompt and
completion price both exactly zero. Nothing is cached and nothing is guessed:
with no network the command says so.

## Languages

Interface strings exist in six languages: English, Arabic, Turkish, Chinese,
Russian and Spanish, chosen by `ARA_LANG=ar|en|tr|zh|ru|es`, then `LC_ALL` /
`LC_MESSAGES` / `LANG` / `LANGUAGE`, or from the language picker in the app.

Eleven more are declared and not yet written: French, German, Portuguese,
Italian, Japanese, Korean, Hindi, Indonesian, Vietnamese, Persian and Urdu.
They say the English sentence, the picker does not offer them, and a test
refuses to let one fall back silently once it is off that list.

- The CLI: banner, privacy line, approval prompt, tool statuses, token line,
  session notices.
- The web UI: tabs, toggles, notes, buttons, table headers, and RTL for Arabic.
- Arabic lines never share a line with a path or command, so terminal bidi
  reordering cannot make the label look like part of the value.
- The model is still asked to reason in English internally and answer in the
  user's language (§5); the interface language changes only these strings.
- Still English-only: the setup wizard, doctor detail lines, and the CLI help
  text. The README says that rather than implying a full translation.

## Plugins

A plugin is an executable in `~/.config/ara/plugins/` that speaks the same
JSON-RPC over stdio as an MCP server. Two shapes work:

```sh
# 1. a single executable file with a #! line; the file name is the plugin name
~/.config/ara/plugins/hello

# 2. a folder with plugin.json, which runs from its own directory
~/.config/ara/plugins/demo/plugin.json
{ "command": "python3", "args": ["main.py"], "description": "..." }
```

`ara plugins` lists what was found, and what was skipped and why. Tools appear
as `plugin__<name>__<tool>` in the `plugin` policy class (default: ask). No
plugin is downloaded or trusted by default; it runs as your user, which is why
the class asks.

## Sub-agents

The agent can hand a self-contained task to a sub-agent: the same binary run
one-shot with its own fresh context, its own session and its own audit records.

```
[sub-agent session: sub-probe-r_18f3..., exit 0]
sub answer for task: ...
```

A sub-agent runs as a **role**, and the role is what it is told and what it may
use:

| role | what it is for | classes | tools |
| --- | --- | --- | --- |
| `research` | read, search and read the web; changes nothing | read, search, web, memory | `read_file`, `list_dir`, `grep`, `glob`, `web_search`, `web_fetch`, `deep_research`, `recall_history`, `remember`, `now`, `calc`, `device_info` |
| `coding` | read and write code and run commands, inside the folders it was granted | read, search, write, delete, exec, memory | the read and write tools, `shell`, `edit_file`, `delete_file` |
| `security` | scan and probe targets already in scope | read, search, scan, web, memory | `jx_scan`, `http_send`, the `hunt_*` tools, `web_fetch`, `read_file`, `grep` |

The tool list is enforced by the policy, not only offered to the model: a
research agent that asks for `write_file` is refused by name. With no role a
child gets the read-and-reason grant it always had. Depth is capped at 2, so
sub-agents cannot recurse without limit.

Several can run at once. `spawn_agent` with `background: true` returns at once
and the work carries on while the conversation does; `agent_status` says what
each one is doing (its own last tool call, its state, its revision),
`wait_agents` collects the answers, `stop_agent` stops one and `edit_agent`
changes its instructions. Each run has a record on disk, so a reload shows the
same thing.

**Stop** is a request, not a kill. The run goes `running` to `stopping` to
`stopped`, answered at the child's next boundary - before its next tool call,
after the operation it was in. What it already did stays in its record. A child
that does not answer within the grace window is terminated and recorded as
`interrupted`, never as `stopped`: cancelling does not undo what was already
submitted. Stopping the turn that started a child asks the child to stop too.

**Instructions** are revisions, not edits. A change is a new revision and a run
keeps the one it started with; the next run picks up the newest. Asking for the
change to reach the run in flight is a controlled checkpoint: the child adopts
it at its next boundary (waiting for an answer counts as one), records the
transition, and withdraws any question that was asked under the old revision.

**Approval** still happens. A child has no terminal, so a call its policy would
ask about is put on its run and forwarded to the person - on the page's own
approval card, or at the terminal - and the answer goes back to the child bound
to the run and the instruction revision it was asked under. Nothing in the tool
surface lets a parent answer for the person, and a question nobody answers is a
no.

From a terminal:

```sh
ara agents roles                      # what a child can be
ara agents run --role research "read docs/ and summarise what is stale"
ara agents run --role coding --background --root . "fix the failing test"
ara agents list                       # what each one is doing
ara agents show <run>                 # its journal and its answer
ara agents stop <run>
ara agents edit <name> --instructions "..." [--apply current_run]
ara agents approve <run> --yes|--no
```

`docs/subagents.md` has the run record, the states, and the page API.

## Sessions and usage

```sh
ara --session work            # resume if it exists, save after every turn
ara sessions                  # list them
ara usage                     # provider-reported tokens per session
```

Cost is shown only when the profile sets `price_input_per_mtok` and
`price_output_per_mtok`. No price table ships with Ara.

## Memory: what was said, and where to check it

Ara keeps a local archive of every conversation and searches it before it
answers, so a decision made three weeks ago comes back as the conversation that
made it - with the session, the turn and the date - rather than as a confident
summary of it.

```sh
ara memory                                   # the archive, and the projects in it
ara memory search "release manifest"         # the lines that match, with sources
ara memory session s-1128                    # one conversation, oldest first
ara memory correct 12 "the corrected words"  # fix a line; its citation still points at it
ara memory forget 12                         # delete a line
ara memory forget session:s-1128             # delete a conversation
```

The archive is a SQLite file at `~/.local/share/ara/history.db`. It is local
only: no account, no server, nothing uploaded. Conversations are written as they
happen, not when a session is saved, so a turn that fails halfway is still
history.

Three things it does not blur:

- **Who said it.** Every line is `stated` (the person), `inferred` (the agent's
  own conclusion) or `observed` (a tool result, a file, a command). The model is
  told which, and is told that an earlier inference is not evidence that the
  person agreed to anything.
- **Which project.** Lines are scoped to the project they were said in, and a
  search reads one project at a time. `recall_history` takes `project: "*"` to
  cross them, and every hit still says where it came from.
- **How much.** Retrieval puts at most four lines and about 1,400 characters in
  front of the model, and nothing at all when no conversation matches - so
  "the archive has no record of that" is a sentence it can say honestly.

The agent can search the archive itself with the `recall_history` tool, which
returns the same labelled, cited lines. In `ara ui` the Memory page has the same
search, with Forget and Save on every line.

What it deliberately is not: an embeddings index, a summariser, or a second
opinion. Matching is SQLite's FTS5 over the words people actually used, because
a person remembering a decision usually remembers a word from it, and a
similarity score cannot be checked while a citation can.

## Doctor

```sh
ara doctor          # config, key, policy, audit chain, files
ara doctor --live   # also makes a real request to the provider
```

## What is not built

Everything here is absent at this commit. What an earlier draft of this section
called missing is built and has its own section above: sub-agents
(`src/subagent.rs`), MCP servers (`src/mcp.rs`), plugins (`src/plugins.rs`),
sandboxing and confinement (`src/sandbox.rs`, `src/confine.rs`), saved sessions
(`src/session.rs`), memory (`src/memory.rs`), and token and cost accounting
(`ara usage`).

- No streaming for providers that ignore `stream: true`: the reply is read as
  one body instead. Works, just no token-by-token output there.
- `read_file` reads UTF-8 text only: a binary file is refused rather than
  guessed at.
- No OS keyring. Secrets are kept apart in `secrets.toml`, mode 0600 on Unix
  and no permission control on Windows, and `secrets::backend()` says which one
  you are on instead of pretending.
- The audit log is tamper-evident, not tamper-proof: the chain, the checkpoint
  and its signature make an edit detectable, and a person with write access to
  the file can still re-anchor it. It is a record, not a lock.
- The Windows binary in the table above was cross-compiled and has never been
  executed: not on Windows, and not under Wine either. It proves the tree
  compiles for Windows and that its icon resource is inside the exe, and
  nothing else. Earlier builds (0.1.32, 0.1.37, 0.1.40) were run under Wine at
  the time they were made; this one was not, and that is the whole of the
  difference. The source tree itself has run on Windows once, at 0.1.20 (354
  tests on windows-latest, 14 December, see "Windows"), but that was an MSVC
  build of an older tree, not the file above.
- `web_search` has no ranking of its own: it returns the backend's order and
  says so. There is no local index, no crawling and no result merging across
  backends.
- `web_fetch` does not render JavaScript, so a page that builds itself in the
  browser comes back mostly empty. It does not follow `meta refresh`, does not
  keep cookies between calls, and sends no credentials.
- `deep_research` is a bounded pass, not a search engine: it reads a handful of
  pages, one at a time, and a question that needs dozens of sources will end
  with the question reported open. It does not implement `Crawl-delay`, does not
  use a site's sitemap, and a quote proves the words are on the page, not that
  the page is right.
- The keyless search backend depends on one search engine's RSS output
  continuing to exist. A keyed backend is the supported path for anything
  commercial.

## Windows

```powershell
cargo build --release            # native build on Windows, no cross toolchain needed
.\target\release\ara.exe --version
cargo test --release
```

Cross-compiling from Linux (what produced the binary above):

```sh
rustup target add x86_64-pc-windows-gnu
# any mingw-w64 toolchain works; this is the one used here:
# https://github.com/mstorsjo/llvm-mingw/releases  (ubuntu x86_64 tarball)
export PATH=/path/to/llvm-mingw/bin:$PATH
export CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER=x86_64-w64-mingw32-clang
export CC_x86_64_pc_windows_gnu=x86_64-w64-mingw32-clang
export AR_x86_64_pc_windows_gnu=x86_64-w64-mingw32-ar
# llvm-mingw ships compiler-rt, not libgcc; rust's windows-gnu target asks for libgcc:
ln -s $MINGW/lib/clang/*/lib/windows/libclang_rt.builtins-x86_64.a $MINGW/x86_64-w64-mingw32/lib/libgcc.a
ln -s $MINGW/x86_64-w64-mingw32/lib/libunwind.a $MINGW/x86_64-w64-mingw32/lib/libgcc_eh.a
cargo build --release --target x86_64-pc-windows-gnu
```

`.github/workflows/release.yml` builds and tests both targets on native runners
(ubuntu-latest, windows-latest) and uploads both binaries with hashes, which is
the path that would produce a *tested* Windows binary. It has run once: dispatch
49283827818 on 14 December 2026, commit a4fc041, on windows-latest (Windows
Server 2025). `cargo test --release --locked` reported 354 passed and 0 failed
there, and the `ara.exe` that job built printed its own version, so the tree at
0.1.20 was executed on Windows. Nothing has run on Windows since, and the suite
has grown from four integration files to thirty-nine, so that green run says
nothing about the current tree.

`.github/workflows/ci.yml` now carries a weekly `windows` job for exactly that:
the suite on windows-latest, the MSVC build, the exe run, and a second pass on
the mingw target the download is actually built with. It reports rather than
gates until it has one green run on the current tree, and it cannot run at all
while the billing block in "Landing a change" is up. What it will prove when it
is green: the tree compiles with MSVC, those tests pass on real Windows, and the
exe built there runs there. What it will not prove: anything about the binary in
the table above unless the mingw pass is green too, and nothing about a Windows
machine that is not Server 2025.

### What is platform-specific

- Config and data: `%APPDATA%\ara` and `%LOCALAPPDATA%\ara` on Windows, XDG
  paths elsewhere. `~` expands from `HOME`, then `USERPROFILE`.
- Shell tool: `sh -c` on Unix, `cmd /C` on Windows.
- Timeout kill: process group (`kill -- -pid`) on Unix, `taskkill /T /F` on
  Windows.
- Key file permissions: mode 600 on Unix. **On Windows the file is not
  restricted** - there is no equivalent applied yet, so use the environment
  variable there.
- Secret input in setup: echo is suppressed with `stty` on Unix only, so on
  Windows the key is echoed as you type it.
- Plugins: a single-file plugin must be `.exe`, `.bat`, `.cmd` or `.com` on
  Windows (a `#!` line means nothing to `cmd`).
- Sandbox: container detection is the same, but `-v C:\path:/work` style mounts
  and `cmd /C` inside the container are untested.
- This build was not run anywhere: it builds, links and is a valid PE32+
  executable, its icon resource is inside it (checked by reading the resource
  directory: six icon entries and one group icon, and no VERSION resource), and
  its version string is readable inside the file. That is all I can claim.
  Three earlier builds were run under Wine when they were made - 0.1.32 under
  Wine 9.0 on Ubuntu 24.04 (a full CLI pass and a one-shot agent turn with a
  local model), 0.1.37 under Wine 12.0-rc2, and 0.1.40 - each printing its own
  version. Wine is not Windows, so even those proved only that the exe loads
  and runs its own code. This one has not had that check.

## Name

Display name and binary: **Ara**. Crate name: **ara-agent**.

Checked before this commit, not assumed:

- crates.io `ara`: taken. An unrelated async-IO crate, `ara` 0.1.1, published
  2020-08-08, 6,560 downloads. So the package cannot be called `ara`.
- crates.io `ara-cli`: taken too (a DAG viewer, still publishing in 2026).
- crates.io `ara-agent`: free at the time of writing.
- github.com/ara/ara: no such repository. The GitHub account `ara` is a
  personal user account, so an organisation named exactly `ara` is not
  available; a repo named `ara` under another owner is.

Nothing has been published to crates.io. The source is on GitHub, in the
private repository `ara-ai-dev/ara`, and the built files are published on the
project's page (https://ara-ai-dev.github.io/ara-site/), not in a GitHub
release.

## License

MIT OR Apache-2.0, at your choice: the two texts are in `LICENSE-MIT` and
`LICENSE-APACHE`, and `Cargo.toml` carries the same expression.

## Checked against the planning docs (03 architecture, 07 differentiators)

Aligned: no single-model lock-in (OpenAI-compatible, Anthropic, Gemini's
OpenAI-compatible endpoint, any custom base URL), zero-to-chat speed,
per-tool permissions with a policy file, a hash-chained audit log with CSV
export, `ara doctor`, hardware detection and the local-model planner
(`ara hardware`, `ara serve`), sandboxing through the OS (`src/sandbox.rs`,
`src/confine.rs`), read-only mode, the six interface languages including
Arabic, Telegram, MCP servers, plugins, sub-agents, saved sessions and
`ara usage`.

Known gaps, not hidden:

- Doc 03 §7 asks for a local encrypted secrets vault and says API keys must
  never be stored as plain text. Secrets are kept apart in `secrets.toml`, mode
  0600, never printed back and never written to the audit log, but they are not
  encrypted at rest: there is no OS keyring in this build, and `setup` says so
  when it writes the file.
- Doc 07's continuity engine and re-entry summary are not built. The
diff-before-apply half is: a write shows its diff on the approval card before
it runs.
- The GPU half of `ara serve` is planned, not measured: no card was available
where this was built, so the layer counts for a given VRAM are arithmetic from
a real model file. The CPU path is measured (`docs/offload.md` has the numbers).
A Windows driver that moves VRAM into system memory (`sysmem fallback`) is
suspected from a measured speed below the machine's own memory ceiling, not
detected.
