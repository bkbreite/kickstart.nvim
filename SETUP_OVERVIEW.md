# My Neovim + AI Coding Setup — An Overview

*A plain-English guide to how this editor configuration works, written for people who have never used Neovim or Lua.*

---

## 1. The 30-second version

This is a customized setup for **Neovim**, a keyboard-driven text/code editor. On top of the standard editor, I've added:

1. **An AI coding assistant** (Claude / GitHub Copilot) that lives *inside* the editor and can read my code, answer questions, and make changes.
2. A way to route that AI through **Intel's internal proxy** (GNAI) so it's approved for work use.
3. **Shortcuts for embedded-firmware work** — building EC firmware images and flashing them to test hardware — without leaving the editor.

The whole thing is built on a popular starter template called **kickstart.nvim**, which I then extended.

---

## 2. Background concepts (skip if you already know these)

Before the details, three terms that come up constantly:

| Term | What it means | A familiar analogy |
|------|---------------|--------------------|
| **Neovim** | A text editor for code. Runs in a terminal, controlled mostly by the keyboard instead of a mouse. | Like VS Code, but older-school and endlessly customizable. |
| **Lua** | The small programming language used to *configure* Neovim. All the setup files end in `.lua`. | The "settings language" — like how a web page uses HTML for its structure. |
| **Plugin** | An add-on that gives the editor new features (AI chat, file search, autocomplete, etc.). | Browser extensions, or apps you install on a phone. |

**Key idea:** Neovim on its own is fairly bare. Almost every useful feature here — autocomplete, AI, file search, git integration — comes from a **plugin**. My configuration is basically a curated list of plugins plus the settings for each one.

---

## 3. The foundation: kickstart.nvim

Everything starts from **kickstart.nvim**, a well-known starter configuration for Neovim. Its whole philosophy is:

> *"A single file you can read top to bottom and actually understand."*

That single file is **`init.lua`** — when Neovim launches, it reads this file first, and the file describes everything the editor should do.

Think of `init.lua` as a **recipe** with three parts:

### Part A — Basic preferences
Simple on/off settings: show line numbers, share the clipboard with the rest of the operating system, use case-insensitive search, remember undo history, etc. These are the "check the boxes in Settings" equivalent.

### Part B — The plugin list
A list of every add-on to install, each with its own configuration. The important ones:

| Plugin | What it does for me |
|--------|--------------------|
| **telescope** | Fuzzy file/text search — start typing part of a filename and jump to it. |
| **LSP + mason** | "Language smarts" — go-to-definition, rename-across-files, error underlining. (LSP = the standard protocol editors use to understand code.) |
| **blink.cmp** | Autocomplete as you type. |
| **conform** | Auto-formats code every time I save. |
| **gitsigns** | Shows in the margin which lines I've added/changed/deleted. |
| **which-key** | A pop-up cheat sheet that appears when I start a keyboard shortcut and forget the rest. |
| **copilot** | GitHub Copilot's "ghost text" suggestions. |
| **tokyonight** | The color theme. |

### Part C — My custom additions
The last meaningful line of the recipe says, in effect, *"also load everything in my personal folder."* That folder is `lua/custom/plugins/`, and it's where all of **my** customizations live — kept cleanly separate from the kickstart base so updates never clash.

```
lua/custom/plugins/
├── codecompanion.lua        ← the AI integration (the star of the show)
├── lsp-nvim-treesitter.lua  ← better syntax highlighting
└── init.lua                 ← my ":BuildEC" firmware shortcut
```

---

## 4. The AI integration (the main event)

This is the part most worth presenting. It's all in one file: **`lua/custom/plugins/codecompanion.lua`**.

### What it is
**CodeCompanion** is a plugin that puts an AI chat window inside the editor. But instead of talking to an AI over a simple API, it launches a real **agent command-line tool** in the background and talks to it. I have two wired up:

