# Claude Code Blog Hooks

AI コーディングツールの hooks 機能を使って、技術ブログ執筆の品質を**3層**で担保するシェルスクリプト集です。

1. **grep リンター** — 正規表現による即座のパターン検出（API不要・全員向け）
2. **AI 文体チェック（Sonnet）** — 文体・表記揺れ・助詞の検出（Anthropic API キー必要）
3. **Grok 読者レビュー** — n:n目線の矛盾・口調・飛躍の検出（xAI API キー必要）

Claude Code 向けに書かれていますが、**同様の hooks 機構は GitHub Copilot CLI、Cursor、Windsurf にも搭載されています**。各ツールの設定方法を本 README にまとめています。

詳細な解説は以下の記事をご覧ください。

- [AIのルール遵守は確率的、hooksは決定論的 — ハーネスの2つのレイヤー（APC技術ブログ）](https://techblog.ap-com.co.jp/entry/2026/03/30/093000)

## Hooks 一覧

### Layer 1: grep リンター（API不要）

| hook | イベント | 何を防ぐか |
|---|---|---|
| `lint-article.sh` | PostToolUse（Write/Edit後） | 文体の揺れ（常体混在）、太字+カギ括弧、[:contents]位置、Mermaid誤用、`\n`混入、`\$`エスケープ残留、Privateリポジトリリンク、役職表記、技術名の略称、禁則処理（句読点+閉じ括弧）、文字化け（U+FFFD）、`## お知らせ`残留、`## 参考`未配置 |
| `guard-commit.sh` | PreToolUse（git commit前） | Co-Authored-By混入、機密ファイルのステージング |
| `check-qiita-dollar.sh` | PostToolUse（Write/Edit後） | Qiita記事の`$`未エスケープ |
| `stop-checklist.sh` | Stop（セッション終了前） | `references.md` 未作成、フッター未配置、`ideas.md` 未更新 |
| `post-compact-remind.sh` | SessionStart（圧縮後） | コンテキスト圧縮による必須ルールの消失 |

### Layer 2: AI 文体チェック（Anthropic API 必要）

| hook | イベント | 何を防ぐか |
|---|---|---|
| `ai-style-check.sh` | PostToolUse（Write/Edit後） | grep では拾えない文体の揺れ、表記揺れ、名詞の直接連結。Sonnet 4.6 を使用 |

### Layer 3: Grok 読者レビュー（xAI API 必要）

| hook | イベント | 何を防ぐか |
|---|---|---|
| `grok-nxn-check.sh` | PostToolUse（Write/Edit後） | `ideas.md` / `references.md` の n:n目線チェック（特定分野への限定、論点の矛盾、一次/二次情報の混同） |
| `grok-article-review.sh` | PostToolUse（Write/Edit後） | 記事本文の読者視点レビュー（論理の飛躍、上から目線、説教臭い表現、口調が強すぎる箇所） |

### オンデマンドスクリプト

| スクリプト | 用途 |
|---|---|
| `scripts/ask-grok.sh` | Grok に対話形式で質問する。`bash scripts/ask-grok.sh "質問"` で実行 |

## セットアップ

### 必須（Layer 1 のみ）

```
your-project/
├── .claude/
│   ├── hooks/
│   │   ├── lint-article.sh
│   │   ├── guard-commit.sh
│   │   ├── check-qiita-dollar.sh
│   │   ├── stop-checklist.sh
│   │   └── post-compact-remind.sh
│   └── settings.json
└── ...
```

API キーなしで全てのgrepリンターが動作します。

### オプション（Layer 2 + 3）

`.env` に以下を追加すると、AIチェックが有効になります。

```
ANTHROPIC_API_KEY=sk-ant-...   # Layer 2: Sonnet 文体チェック
GROK_API_KEY=xai-...           # Layer 3: Grok 読者レビュー
```

API キーがない場合、該当するhookは自動的にスキップされます（エラーにはなりません）。

## ツール別セットアップ

### Claude Code

設定ファイル: `.claude/settings.json`

同梱の `settings.json` をそのまま使えます。主要な設定:

- `PreToolUse`: `guard-commit.sh`（git commit 前のブロック）
- `PostToolUse`: `lint-article.sh` → `check-qiita-dollar.sh` → `ai-style-check.sh` → `grok-nxn-check.sh` → `grok-article-review.sh`
- `Stop`: `stop-checklist.sh`
- `SessionStart`: `post-compact-remind.sh`

---

### GitHub Copilot CLI

設定ファイル: `.github/hooks/hooks.json`（リポジトリのデフォルトブランチに配置）

```json
{
  "version": 1,
  "hooks": {
    "preToolUse": [
      {
        "type": "command",
        "bash": "bash .github/hooks/lint-article.sh",
        "timeoutSec": 30
      }
    ],
    "postToolUse": [
      {
        "type": "command",
        "bash": "bash .github/hooks/check-qiita-dollar.sh",
        "timeoutSec": 30
      }
    ]
  }
}
```

- **ブロック方法**: stdout に `{"permissionDecision": "deny", "permissionDecisionReason": "理由"}` を出力（exit code ではなく JSON レスポンスで制御）
- **イベント**: `sessionStart`, `sessionEnd`, `userPromptSubmitted`, `preToolUse`, `postToolUse`, `errorOccurred`
- **ドキュメント**: [Hooks Configuration Reference](https://docs.github.com/en/copilot/reference/hooks-configuration) / [Using Hooks with Copilot CLI](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/use-hooks)

---

### Cursor（v1.7+）

設定ファイル: `.cursor/hooks.json`（プロジェクトレベル）または `~/.cursor/hooks.json`（ユーザーレベル）

```json
{
  "hooks": {
    "beforeShellExecution": [
      {
        "command": "bash .cursor/hooks/guard-commit.sh"
      }
    ],
    "afterFileEdit": [
      {
        "command": "bash .cursor/hooks/check-qiita-dollar.sh"
      }
    ]
  }
}
```

- **ブロック方法**: stdout に `{"permission": "deny"}` を出力（JSON レスポンスで制御）
- **イベント**: `beforeShellExecution`, `beforeMCPExecution`, `beforeReadFile`, `afterFileEdit`, `stop` など
- **ドキュメント**: [Cursor Docs - Hooks](https://cursor.com/docs/hooks)

---

### Windsurf（Cascade Hooks）

設定ファイル: `.windsurf/hooks.json`（ワークスペースレベル）または `~/.codeium/windsurf/hooks.json`（ユーザーレベル）

```json
{
  "hooks": {
    "pre_write_code": [
      {
        "command": "bash .windsurf/hooks/lint-article.sh",
        "show_output": true
      }
    ],
    "post_write_code": [
      {
        "command": "bash .windsurf/hooks/check-qiita-dollar.sh",
        "show_output": true
      }
    ]
  }
}
```

- **ブロック方法**: `exit 2` でツール実行をブロック（Claude Code と同じパターン）
- **イベント**: `pre_read_code`, `pre_write_code`, `pre_run_command`, `pre_mcp_tool_use` とそれぞれの `post_` 版
- **ドキュメント**: [Cascade Hooks](https://docs.windsurf.com/windsurf/cascade/hooks)

## ツール間のブロック方法の違い

| ツール | ブロック方法 | 設定ファイル |
|---|---|---|
| Claude Code | `exit 2` | `.claude/settings.json` |
| GitHub Copilot CLI | JSON `{"permissionDecision": "deny"}` | `.github/hooks/hooks.json` |
| Cursor | JSON `{"permission": "deny"}` | `.cursor/hooks.json` |
| Windsurf | `exit 2` | `.windsurf/hooks.json` |

## 3層チェックの設計思想

| Layer | 誰が使えるか | 何を拾うか |
|---|---|---|
| **Layer 1: grep** | 全員（API不要） | 機械的なパターン違反 |
| **Layer 2: Sonnet** | API キー保有者 | grep では拾えない文体のニュアンス |
| **Layer 3: Grok** | API キー保有者 | 読者視点の矛盾・口調・飛躍 |

Layer 1 だけでも十分に価値があります。Layer 2・3 は「次のgrepルールを発見するための先行投資」として機能します。AIチェックで繰り返し検出されるパターンは、grepルールに昇格させることで全員に展開できます。

## カスタマイズのポイント

これらのhookはブログ執筆用に作られていますが、パターンを参考にして自分のプロジェクトに合わせたhookを作ることができます。

- **書き込み後のlint**: AIの出力を検査してフィードバックを返す
- **書き込み前のガード**: 危険な操作をブロックする
- **セッション終了チェック**: やり残しを検出して終了を阻止する
- **AIによるAIの検査**: 別のAIモデルでクロスチェックする

## ライセンス

MIT
