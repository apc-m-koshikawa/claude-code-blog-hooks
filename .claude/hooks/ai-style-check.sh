#!/bin/bash
# .claude/hooks/ai-style-check.sh
# PostToolUse (Write|Edit) — article.md への書き込み後にAI（Sonnet）で文体チェック

INPUT=$(cat)
FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path')

# article.md 以外は無視
if [[ "$FILE_PATH" != *"/article.md" ]]; then
  exit 0
fi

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

# コードブロックを除去してプロ―ズのみ抽出
PROSE=$(echo "$CONTENT" | awk '/^```/{in_code=!in_code; next} !in_code{print}')
if [ -z "$PROSE" ]; then
  exit 0
fi

# .env から ANTHROPIC_API_KEY を読み込む
ENV_FILE="${CLAUDE_PROJECT_DIR}/.env"
if [ -f "$ENV_FILE" ]; then
  ANTHROPIC_API_KEY=$(grep '^ANTHROPIC_API_KEY=' "$ENV_FILE" | head -1 | cut -d= -f2- | tr -d "'" | tr -d '"')
fi
if [ -z "$ANTHROPIC_API_KEY" ]; then
  # APIキーがなければスキップ（エラーにはしない）
  exit 0
fi

# プロンプト構築
SYSTEM_PROMPT="日本語ブログの文体チェッカーです。明確なルール違反だけを報告してください。問題がなければ「OK」とだけ答えてください。

絶対に守ること:
- 「OK」か違反報告のどちらかだけを返す。説明・補足・感想は一切不要
- 微妙な改善提案や好みの問題は報告しない。迷ったら報告しない
- 1回の報告は最大3件まで。それ以上あっても重要な3件に絞る

スキップ対象: 引用（>行）、「」内の他者の発言、見出し（##）、リスト（-）、コード

ルール:
1. 地の文が常体（「〜する。」「〜ある。」「〜ない。」「〜った。」「〜れた。」）で終わっている → 違反
2. 同じ概念に異なる表記が混在（例: 200ドル と \$200）→ 違反
3. 名詞が助詞なしで直接連結し明らかに不自然（例: 無駄消費）→ 違反

報告形式: 「該当箇所10文字」→「修正案」のみ"

# JSON エスケープ
ESCAPED_PROSE=$(printf '%s' "$PROSE" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")

# Haiku API 呼び出し（タイムアウト15秒）
RESPONSE=$(curl -s --max-time 15 \
  -H "x-api-key: ${ANTHROPIC_API_KEY}" \
  -H "anthropic-version: 2023-06-01" \
  -H "content-type: application/json" \
  -d "{
    \"model\": \"claude-sonnet-4-6\",
    \"max_tokens\": 512,
    \"messages\": [{
      \"role\": \"user\",
      \"content\": ${ESCAPED_PROSE}
    }],
    \"system\": $(printf '%s' "$SYSTEM_PROMPT" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")
  }" \
  https://api.anthropic.com/v1/messages 2>/dev/null)

# レスポンス解析
if [ -z "$RESPONSE" ]; then
  # APIタイムアウトやネットワークエラーはスキップ
  exit 0
fi

RESULT=$(echo "$RESPONSE" | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    if 'content' in data and len(data['content']) > 0:
        print(data['content'][0]['text'])
    else:
        print('OK')
except:
    print('OK')
" 2>/dev/null)

# "OK" を含む（問題なし判定）ならパス、それ以外は警告
if [ -n "$RESULT" ] && ! echo "$RESULT" | grep -qi '^\*\*OK\*\*$\|^OK$'; then
  # 結末が OK で終わっている場合もパス
  LAST_LINE=$(echo "$RESULT" | tail -1 | tr -d '[:space:]*')
  if [ "$LAST_LINE" = "OK" ]; then
    exit 0
  fi
  printf "AI文体チェック（Sonnet）:\n%s" "$RESULT" >&2
  exit 2
fi

exit 0
