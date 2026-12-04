# GNAI-Claude Proxy Setup for CodeCompanion

This document describes how to route the Claude Code CLI (used by
`codecompanion.nvim` via the `claude-agent-acp` bridge) through Intel's GNAI
proxy at `gnai.intel.com` instead of AWS Bedrock.

## How it works

`codecompanion.nvim` spawns `claude-agent-acp` (from the
`@agentclientprotocol/claude-agent-acp` npm package) over ACP. That process in
turn spawns the Claude Code CLI itself. Normally the SDK resolves the CLI to
its bundled musl binary (which authenticates against Bedrock). We override
`CLAUDE_CODE_EXECUTABLE` to point at a shim (`bin/gnai-claude-shim`) that:

1. Asks `gnai-claude` for fresh proxy credentials.
2. Captures those creds (including the corporate CA cert path) into its shell
   environment.
3. `exec`s the real Claude Code CLI so that Node uses the GNAI proxy and trusts
   the corporate CA.

`gnai-claude` also passes CLI args that wire up GNAI toolkits: `--plugin-dir`
(toolkit skills), `--mcp-config` (toolkits MCP server) and `--settings` (Skill
hooks/statusline). The exporter emits these as `GNAIARG` lines (copying the
`/tmp` config files, which gnai deletes on exit, to `~/.cache/gnai-claude-shim/`)
and the shim prepends them to the real CLI's args. The shim calls `gnai-claude`
with `-q` only; adding `-p` makes gnai drop `--settings`.

The pieces:

```
codecompanion.nvim (ACP client)
       └─► claude-agent-acp  [Node process, reads CLAUDE_CODE_EXECUTABLE]
              └─► bin/gnai-claude-shim  [bash]
                     ├─► gnai-claude --claude-path bin/gnai-env-exporter
                     │     (gnai-env-exporter prints all injected env vars to stdout
                     │      prefixed with "GNAIENV export ", then exits)
                     ├─► shim evals those exports into its own env
                     └─► exec ~/.local/bin/claude  [the real CLI]
```

The critical env vars that GNAI injects are:

- `ANTHROPIC_BASE_URL` — points at `https://gnai.intel.com/api/providers/anthropic`
- `ANTHROPIC_AUTH_TOKEN` — short-lived JWT
- `NODE_EXTRA_CA_CERTS` — path to `~/.gnai/ca-certs.pem` (needed so Node trusts
  the corporate CA signing `gnai.intel.com`)
- `CLAUDE_CODE_USE_BEDROCK=` (empty) — turns off the Bedrock path
- `AWS_BEARER_TOKEN_BEDROCK=` (empty)

## Prerequisites on a fresh machine

### 1. GNAI CLI

Install the Intel GNAI extensions so these binaries exist:

- `~/.config/dt/extensions/gnai/gnai-claude`
- `~/.config/dt/extensions/gnai/gnai` (used by `gnai-claude` internally)

Then run `gnai-claude --setup` once. This will:

- Prompt you to log in and populate `~/.gnai/secrets.enc` and
  `~/.gnai/secrets.key`.
- Write the corporate CA bundle to `~/.gnai/ca-certs.pem`.

Verify:

```bash
ls ~/.gnai/
# expected: agentic/  ca-certs.pem  claude/  secrets.enc  secrets.key

~/.config/dt/extensions/gnai/gnai-claude --claude-path /usr/bin/true -q -p x
# should exit 0 with no errors
```

### 2. Real Claude Code CLI

The shim `exec`s `~/.local/bin/claude` by default (override with
`GNAI_CLAUDE_REAL`). Install the standalone Claude Code CLI so that path
exists and is executable:

```bash
ls -la ~/.local/bin/claude
# expected: symlink or binary; if it points into ~/.local/share/claude/versions/… that's fine
```

If you'd rather use the CLI bundled with the Claude Agent SDK npm package,
override at the shim level:

```bash
export GNAI_CLAUDE_REAL=/path/to/your/claude
```

### 3. Node + npm

The `claude-agent-acp` bridge is a Node CLI. Make sure `node` is on `$PATH`.
This repo uses `fnm` — any Node >= 20 should work.

