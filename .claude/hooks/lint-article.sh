#!/bin/bash
# .claude/hooks/lint-article.sh
# PreToolUse (Write|Edit) — article.md への書き込み前にルール違反を検出

INPUT=$(cat)
FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path')

# article.md 以外は無視
if [[ "$FILE_PATH" != *"/article.md" ]]; then
  exit 0
fi

# Write の場合は content、Edit の場合は new_string を検査
CONTENT=$(echo "$INPUT" | jq -r '.tool_input.content // .tool_input.new_string // empty')
if [ -z "$CONTENT" ]; then
  exit 0
fi

# コードブロック外のテキストのみを検査対象にする
PROSE=$(echo "$CONTENT" | awk '/^```/{in_code=!in_code; next} !in_code{print}')

# Qiita記事かはてな記事かを判定（コードブロック外のみ検査）
IS_QIITA=false
if echo "$PROSE" | grep -q '@m_koshikawa'; then
  IS_QIITA=true
fi

ERRORS=""

# === はてなブログ固有のルール（Qiita記事ではスキップ） ===
if [ "$IS_QIITA" = false ]; then
  # 1. 太字の中にカギ括弧（はてなブログでレンダリング崩壊）
  if echo "$PROSE" | grep -qE '\*\*[^*]*[「」][^*]*\*\*'; then
    ERRORS="${ERRORS}\n- 太字+カギ括弧: はてなブログでレンダリングが崩れます。太字とカギ括弧を分離してください"
  fi

  # 2. [:contents] が最初の ## より後にある
  if echo "$CONTENT" | grep -q '^\[:contents\]'; then
    FIRST_H2_LINE=$(echo "$CONTENT" | grep -n '^## ' | head -1 | cut -d: -f1)
    CONTENTS_LINE=$(echo "$CONTENT" | grep -n '^\[:contents\]' | head -1 | cut -d: -f1)
    if [ -n "$FIRST_H2_LINE" ] && [ -n "$CONTENTS_LINE" ]; then
      if [ "$CONTENTS_LINE" -ge "$FIRST_H2_LINE" ]; then
        ERRORS="${ERRORS}\n- [:contents]位置: 導入文の後・最初の##セクションの直前に配置してください"
      fi
    fi
  fi

  # 3. はてなブログ記事でMermaid記法を使用
  if echo "$CONTENT" | grep -q '```mermaid'; then
    ERRORS="${ERRORS}\n- Mermaid記法: はてなブログではMermaid記法は使えません。テーブルか画像で表現してください"
  fi
fi

# === Qiita固有のルール ===
if [ "$IS_QIITA" = true ]; then
  # 3q-1. [:contents]はてな目次記法（Qiitaでは無効）
  if echo "$CONTENT" | grep -q '^\[:contents\]'; then
    ERRORS="${ERRORS}\n- [:contents]: はてなブログの目次記法です。Qiitaでは見出しから自動生成されるため削除してください"
  fi

  # 3q-2. Privateリポジトリへのリンク（ホワイトリスト方式）
  # 許可: 個人アカウント(apc-m-koshikawa)のリポジトリ
  # ブロック: それ以外のGitHubリポジトリURL（社内org等）
  GITHUB_URLS=$(echo "$PROSE" | grep -oE 'github\.com/[A-Za-z0-9_.-]+/' | grep -vE 'github\.com/apc-m-koshikawa/')
  if [ -n "$GITHUB_URLS" ]; then
    ERRORS="${ERRORS}\n- 非公開リポジトリの可能性: Qiita記事には個人の公開リポジトリ（apc-m-koshikawa）のみリンクできます。それ以外のGitHubリポジトリURLはPublicであることを確認してください"
  fi
fi

# === 共通ルール（両プラットフォーム） ===

# 4. 公開記事で役職表記が露出（references.mdは対象外、コードブロック外のみ）
if [[ "$FILE_PATH" != *"references.md" ]]; then
  if echo "$PROSE" | grep -qE '(部長|室長|マネージャー|リーダー|課長|上司|部下)'; then
    ERRORS="${ERRORS}\n- 役職表記: 公開記事では役職が分かる表現を避け「メンバー」と表記してください"
  fi
fi

# 5. 拡張子付きファイル名+全角括弧でリンク誤認（CLAUDE.md（説明）等がURLリンクになる）
if echo "$PROSE" | grep -qE '\.\w+（'; then
  ERRORS="${ERRORS}\n- ファイル名+括弧: 拡張子の直後に全角括弧があるとMarkdownがリンクと誤認します。バッククォートで囲んでください（例: \`CLAUDE.md\`（説明））"
fi

# 6. 技術スタック名の略称チェック（コードブロック外のみ）
if echo "$PROSE" | grep -iE '(^|[^A-Za-z])(Copilot CLI|Copilot Chat)([^A-Za-z]|$)' | grep -ivq 'GitHub Copilot'; then
  ERRORS="${ERRORS}\n- 正式名称: 「GitHub Copilot CLI」「GitHub Copilot Chat」のようにフル名称を使用してください"
fi

if [ -n "$ERRORS" ]; then
  printf "記事リンターが問題を検出しました:%b" "$ERRORS" >&2
  exit 2
fi

exit 0
