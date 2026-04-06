#!/bin/bash
# .claude/hooks/grok-article-review.sh
# PostToolUse (Write|Edit) — article.md への書き込み後に
# Grok が読者視点でレビュー（n:n目線の矛盾・飛躍・押しつけチェック）

INPUT=$(cat)
FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path')

# article.md 以外は無視
if [[ "$FILE_PATH" != *"/article.md" ]]; then
  exit 0
fi

# Edit の場合はファイル全体を読む
TOOL_NAME=$(echo "$INPUT" | jq -r '.tool_name // empty')
if [ "$TOOL_NAME" = "Edit" ]; then
  if [ -f "$FILE_PATH" ]; then
    CONTENT=$(cat "$FILE_PATH")
  else
    exit 0
  fi
else
  CONTENT=$(echo "$INPUT" | jq -r '.tool_input.content // empty')
fi
if [ -z "$CONTENT" ]; then
  exit 0
fi

# コードブロックとフッターを除去
PROSE=$(echo "$CONTENT" | awk '/^```/{in_code=!in_code; next} !in_code{print}' | awk '/^## ACS 事業部のご紹介/{exit} {print}')
if [ -z "$PROSE" ]; then
  exit 0
fi

# .env から GROK_API_KEY を読み込む
ENV_FILE="${CLAUDE_PROJECT_DIR}/.env"
if [ -f "$ENV_FILE" ]; then
  GROK_API_KEY=$(grep '^GROK_API_KEY=' "$ENV_FILE" | head -1 | cut -d= -f2- | tr -d "'" | tr -d '"')
fi
if [ -z "$GROK_API_KEY" ]; then
  exit 0
fi

# 長い記事は末尾3000文字に制限
TRIMMED=$(printf '%s' "$PROSE" | tail -c 3000)

SYSTEM_PROMPT="あなたは技術ブログの読者視点レビュアーです。
筆者ではなく、初めてこの記事を読む外部エンジニアの立場でチェックしてください。
問題がなければ「OK」とだけ答えてください。

チェック観点:
1. 読者が「なぜ？」と感じる論理の飛躍や矛盾がないか
2. 特定の分野・人物に限定しすぎて共感できない箇所がないか
3. 上から目線・説教臭い表現がないか
4. 主語や目的語が省略されて意味が曖昧な文がないか
5. 口調が強すぎる箇所がないか（「うんざり」「少なすぎる」「〜すべき」等の断定・否定が攻撃的に読める場合は指摘する。技術ブログとして冷静で建設的なトーンが適切）

絶対に守ること:
- 「OK」か指摘のどちらかだけ返す。説明・補足・感想は不要
- 最大3件まで。重要度の高い順に

報告形式: 該当箇所の引用（10文字程度）→ 指摘内容。1行1件。問題なければ「OK」のみ"

ESCAPED_CONTENT=$(printf '%s' "$TRIMMED" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")
ESCAPED_SYSTEM=$(printf '%s' "$SYSTEM_PROMPT" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")

RESPONSE=$(curl -s --max-time 25 \
  -H "Authorization: Bearer ${GROK_API_KEY}" \
  -H "Content-Type: application/json" \
  -d "{
    \"model\": \"grok-3-mini\",
    \"messages\": [
      {\"role\": \"system\", \"content\": ${ESCAPED_SYSTEM}},
      {\"role\": \"user\", \"content\": ${ESCAPED_CONTENT}}
    ],
    \"max_tokens\": 512,
    \"temperature\": 0.3
  }" \
  https://api.x.ai/v1/chat/completions 2>/dev/null)

if [ -z "$RESPONSE" ]; then
  exit 0
fi

RESULT=$(echo "$RESPONSE" | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    text = data['choices'][0]['message']['content'].strip()
    print(text)
except:
    print('OK')
" 2>/dev/null)

if [ -z "$RESULT" ] || [ "$RESULT" = "OK" ]; then
  exit 0
fi

LAST_LINE=$(echo "$RESULT" | tail -1 | tr -d '[:space:]*')
if [ "$LAST_LINE" = "OK" ]; then
  exit 0
fi

printf "Grok読者レビュー:\n%s" "$RESULT" >&2
exit 2
