#!/bin/bash
# .claude/hooks/lint-article.sh
# PostToolUse (Write|Edit) — article.md への書き込み後にルール違反を検出

INPUT=$(cat)
FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path')

# article.md 以外は無視
if [[ "$FILE_PATH" != *"/article.md" ]]; then
  exit 0
fi

# Write の場合は content、Edit の場合はファイル全体を読む
# Edit は差分しか渡されないため、Qiita判定やファイル全体の検査が正しくできない
TOOL_NAME=$(echo "$INPUT" | jq -r '.tool_name // empty')
if [ "$TOOL_NAME" = "Edit" ]; then
  # Edit後のファイル全体を検査対象にする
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

  # 2b. はてなブログ記事でQiita向けの\$エスケープが残っている
  if echo "$PROSE" | grep -qF '\$'; then
    ERRORS="${ERRORS}\n- Qiita用エスケープ: はてなブログ記事に \\\\\\$ が残っています。はてなブログではエスケープ不要なので \\$ を \$ に戻してください"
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

# 4b. 文字化け（U+FFFD replacement character）チェック
if printf '%s' "$CONTENT" | LC_ALL=C grep -q $'\xef\xbf\xbd'; then
  ERRORS="${ERRORS}\n- 文字化け: 置換文字（U+FFFD）が含まれています。該当箇所を修正してください"
fi

# 4m. Mermaid内の \n チェック（<br/>を使うべき）
MERMAID_BLOCKS=$(echo "$CONTENT" | awk '/^```mermaid/{in_m=1; next} /^```/{if(in_m) in_m=0; next} in_m{print}')
if [ -n "$MERMAID_BLOCKS" ]; then
  if echo "$MERMAID_BLOCKS" | grep -qF '\n'; then
    ERRORS="${ERRORS}\n- Mermaid記法: \\\\nはレンダラーにより動作が異なります。改行には<br/>を使用してください"
  fi
fi

# 4c. 文末の常体チェック（です・ます調に統一）
# 「。」で終わる文のうち、です・ます調でないものを検出
# 引用（> ）行、リスト（- ）行、見出し（# ）行はスキップ
JOTAI_LINES=$(echo "$PROSE" | grep -vE '^(>|\s*-|\s*#|$)' | grep -E '。\s*$' | grep -vE '(です|ます|ません|ませんか|でした|ました|ください|ましょう|でしょうか|でしょう)。')
if [ -n "$JOTAI_LINES" ]; then
  SAMPLE=$(echo "$JOTAI_LINES" | head -1 | sed 's/^[[:space:]]*//' | cut -c1-40)
  ERRORS="${ERRORS}\n- 文体の揺れ: 常体（だ・である調）の文末があります。「です・ます」調に統一してください（例: 「${SAMPLE}...」）"
fi

# 4. 公開記事で役職表記が露出（references.mdは対象外、コードブロック外のみ）
if [[ "$FILE_PATH" != *"references.md" ]]; then
  if echo "$PROSE" | grep -qE '(部長|室長|マネージャー|リーダー|課長|上司|部下)'; then
    ERRORS="${ERRORS}\n- 役職表記: 公開記事では役職が分かる表現を避け「メンバー」と表記してください"
  fi
fi

# 5. 禁則処理: 句読点の直後に閉じ括弧（。）、。」、、）、、」）
if echo "$PROSE" | grep -qE '[。、][）」\)]'; then
  ERRORS="${ERRORS}\n- 禁則処理: 句読点（。、）の直後に閉じ括弧（）」）が来ています。句読点を削除してください"
fi

# 6. 拡張子付きファイル名+全角括弧でリンク誤認（CLAUDE.md（説明）等がURLリンクになる）
if echo "$PROSE" | grep -qE '\.\w+（'; then
  ERRORS="${ERRORS}\n- ファイル名+括弧: 拡張子の直後に全角括弧があるとMarkdownがリンクと誤認します。バッククォートで囲んでください（例: \`CLAUDE.md\`（説明））"
fi

# 7. 「## お知らせ」が残っていないか（廃止済み見出し）
if echo "$CONTENT" | grep -qE '^## お知らせ\s*$'; then
  ERRORS="${ERRORS}\n- 廃止済み見出し: 「## お知らせ」は不要です。削除してください"
fi

# 8. 「## 参考」セクションがあるか（フッター前に必須）
if ! echo "$CONTENT" | grep -qE '^## 参考'; then
  ERRORS="${ERRORS}\n- 参考セクション未配置: フッターの前に「## 参考」セクションを配置してください"
fi

# 9. 技術スタック名の略称チェック（コードブロック外のみ）
if echo "$PROSE" | grep -iE '(^|[^A-Za-z])(Copilot CLI|Copilot Chat)([^A-Za-z]|$)' | grep -ivq 'GitHub Copilot'; then
  ERRORS="${ERRORS}\n- 正式名称: 「GitHub Copilot CLI」「GitHub Copilot Chat」のようにフル名称を使用してください"
fi

if [ -n "$ERRORS" ]; then
  printf "記事リンターが問題を検出しました:%b" "$ERRORS" >&2
  exit 2
fi

exit 0
