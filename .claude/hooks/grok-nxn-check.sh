#!/bin/bash
# .claude/hooks/grok-nxn-check.sh
# PostToolUse (Write|Edit) — ideas.md / references.md への書き込み後に
# Grok で n:n（読者視点）の簡易チェックを実施

INPUT=$(cat)
FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path')

# ideas.md または references.md 以外は無視
case "$FILE_PATH" in
  *ideas.md|*references.md) ;;
  *) exit 0 ;;
esac

BASENAME=$(basename "$FILE_PATH")

# Edit の場合はファイル全体を読む、Write の場合は content を使う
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

# .env から GROK_API_KEY を読み込む
ENV_FILE="${CLAUDE_PROJECT_DIR}/.env"
if [ -f "$ENV_FILE" ]; then
  GROK_API_KEY=$(grep '^GROK_API_KEY=' "$ENV_FILE" | head -1 | cut -d= -f2- | tr -d "'" | tr -d '"')
fi
if [ -z "$GROK_API_KEY" ]; then
  exit 0
fi

# 直近の変更部分を抽出（全体が長い場合は末尾2000文字に制限）
TRIMMED=$(printf '%s' "$CONTENT" | tail -c 2000)

# プロンプト構築
SYSTEM_PROMPT="あなたはAPC技術ブログのn:n（読者視点）チェッカーです。
ブログの素材（ideas.mdまたはreferences.md）を読み、以下の観点だけをチェックしてください。
問題がなければ「OK」とだけ答えてください。説明や補足は不要です。

チェック観点:
1. 特定の分野・企業・人物に限定しすぎていないか（外部の読者が共感できる抽象度か）
2. 論点に矛盾や飛躍がないか（n:nで読んだとき「なぜ？」が残らないか）
3. 一次情報と二次情報の区別が曖昧になっていないか

報告形式: 該当箇所の引用（10文字程度）→ 指摘内容。1行1件。問題なければ「OK」のみ"

# JSON エスケープ
ESCAPED_CONTENT=$(printf '%s' "$TRIMMED" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")
ESCAPED_SYSTEM=$(printf '%s' "$SYSTEM_PROMPT" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")

# Grok API 呼び出し（xAI OpenAI互換エンドポイント）
RESPONSE=$(curl -s --max-time 20 \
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

# レスポンス解析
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

# "OK" ならパス
if [ -z "$RESULT" ] || [ "$RESULT" = "OK" ]; then
  exit 0
fi

# 最終行がOKなら説明付きOK（パス）
LAST_LINE=$(echo "$RESULT" | tail -1 | tr -d '[:space:]*')
if [ "$LAST_LINE" = "OK" ]; then
  exit 0
fi

printf "Grok n:nチェック（%s）:\n%s" "$BASENAME" "$RESULT" >&2
exit 2
