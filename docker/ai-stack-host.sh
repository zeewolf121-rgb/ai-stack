#!/usr/bin/env bash
# The `ai-stack` command on a Mac or Linux computer that uses the container.
# It runs the real command inside the ai-stack container, in the same project folder.
set -euo pipefail
conf="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/host.env"
[ -r "$conf" ] || { echo "ai-stack is not set up here. Run the setup wizard first."; exit 1; }
# shellcheck disable=SC1090
. "$conf"   # AI_STACK_PROJECTS, AI_STACK_CONTAINER
root="$(cd "$AI_STACK_PROJECTS" && pwd -P)"
here="$(pwd -P)"

case "${1:---help}" in
  setup|check|doctor|serve|_setkey|--help|-h) wd=/home/node ;;
  *)
    if [ "$here" = "$root" ]; then wd=/work
    elif [ "${here#"$root"/}" != "$here" ]; then wd="/work/${here#"$root"/}"
    else
      echo "ai-stack works on projects inside $root (the folder shared with the container)."
      echo "Open a project in that folder and run the command again."
      exit 1
    fi ;;
esac

[ "$(docker inspect -f '{{.State.Running}}' "$AI_STACK_CONTAINER" 2>/dev/null)" = true ] || {
  echo "The ai-stack container is not running. Start Docker; the container starts with it."; exit 1; }

opts=(exec -i)
[ -t 0 ] && [ -t 1 ] && opts+=(-t)
exec docker "${opts[@]}" -w "$wd" "$AI_STACK_CONTAINER" ai-stack "$@"
