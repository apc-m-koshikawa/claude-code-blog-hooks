# Claude Code Blog Hooks

AI コーディングツールの hooks 機能を使って、技術ブログ執筆の品質を決定論的に担保する5つのシェルスクリプトです。

Claude Code 向けに書かれていますが、**同様の hooks 機構は GitHub Copilot CLI、Cursor、Windsurf にも搭載されています**。各ツールの設定方法を本 README にまとめています。

詳細な解説は以下の記事をご覧ください。

- [AIのルール遵守は確率的である — 5つのシェルスクリプトで作る決定論的ガードレール（APC技術ブログ）](https://techblog.ap-com.co.jp/entry/2026/03/30/093000)

## Hooks 一覧

| hook | イベント | 何を防ぐか |
|---|---|---|
| `lint-article.sh` | PreToolUse（Write/Edit前） | 太字+カギ括弧、[:contents]位置、Mermaid誤用、Privateリポジトリリンク、役職表記、技術名の略称 |
| `guard-commit.sh` | PreToolUse（git commit前） | Co-Authored-By混入、機密ファイルのステージング |
| `check-qiita-dollar.sh` | PostToolUse（Write/Edit後） | Qiita記事の`$`未エスケープ |
| `stop-checklist.sh` | Stop（セッション終了前） | `references.md` 未作成、フッター未配置、`ideas.md` 未更新 |
| `post-compact-remind.sh` | SessionStart（圧縮後） | コンテキスト圧縮による必須ルールの消失 |

## ツール別セットアップ

### Claude Code

設定ファイル: `.claude/settings.json`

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

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Write|Edit",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/lint-article.sh",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

- **ブロック方法**: `exit 2` でツール実行をブロック
- **フィードバック**: stdout に JSON（`additionalContext`）を出力するとAIにコンテキストを返せる
- **ドキュメント**: [Claude Code Hooks Reference](https://docs.anthropic.com/en/docs/claude-code/hooks)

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

## カスタマイズのポイント

これらのhookはブログ執筆用に作られていますが、パターンを参考にして自分のプロジェクトに合わせたhookを作ることができます。

- **書き込み前のlint**: AIの操作をブロックする（正規表現でルール違反を検出）
- **書き込み後の警告**: AIにフィードバックを返す（追加コンテキストを注入）
- **セッション終了チェック**: やり残しを検出して終了を阻止する
- **圧縮後のリマインド**: コンテキスト圧縮後に重要ルールを再注入する

## ライセンス

MIT
