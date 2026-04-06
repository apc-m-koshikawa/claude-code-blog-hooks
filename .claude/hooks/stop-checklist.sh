#!/bin/bash
# .claude/hooks/stop-checklist.sh
# Stop — 記事執筆セッションの終了前チェック

INPUT=$(cat)

# stop_hook_active なら無限ループ防止
if [ "$(echo "$INPUT" | jq -r '.stop_hook_active')" = "true" ]; then
  exit 0
fi

CWD=$(echo "$INPUT" | jq -r '.cwd')

# ブログリポジトリでなければスキップ
if [[ "$CWD" != *"/Projects/work/blog"* ]]; then
  exit 0
fi

# 現在編集中の article.md を探す（直近30分以内に変更のあるもの）
RECENT_ARTICLE=$(find "$CWD" -name "article.md" -mmin -30 -type f 2>/dev/null | head -1)

if [ -z "$RECENT_ARTICLE" ]; then
  exit 0  # 記事執筆セッションではない
fi

ARTICLE_DIR=$(dirname "$RECENT_ARTICLE")
FOLDER_NAME=$(basename "$ARTICLE_DIR")

# published.md に既に登録済みならスキップ（公開済み記事）
if [ -f "$CWD/published.md" ] && grep -q "$FOLDER_NAME" "$CWD/published.md" 2>/dev/null; then
  exit 0
fi

# Qiita記事かはてな記事かを判定（コードブロック外のみ検査）
IS_QIITA=false
PROSE_CONTENT=$(awk '/^```/{in_code=!in_code; next} !in_code{print}' "$RECENT_ARTICLE" 2>/dev/null)
if echo "$PROSE_CONTENT" | grep -q '@m_koshikawa'; then
  IS_QIITA=true
fi

CHECKLIST=""

# 1. references.md が存在するか（両プラットフォーム共通）
if [ ! -f "$ARTICLE_DIR/references.md" ]; then
  CHECKLIST="${CHECKLIST}\n- [ ] references.md が未作成です"
fi

# 2. フッターテンプレートが含まれているか（はてなブログのみ）
if [ "$IS_QIITA" = false ]; then
  if ! grep -q 'ACS 事業部のご紹介' "$RECENT_ARTICLE" 2>/dev/null; then
    CHECKLIST="${CHECKLIST}\n- [ ] フッター（お知らせセクション）が未配置です"
  fi
fi

# 3. ideas.md にこの記事フォルダが反映されているか（両プラットフォーム共通）
if ! grep -q "$FOLDER_NAME" "$CWD/ideas.md" 2>/dev/null; then
  CHECKLIST="${CHECKLIST}\n- [ ] ideas.md にこの記事フォルダ（${FOLDER_NAME}）が未登録です"
fi

if [ -n "$CHECKLIST" ]; then
  PLATFORM="はてなブログ"
  if [ "$IS_QIITA" = true ]; then
    PLATFORM="Qiita"
  fi
  REASON=$(printf "記事「%s」（%s）のやり残しチェック:%b" "$FOLDER_NAME" "$PLATFORM" "$CHECKLIST" | sed 's/"/\\"/g' | tr '\n' ' ')
  echo "{\"decision\": \"block\", \"reason\": \"${REASON}\"}"
fi

exit 0
