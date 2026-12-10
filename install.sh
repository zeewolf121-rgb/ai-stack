#!/usr/bin/env bash
# Installs or updates ai-stack, then runs `ai-stack setup`.
#
#   curl -fsSL https://raw.githubusercontent.com/zeewolf121-rgb/ai-stack/main/install.sh | bash
#
# AI_STACK_DIR   where the kit goes (default ~/.ai-stack)
# AI_STACK_REPO  where it comes from (default the GitHub repository)
# AI_STACK_NO_SETUP=1  install only; run `ai-stack setup` yourself later
set -euo pipefail

REPO="${AI_STACK_REPO:-https://github.com/zeewolf121-rgb/ai-stack.git}"
DIR="${AI_STACK_DIR:-$HOME/.ai-stack}"
BIN="$HOME/.local/bin"

say() { printf '%s %s\n' "${2:-·}" "$1"; }
die() { say "$1" "✖"; exit 1; }

case "$(uname -s)" in
  Darwin) [ "$(uname -m)" = arm64 ] || die "On a Mac this kit needs Apple silicon (M1 or later)." ;;
  Linux) ;;
  *) die "Unsupported system. On Windows, install WSL (wsl --install) and run this inside it." ;;
esac

command -v git >/dev/null 2>&1 || die "git is missing. Install it (macOS: xcode-select --install; Linux: sudo apt install git), then run this again."

# Python 3.11 or newer (the kit uses tomllib and nothing else outside the standard library).
PY=""
for c in python3.14 python3.13 python3.12 python3.11 python3; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys; sys.exit(sys.version_info < (3, 11))' 2>/dev/null; then
    PY="$(command -v "$c")"; break
  fi
done
[ -n "$PY" ] || die "Python 3.11 or newer is needed. macOS: brew install python. Ubuntu 22.04: sudo apt install python3.11. Then run this again."

if [ -d "$DIR/.git" ]; then
  say "Updating the kit in $DIR"
  git -C "$DIR" pull --ff-only --quiet
else
  [ -e "$DIR" ] && die "$DIR exists and is not an ai-stack checkout. Move it, or set AI_STACK_DIR."
  say "Downloading the kit to $DIR"
  git clone --quiet --depth 1 "$REPO" "$DIR"
fi

# A small launcher, so the kit runs with the Python found above.
mkdir -p "$BIN"
rm -f "$BIN/ai-stack"   # may be an old symlink into a kit: never write through it
cat > "$BIN/ai-stack" <<EOF
#!/bin/sh
exec "$PY" "$DIR/ai-stack" "\$@"
EOF
chmod +x "$BIN/ai-stack"
say "Installed the ai-stack command in $BIN" "✔"

case ":$PATH:" in
  *":$BIN:"*) ;;
  *)
    rc="$HOME/.bashrc"; [ "$(basename "${SHELL:-bash}")" = zsh ] && rc="$HOME/.zshrc"
    if ! grep -qs 'ai-stack: PATH' "$rc"; then
      # shellcheck disable=SC2016  # written literally, expanded by the shell later
      printf '\nexport PATH="$HOME/.local/bin:$PATH"  # ai-stack: PATH\n' >> "$rc"
      say "Added $BIN to PATH in $rc (open a new terminal to use it)" "✔"
    fi
    export PATH="$BIN:$PATH" ;;
esac

if [ "${AI_STACK_NO_SETUP:-}" = 1 ]; then
  say "Next: ai-stack setup"
elif [ -r /dev/tty ] && (exec </dev/tty) 2>/dev/null; then
  say "Running ai-stack setup"
  exec "$BIN/ai-stack" setup </dev/tty
else
  say "No terminal to answer questions in. Next: ai-stack setup"
fi
