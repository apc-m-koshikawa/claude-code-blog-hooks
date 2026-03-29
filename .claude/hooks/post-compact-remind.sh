#!/bin/bash
# .claude/hooks/post-compact-remind.sh
# SessionStart (compact) — 圧縮後に重要ルールを再注入

cat <<'EOF'
{
  "additionalContext": "【圧縮後リマインド】ブログ執筆の必須ルール:\n- 太字の中にカギ括弧（「」）を含めない（はてなブログのレンダリング崩壊）\n- [:contents]は導入文の後・最初の##セクションの直前に配置\n- 公開記事では人名を全て「メンバー」と表記（references.mdは実名OK）\n- Qiitaの$は\\$にエスケープ（TeX数式記法回避）\n- フッターはtemplates/acs-footer_SAT.mdを末尾に配置\n- 技術スタック名は必ず正式名称（例: GitHub Copilot CLI）\n- はてなブログではMermaid記法不可（テーブルか画像で）\n- Co-Authored-ByにCLIエージェント名を入れない\n- 体験→言語化→エビデンスの順序を守る"
}
EOF
exit 0