### 4. Install the ACP bridge

From the repo root (this file's directory):

```bash
cd lua/custom/plugins/
npm install
```

This creates `node_modules/.bin/claude-agent-acp`. Symlink it onto your PATH:

```bash
ln -sf "$PWD/node_modules/.bin/claude-agent-acp" ~/.local/bin/claude-agent-acp
```

Verify:

```bash
which claude-agent-acp
# expected: ~/.local/bin/claude-agent-acp

claude-agent-acp --help >/dev/null && echo ok
```

### 5. Make sure the shims are executable

```bash
chmod +x bin/gnai-claude-shim bin/gnai-env-exporter
```

### 6. Neovim / CodeCompanion

The `codecompanion.lua` plugin config in `lua/custom/plugins/codecompanion.lua`
already wires up the `setup` handler. When you open Neovim and start a
CodeCompanion chat with the `claude_code` adapter, it will:

- Set `CLAUDE_CODE_EXECUTABLE` to `<nvim config dir>/bin/gnai-claude-shim`.
- Clear `CLAUDE_CODE_USE_BEDROCK` and `AWS_BEARER_TOKEN_BEDROCK`.
- Spawn `claude-agent-acp`, which then invokes our shim.

## Verifying end-to-end

From a shell:

```bash
GNAI="$HOME/.config/dt/extensions/gnai/gnai-claude"
EXPORTER="$HOME/.config/nvim/bin/gnai-env-exporter"
"$GNAI" --claude-path "$EXPORTER" -q -p x 2>/dev/null | grep GNAIENV
```

You should see lines including:

- `GNAIENV export NODE_EXTRA_CA_CERTS=/home/<user>/.gnai/ca-certs.pem`
- `GNAIENV export ANTHROPIC_BASE_URL=https://gnai.intel.com/api/providers/anthropic`
- `GNAIENV export ANTHROPIC_AUTH_TOKEN=<jwt>`

If `NODE_EXTRA_CA_CERTS` is missing, the Node CLI will fail with:

> `Self-signed certificate detected. Check your proxy or corporate SSL certificates`

## Common failure modes

| Symptom | Cause | Fix |
|---|---|---|
| `Self-signed certificate detected` | `NODE_EXTRA_CA_CERTS` not exported by shim | Ensure `bin/gnai-env-exporter` lists `NODE_EXTRA_CA_CERTS` in its `for` loop |
| Bedrock 403 / `AWS_BEARER_TOKEN_BEDROCK` still used | `setup` handler didn't run, or CLI was resolved before override | Confirm the override lives in `handlers.setup` (not `handlers.auth`) in `codecompanion.lua` |
| `Claude native binary not found` | `CLAUDE_CODE_EXECUTABLE` set to a path that doesn't exist | Check `bin/gnai-claude-shim` exists and is executable |
| `gnai-claude` prompts for login on every chat | Missing `~/.gnai/secrets.*` | Re-run `gnai-claude --setup` |

## Files touched by this setup

Tracked in git:

- `lua/custom/plugins/codecompanion.lua` — plugin config with `setup` handler
- `bin/gnai-claude-shim` — bash shim invoked as the Claude CLI
- `bin/gnai-env-exporter` — helper that emits GNAI-injected env vars
- `lua/custom/plugins/package.json` — pins `@agentclientprotocol/claude-agent-acp`
- `lua/custom/plugins/package-lock.json` — dependency lock

Not tracked (add to `.gitignore` or leave untracked):

- `lua/custom/plugins/node_modules/` — recreated via `npm install`
- `~/.gnai/` — machine-specific auth state
- `~/.local/bin/claude` and `~/.local/bin/claude-agent-acp` — symlinks/binaries

---

## Codex and DeepSeek via GNAI

The `codex` and `deepseek` adapters both run `codex-acp` (from
`@zed-industries/codex-acp`, pinned in `lua/custom/plugins/package.json`).
GNAI serves DeepSeek on the same OpenAI-compatible endpoint it uses for Codex,
so the only difference between the two adapters is the `-c model=...` value.

```
codecompanion.nvim (ACP client)
       └─► bin/gnai-codex-acp-shim -c model="<model>"  [bash]
              ├─► gnai-codex --codex-path bin/gnai-codex-env-exporter
              │     (prints the injected env (GNAI_API_KEY, CODEX_HOME,
              │      SSL_CERT_FILE, ...) and gnai's `--config` args that define
              │      the `gnai` model provider)
              └─► exec node_modules/.bin/codex-acp <gnai --config args> "$@"
```

Setup: run `gnai-codex --setup` once, then `npm install` in
`lua/custom/plugins/`, then `chmod +x bin/gnai-codex-*`. Change the models in
`codecompanion.lua` (`gnai_codex_adapter(...)` calls). List the available IDs with
`~/.config/dt/extensions/gnai/gnai meta models`. Yolo mode adds
`approval_policy="never"` and `sandbox_mode="danger-full-access"`.

---

## Using the GNAI proxy with the Claude CLI only (no Neovim)

If you just want to run `claude` from the terminal against GNAI (no
CodeCompanion, no `bin/` shims from this repo), you have two options. Both
only require the base `gnai-claude` binary from Intel's GNAI extensions —
neither depends on anything in this Neovim config.

### Option 1: Let `gnai-claude` launch Claude for you (easiest)

`gnai-claude` was designed to do exactly this: mint credentials and exec the
Claude CLI in one step. If you invoke it with no `--claude-path`, it will find
`claude` on your `$PATH` automatically:

```bash
~/.config/dt/extensions/gnai/gnai-claude
```

Add a shell alias if you'd like:

```bash
alias claude='~/.config/dt/extensions/gnai/gnai-claude'
```

This is the simplest path and does not require any files from this repo.

### Option 2: Export the GNAI env vars into your shell

If you want plain `claude` (or any Anthropic-SDK tool such as the Python SDK,
`curl`, etc.) to hit GNAI without wrapping every call, load the same env vars
`gnai-claude` would inject.

`gnai-claude` exposes injected credentials by launching whatever binary you
pass to `--claude-path` with the env pre-set — and it appends Claude-CLI-style
arguments to that command. We wrap `env` in `bash -c` so the extra args are
absorbed as positional parameters instead of file arguments.

Add to your `~/.bashrc` / `~/.zshrc`:

```bash
gnai_claude_env() {
  # Ask gnai-claude to launch `bash -c 'env'` with its injected env, capture
  # the vars we care about, and export them into the current shell.
  local out var val
  out="$("$HOME/.config/dt/extensions/gnai/gnai-claude" \
          --claude-path /bin/bash -q -c 'env' </dev/null 2>/dev/null)"
  while IFS='=' read -r var val; do
    case "$var" in
      ANTHROPIC_BASE_URL|ANTHROPIC_AUTH_TOKEN|ANTHROPIC_API_KEY|\
      ANTHROPIC_CUSTOM_HEADERS|NODE_EXTRA_CA_CERTS|GNAI_TOKEN|GNAI_URL)
        export "$var=$val"
        ;;
    esac
  done <<< "$out"
  # Bedrock env would take precedence over ANTHROPIC_BASE_URL — clear it.
  unset AWS_BEARER_TOKEN_BEDROCK CLAUDE_CODE_USE_BEDROCK \
        CLAUDE_CODE_USE_VERTEX CLAUDE_CODE_USE_ANTHROPIC_AWS
}
```

Then, in any shell:

```bash
gnai_claude_env
claude   # now authenticates via gnai.intel.com
```

The JWT in `ANTHROPIC_AUTH_TOKEN` is short-lived (check the `exp` claim). If
you start getting 401s, re-run `gnai_claude_env` to refresh.

### Minimal one-off (no functions, no aliases)

To just dump what GNAI would inject and paste it into a shell manually:

```bash
~/.config/dt/extensions/gnai/gnai-claude \
  --claude-path /bin/bash -q -c 'env' </dev/null 2>/dev/null \
  | grep -E "^(ANTHROPIC_|NODE_EXTRA_CA_CERTS|GNAI_)"
```

Prefix each line with `export ` and paste it into your shell. At minimum you
need `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN`, and `NODE_EXTRA_CA_CERTS`.