- **Claude** (Anthropic's AI) — *the default*
- **GitHub Copilot**

Both connect using a standard called **ACP (Agent Client Protocol)** — think of it as a shared language that lets the editor and an AI agent talk to each other, so the AI can not only *chat* but also *read files and make edits*.

### The three things this file sets up

**1. "Yolo mode" — a safety toggle**

By default, when the AI wants to run a command or edit a file, it asks for my approval first. That's the safe default.

Pressing my shortcut `<Space> c y` (or typing `:YoloToggle`) flips **Yolo mode ON**, which tells the AI: *"stop asking, just do it."* Handy when I trust what it's doing and don't want to click "approve" 50 times. Toggling it also updates Claude's own settings file so both stay in sync.

> **Presentation talking point:** it's off by default on purpose — the AI asks permission unless I explicitly say "go wild."

**2. Routing Claude through Intel's proxy (GNAI)**

This is the clever/nerdy bit worth highlighting.

Out of the box, Claude would try to reach Anthropic through Amazon's cloud (AWS Bedrock). For work, it needs to go through **Intel's internal AI gateway** (`gnai.intel.com`) instead, which handles approval and credentials.

I can't change Claude's code, so I use a **shim** — a tiny script that pretends to be Claude, does some setup, then hands off to the real Claude:

```
Editor wants to start "Claude"
        │
        ▼
  gnai-claude-shim   ← my script pretends to be Claude
        │
        │  1. asks Intel's GNAI tool for fresh login credentials
        │  2. loads those credentials into the environment
        │  3. removes the "use Amazon" setting
        ▼
   The REAL Claude   ← now starts up pointed at Intel's proxy
```

The two helper scripts (`bin/gnai-claude-shim` and `bin/gnai-env-exporter`) do exactly this credential dance. The net effect: **Claude works, authenticated through Intel, with zero manual login steps.**

> **Presentation talking point:** the editor thinks it launched Claude normally; it actually launched a stand-in that quietly swapped in Intel credentials first.

**3. Giving the AI context automatically**

The AI is told to automatically read certain "instruction" files whenever they exist in a project — things like `CLAUDE.md`, `AGENTS.md`, and my own **`agents/codecompanion-context.md`**.

That last file is essentially the AI's **job description**: it teaches the assistant how to do my specialized work — building firmware, flashing it onto test hardware, checking boot logs, and running tests. So the AI shows up already knowing my workflow instead of me re-explaining it every time.

---

## 5. The firmware shortcuts

The other custom piece supports my day job: **embedded controller (EC) firmware** for ChromeOS hardware.

- **`:BuildEC <board>`** — a command I added that opens a terminal, drops into the build sandbox, and compiles the firmware for a given hardware board — all in one keystroke sequence.
- **`agents/codecompanion-context.md`** — the instruction file mentioned above. It documents the full lab routine so the AI can help drive it:
  1. Connect to the test machine that holds the hardware.
  2. Copy a freshly built firmware image over.
  3. Attach to the hardware's console.
  4. Flash the firmware (and report progress, since it takes a while).
  5. Check the boot logs and firmware version to confirm it worked.

The takeaway: the AI isn't just a general coding chatbot here — it's been taught to act as a **hardware-lab assistant.**

---

## 6. How it all fits together

```
        ┌─────────────────────────────────────────────┐
        │                  NEOVIM                       │
        │             (the editor itself)               │
        └───────────────────┬───────────────────────────┘
                            │ reads on startup
                            ▼
                        init.lua
              (kickstart: settings + plugin list)
                            │
                            │ "also load my custom folder"
                            ▼
             ┌──────────────────────────────────┐
             │      lua/custom/plugins/           │
             ├──────────────────────────────────┤
             │  codecompanion.lua  → AI assistant │
             │  init.lua           → :BuildEC     │
             │  lsp-nvim-treesitter.lua → syntax  │
             └───────────────┬──────────────────┘
                            │ AI needs to reach Claude
                            ▼
              bin/gnai-claude-shim  (+ env-exporter)
              routes Claude through Intel's GNAI proxy
```

**One-sentence summary:** *A standard, readable Neovim starter config, extended with an in-editor AI assistant (Claude/Copilot) that's securely routed through Intel's proxy and pre-trained on my firmware workflow.*

---

## 7. Quick reference — the shortcuts I'll demo

*(In Neovim, `<Space>` is my "leader" key — the starting key for most custom shortcuts.)*

| Shortcut / Command | What it does |
|--------------------|--------------|
| `<Space> c y` | Toggle AI "Yolo mode" (auto-approve on/off) |
| `:YoloToggle` | Same as above, typed out |
| `:BuildEC <board>` | Build EC firmware for a hardware board |
| `<Space> s f` | Search for a file by name |
| `<Space> s g` | Search text across the whole project |
| `<Space> f` | Auto-format the current file |
| `g r d` | Jump to where something is defined |
| `g r n` | Rename a symbol everywhere it's used |

> Forgot a shortcut mid-press? The **which-key** pop-up shows the options automatically.
