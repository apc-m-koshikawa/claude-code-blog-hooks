#!/bin/bash
# .claude/hooks/guard-commit.sh
# PreToolUse (Bash) — git commit 時の安全チェック

INPUT=$(cat)
COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command')

# git commit 以外は無視
if ! echo "$COMMAND" | grep -q 'git commit'; then
  exit 0
fi

ERRORS=""

# 1. Co-Authored-By にCLIエージェント名が含まれていないか
if echo "$COMMAND" | grep -iE 'Co-Authored-By.*Claude' > /dev/null 2>&1; then
  ERRORS="${ERRORS}\n- Co-Authored-By禁止: CLAUDE.mdルールにより、コミットにCLIエージェント名を入れないでください"
fi

# 2. .env や機密ファイルがステージングされていないか
STAGED=$(git diff --cached --name-only 2>/dev/null)
if echo "$STAGED" | grep -qE '(^\.env$|\.env\.|credentials|secret)'; then
  ERRORS="${ERRORS}\n- 機密ファイル検出: .env等の機密ファイルがステージングされています。git reset HEAD で除外してください"
fi

if [ -n "$ERRORS" ]; then
  printf "コミットガードが問題を検出しました:%b" "$ERRORS" >&2
  exit 2
fi

exit 0
