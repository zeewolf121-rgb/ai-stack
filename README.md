# ai-stack

Use several AI models in your projects for little or no money: a local model and free cloud models do the routine work, a paid model (Claude) is kept for judgment, and every call is logged.

One command sets up a computer. One command adds the method to a project. After that, scripts and coding agents ask for a model by **role**, and the kit tries the cheapest suitable model first and moves on when one fails.

Works on **macOS** (Apple silicon) and **Linux** (x86_64 and arm64). On **Windows**, use it inside WSL.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/zeewolf121-rgb/ai-stack/main/install.sh | bash
```

The installer puts the kit in `~/.ai-stack`, adds the `ai-stack` command to `~/.local/bin`, and runs `ai-stack setup`. Run the same line again to update.

Before you start you need:

| | macOS | Linux / WSL |
|---|---|---|
| System | Apple silicon (M1 or later) | x86_64 or arm64, for example Ubuntu 24.04, Debian 12 or Fedora 40 and newer |
| Tools | [Homebrew](https://brew.sh), git | git, curl, tar, xz, and Python 3.11 or newer |
| Memory and disk | 16 GB memory, about 12 GB free disk (the local model is 9 GB) | the same; without a GPU the local model is slower |

Accounts (all have a free option except Claude):

- **Claude** (Pro or Max plan, or API billing): planning, code and the final say
- **ChatGPT** (a plan that includes Codex): code review
- **Google**: Gemini CLI second opinions, free tier
- **OpenRouter** and **NVIDIA NIM** API keys (both free): the free cloud models behind the router

Setup asks for each sign-in only when it is missing, and for each API key once. It also takes the keys from the environment variables `OPENROUTER_API_KEY` and `NVIDIA_API_KEY`.

## Use

```bash
ai-stack init                                         # once per project, in the project folder
ai-stack ask --role draft "Summarise this" --input notes.md
ai-stack ask --role review --input change.diff        # first line: APPROVE or REJECT
ai-stack ask --private "…"                            # never leaves this computer
ai-stack usage                                        # calls, tokens, cost per engine
```

| Role | Tries, in order | For |
|---|---|---|
| `draft` | local → router → Claude | rewriting, summarising, explaining facts |
| `second-opinion` | Gemini → router → local | an independent view (send masked or public data) |
| `review` | Codex → Claude | reviewing a diff |
| `plan` | Claude | decisions, plans, code |
| `private` | local | anything that must stay on this computer |

Each project can change its roles, order and time limits in `.ai/stack.toml`. `init` also adds a short section to `CLAUDE.md` and `AGENTS.md`, so Claude Code and Codex working in the project follow the same rules.

## What setup does

1. Checks the computer.
2. Installs what is missing: Node.js, Ollama, Claude Code, Codex CLI, Gemini CLI and [OmniRoute](https://www.npmjs.com/package/omniroute). On Linux, Node.js goes into `~/.local/node` (checked against its published checksum) and npm packages into `~/.local`, so only Ollama's own installer asks for your password.
3. Downloads the local model (`qwen2.5-coder:14b` by default) and checks that it answers.
4. Opens only the sign-ins that are missing.
5. Starts the OmniRoute router as a background job and gives it your API keys.
6. Tests every free cloud model with one real request, builds a priority list (`free-first`) from the ones that answered with the local model last, and schedules a weekly re-check.

| | macOS | Linux with systemd | Linux without systemd (WSL without it, containers) |
|---|---|---|---|
| Background jobs | launchd agents in `~/Library/LaunchAgents` | user units `ai-stack-*` in `~/.config/systemd/user` | cron `@reboot` and weekly lines |
| API keys | Keychain | desktop keyring (`secret-tool`) | `~/.config/ai-stack/keys.env`, readable only by you |
| Alerts | notification | `notify-send` | `~/.config/ai-stack/logs/alerts.log` |

`ai-stack setup --dry-run` shows the background jobs it would install, without changing anything.

## Commands

| Command | What it does |
|---|---|
| `setup` | Everything above. Safe to run again. |
| `check` | Re-tests the models, rebuilds the router list, backs up OmniRoute, checks the sign-ins. Runs every Sunday at 09:30 and alerts you only when something needs you. |
| `doctor` | Shows what is installed, signed in and running. |
| `init [DIR]` | Adds the method to a project. Never overwrites. |
| `ask` | Asks a model by role. Options: `--input FILE`, `--private`, `--engine NAME`, `--min-chars N`. Also reads standard input. |
| `usage [--days N]` | This project's model use. |
| `uninstall` | Removes the background jobs and the command. Keeps the tools, models, keys and settings. |

## Files

- `~/.config/ai-stack/stack.toml`: this computer's settings: the local model, router candidates in priority order, API-key names. Edit, then run `ai-stack check`.
- `~/.config/ai-stack/logs/`: weekly reports (`check-<date>.md`), alerts, background job logs.
- `<project>/.ai/stack.toml`: the project's roles and limits. `<project>/.ai/usage/`: its usage log (kept out of git).
- `~/.omniroute/`: OmniRoute's data, including your provider keys. Never share it.

## Privacy

`local` runs on your computer. `router`, `gemini`, `codex` and `claude` send what you give them to outside services: give them masked, public or diff-only input, and use `--private` for anything personal. The kit sends nothing anywhere except the model calls you make.

## License

MIT
