# ai-stack for Windows (Docker)

Everything runs inside Docker: the router (OmniRoute), Claude Code, Codex CLI, Gemini CLI, your sign-ins and your API keys. Windows itself gets only Docker Desktop, an optional Ollama for the local model, and an `ai-stack` command that passes your requests into the container.

## Install

Open **PowerShell** and run:

```powershell
irm https://raw.githubusercontent.com/zeewolf121-rgb/ai-stack/main/windows/install.ps1 | iex
```

Or download the repository as a zip, extract it, and double-click `windows\Setup-AIStack.cmd`. Windows SmartScreen may warn that the file is from the internet and unsigned: choose **More info**, then **Run anyway**.

## The questions

1. **Docker Desktop**: if it is missing, the wizard offers to install it (administrator permission, usually a restart). It is free for personal use, education and businesses under 250 employees and $10 million a year.
2. **Accounts**: Claude, ChatGPT (for Codex) and Google (for Gemini). For each one you don't have, it opens the sign-up page and waits. You can skip any of them.
3. **Two free API keys**: OpenRouter and NVIDIA NIM. Typed hidden and stored only in the container's private volume.
4. **The local model**: on this PC with Ollama (fastest, uses your graphics card), inside Docker (fully isolated, slower), or none. It suggests a model size from your memory.
5. **The projects folder** to share. The container sees only this folder.
6. **The weekly health check** time, and the router port.

Then it shows everything it will do and waits for your yes. After that it builds the container, downloads the local model, stores the keys, and opens the sign-ins one by one (each shows a link and a code to paste in your browser).

## Use

In a new terminal, inside a project in the shared folder:

```powershell
ai-stack init
ai-stack ask --role draft "Summarise this" --input notes.md
git diff | ai-stack ask --role review "First line APPROVE or REJECT"
ai-stack doctor
```

Other tools can use the router at `http://127.0.0.1:20128/v1`. It is published on this PC only, never on your network.

For long or unusual text, pipe it in or use `--input FILE` rather than typing it on the command line: the Windows command prompt changes characters such as `%`, `^` and `&`.

## Isolation

| The container can | The container cannot |
|---|---|
| Read and write the shared projects folder | See any other folder on the PC |
| Reach the internet (the models are online) | Be reached from your network: the router is bound to 127.0.0.1 |
| Reach Ollama on this PC, if you chose that | Install anything on Windows |

Sign-ins, keys, OmniRoute's data and the usage settings are in the Docker volume `ai-stack_home`.

## Run again, update, remove

```powershell
& "$env:LOCALAPPDATA\ai-stack\kit\windows\setup.ps1" -AnswersFile "$env:LOCALAPPDATA\ai-stack\answers.json"
```

runs the setup again without questions (use the install line above first to update the package). To remove it:

```powershell
& "$env:LOCALAPPDATA\ai-stack\kit\windows\setup.ps1" -Uninstall              # keeps sign-ins, keys and models
& "$env:LOCALAPPDATA\ai-stack\kit\windows\setup.ps1" -Uninstall -RemoveData  # deletes them too
```
