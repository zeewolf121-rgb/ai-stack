# How this project uses AI models

This project uses the free-first method: free and local models do the routine work, Claude is kept for judgment, and every call is logged. The models are set up once per computer by `ai-stack setup`; this project's choices live in `.ai/stack.toml`.

## Ask a model

```bash
ai-stack ask --role draft "Rewrite this facts report for the owner" --input facts.md
```

| Role | Tries, in order | Use it for |
|---|---|---|
| `draft` | local → router → claude | rewriting, summarising, explaining a facts block |
| `second-opinion` | gemini → router → local | an independent view; masked or public data only |
| `review` | codex → claude | reviewing a diff; the first line must be APPROVE or REJECT |
| `plan` | claude | decisions, plans and code |
| `private` | local | anything that must not leave this computer |

The answer goes to standard output; the model that served it goes to standard error. The exit code is 0 when some engine gave a usable answer, 1 when all of them failed.

## Rules for agents working in this project

1. **Compute in code, not in a model.** Scripts build numbers and facts; a model only rewrites or judges a short facts block. Never send raw logs when a summary will do.
2. **Use the cheapest role that can do the job.** `draft` before `plan`. Call Claude for decisions, code and reviews, not for rewriting.
3. **Mind what each model sees.** `local` never leaves this computer. `router`, `gemini` and `codex` are outside services: send them masked, public or diff-only input. Use `--private` (or the `private` role) for anything personal.
4. **Give reviewers only the diff.** `review` runs Codex read-only in an empty folder.
5. **Keep fixed instructions first and changing data last** in long prompts, and keep Claude runs short.
6. **Check answers before using them.** `ai-stack ask` already rejects empty and error answers and falls back; scripts should still check the shape they need (`--min-chars`).
7. **Look at the usage log weekly:** `ai-stack usage`.

## Files

- `.ai/stack.toml`: roles, chains and time limits for this project
- `.ai/usage/<date>.jsonl`: one line per model call (not committed)
