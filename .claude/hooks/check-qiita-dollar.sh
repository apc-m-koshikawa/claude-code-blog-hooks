#!/bin/bash
# .claude/hooks/check-qiita-dollar.sh
# PostToolUse (Write|Edit) — Qiita記事の$未エスケープを警告

INPUT=$(cat)
FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path')

if [[ "$FILE_PATH" != *"/article.md" ]]; then
  exit 0
fi

# ファイルが存在しなければスキップ
if [ ! -f "$FILE_PATH" ]; then
  exit 0
fi

# Qiita記事かどうか判定（@m_koshikawa が含まれる）
if ! grep -q '@m_koshikawa' "$FILE_PATH"; then
  exit 0
fi

# コードブロック外の未エスケープ $数字 を検出（簡易版）
# awk でコードブロック内を除外
UNESCAPED=$(awk '
  /^```/ { in_code = !in_code; next }
  !in_code && /[^\\]\$[0-9]/ { print NR": "$0 }
  !in_code && /^\$[0-9]/ { print NR": "$0 }
' "$FILE_PATH")

if [ -n "$UNESCAPED" ]; then
  # JSON安全にエスケープ
  ESCAPED=$(echo "$UNESCAPED" | head -5 | sed 's/"/\\"/g' | tr '\n' ' ')
  echo "{\"additionalContext\": \"Qiita記事で未エスケープの\$を検出しました。TeX数式記法として解釈されるため \\\\\\$にエスケープしてください: ${ESCAPED}\"}"
fi

exit 0
