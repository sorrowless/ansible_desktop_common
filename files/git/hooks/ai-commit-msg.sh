#!/usr/bin/env bash
# Generate a commit message draft via `cursor agent` and write it into $1.
# Intended for git prepare-commit-msg (repo .githooks or global core.hooksPath).
#
# Invokes: /usr/local/bin/cursor agent -p ...
# (override with CURSOR_BIN / CURSOR_AGENT)
#
# Env:
#   SKIP_AI_COMMIT=1       — skip generation
#   CURSOR_BIN             — cursor launcher (default: /usr/local/bin/cursor)
#   CURSOR_COMMIT_MODEL    — model id (default: composer-2.5-fast)
#   AI_COMMIT_MAX_DIFF     — max staged-diff bytes (default: 900000)
set -euo pipefail

MSG_FILE="${1:-}"
SOURCE="${2:-}"

case "${SOURCE}" in
  message|merge|squash|commit) exit 0 ;;
esac

if [ "${SKIP_AI_COMMIT:-0}" = "1" ]; then
  exit 0
fi

if [ -z "$MSG_FILE" ]; then
  exit 0
fi

if grep -qE '^[^#[:space:]]' "$MSG_FILE" 2>/dev/null; then
  exit 0
fi

if git diff --cached --quiet 2>/dev/null; then
  exit 0
fi

CURSOR_BIN="${CURSOR_BIN:-/usr/local/bin/cursor}"
MODEL="${CURSOR_COMMIT_MODEL:-composer-2.5-fast}"
MAX_DIFF="${AI_COMMIT_MAX_DIFF:-120000}"

DIFF_BYTES="$(git diff --cached | wc -c | tr -d '[:space:]')"

if [ "$DIFF_BYTES" -gt "$MAX_DIFF" ]; then
  echo "ai-commit-msg: коммит слишком большой (${DIFF_BYTES} байт, лимит ${MAX_DIFF}). Черновик не сгенерирован." >&2

  if [ -r /dev/tty ] && [ -w /dev/tty ]; then
    # Countdown 10..1; Space opens the commit editor immediately.
    # `read -t` is only inside `if` so timeout does not trip `set -e`.
    for i in 10 9 8 7 6 5 4 3 2 1; do
      printf '\rai-commit-msg: открытие редактора через %2d… (пробел — сразу) ' "$i" >/dev/tty
      if IFS= read -r -n 1 -t 1 key </dev/tty; then
        if [ "$key" = " " ]; then
          break
        fi
      fi
    done
    printf '\rai-commit-msg: открытие редактора…%-40s\n' '' >/dev/tty
  else
    sleep 5
  fi

  exit 0
fi

if [ ! -x "$CURSOR_BIN" ] && ! command -v "$CURSOR_BIN" >/dev/null 2>&1; then
  echo "ai-commit-msg: cursor not found at ${CURSOR_BIN}; continuing without a draft." >&2
  exit 0
fi

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
STAT="$(git diff --cached --stat)"
LOG="$(git log -8 --oneline 2>/dev/null || true)"
DIFF="$(git diff --cached)"

PROMPT="$(cat <<EOF
You are writing a git commit message. Output ONLY the commit message text.
No markdown fences, no preamble, no trailing explanation.

Format:
1) Subject line: imperative mood, ≤72 characters. Prefer Conventional Commits
   (feat/fix/docs/refactor/chore/ci/build/test/perf/style) when it fits.
2) Blank line.
3) Body: 2–6 short lines on what changed and why (not a file dump).
4) Blank line.
5) Changelog section exactly like:

Changelog:
- Added: ...
- Changed: ...
- Fixed: ...
- Removed: ...

Include only the bullet types that apply. Prefer Keep-a-Changelog / semver-minded wording.
Match the style of recent commits when reasonable.

Recent commits:
${LOG}

Diffstat:
${STAT}

Staged diff:
${DIFF}
EOF
)"

echo "analyzing commit contents…" >&2

ERR_FILE="$(mktemp -t ai-commit-msg.XXXXXX)"
cleanup() { rm -f "$ERR_FILE"; }
trap cleanup EXIT

# `cursor agent` is the supported entrypoint (routes to the agent CLI).
# --mode ask: do not edit the working tree
# --trust: skip workspace trust prompts in headless hooks
set +e
OUT="$("$CURSOR_BIN" agent -p --trust --mode ask --model "$MODEL" \
  --output-format text --workspace "$REPO_ROOT" "$PROMPT" 2>"$ERR_FILE")"
STATUS=$?
set -e

if [ "$STATUS" -ne 0 ] || [ -z "${OUT//[[:space:]]/}" ]; then
  echo "ai-commit-msg: generation failed (exit ${STATUS}); opening editor with empty draft." >&2
  if [ -s "$ERR_FILE" ]; then
    sed 's/^/ai-commit-msg: /' "$ERR_FILE" >&2 || true
  fi
  exit 0
fi

CLEAN="$(printf '%s\n' "$OUT" | sed -e '/^```/d')"

{
  printf '%s\n' "$CLEAN"
  printf '\n'
  grep -E '^#' "$MSG_FILE" 2>/dev/null || true
} >"${MSG_FILE}.ai-tmp"
mv "${MSG_FILE}.ai-tmp" "$MSG_FILE"

echo "ai-commit-msg: draft ready — review/edit in \$EDITOR, then save to commit." >&2
exit 0
