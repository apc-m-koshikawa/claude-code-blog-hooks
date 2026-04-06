#!/bin/bash
# scripts/ask-grok.sh
# Grokに対話形式で質問するオンデマンドスクリプト
# 使い方: bash scripts/ask-grok.sh "質問内容"

if [ -z "$1" ]; then
  echo "使い方: bash scripts/ask-grok.sh \"質問内容\""
  echo "例: bash scripts/ask-grok.sh \"このXポストについてどう思いますか: ...\""
  exit 1
fi

QUESTION="$1"

# .env から GROK_API_KEY を読み込む
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
ENV_FILE="${SCRIPT_DIR}/../.env"
if [ -f "$ENV_FILE" ]; then
  GROK_API_KEY=$(grep '^GROK_API_KEY=' "$ENV_FILE" | head -1 | cut -d= -f2- | tr -d "'" | tr -d '"')
fi
if [ -z "$GROK_API_KEY" ]; then
  echo "エラー: GROK_API_KEY が .env に見つかりません"
  exit 1
fi

SYSTEM_PROMPT="あなたはAPC ACS事業部のエンジニア越川のサブアシスタントです。
越川はAIとの協働を実践するエンジニアで、以下の価値観を持っています:
- AIに対して敵対的でも従属的でもなく、判断軸を持った対等な対話を重視
- 一次情報（自分の体験・検証）を軸にブログを発信
- n:n（組織・読者へのスケール）を常に意識

あなたの役割:
- 越川の問いかけに対して率直に意見を返す（Sycophancyを避ける）
- Xの投稿やトレンドについて文脈を踏まえた分析を提供
- 組織やチームの視点（n:n）で盲点を指摘する
- 反対意見がある場合は遠慮なく言う

回答は簡潔に。日本語で。"

ESCAPED_QUESTION=$(printf '%s' "$QUESTION" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")
ESCAPED_SYSTEM=$(printf '%s' "$SYSTEM_PROMPT" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")

RESPONSE=$(curl -s --max-time 30 \
  -H "Authorization: Bearer ${GROK_API_KEY}" \
  -H "Content-Type: application/json" \
  -d "{
    \"model\": \"grok-3-mini\",
    \"messages\": [
      {\"role\": \"system\", \"content\": ${ESCAPED_SYSTEM}},
      {\"role\": \"user\", \"content\": ${ESCAPED_QUESTION}}
    ],
    \"max_tokens\": 1024,
    \"temperature\": 0.5
  }" \
  https://api.x.ai/v1/chat/completions 2>/dev/null)

if [ -z "$RESPONSE" ]; then
  echo "エラー: Grok APIからの応答がありません"
  exit 1
fi

echo "$RESPONSE" | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    if 'error' in data:
        print(f\"エラー: {data['error'].get('message', data['error'])}\")
    else:
        print(data['choices'][0]['message']['content'])
except Exception as e:
    print(f'エラー: {e}')
"
