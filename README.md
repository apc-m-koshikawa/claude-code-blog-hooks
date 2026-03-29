# Claude Code Blog Hooks

Claude Code の hooks 機能を使って、技術ブログ執筆の品質を決定論的に担保する5つのシェルスクリプトです。

詳細な解説は以下の記事をご覧ください。

- [AIのルール遵守は確率的である — 5つのシェルスクリプトで作る決定論的ガードレール（APC技術ブログ）](https://techblog.ap-com.co.jp/entry/2026/03/30/090000)

## Hooks 一覧

| hook | イベント | 何を防ぐか |
|---|---|---|
| `lint-article.sh` | PreToolUse（Write/Edit前） | 太字+カギ括弧、[:contents]位置、Mermaid誤用、Privateリポジトリリンク、役職表記、技術名の略称 |
| `guard-commit.sh` | PreToolUse（git commit前） | Co-Authored-By混入、機密ファイルのステージング |
| `check-qiita-dollar.sh` | PostToolUse（Write/Edit後） | Qiita記事の`$`未エスケープ |
| `stop-checklist.sh` | Stop（セッション終了前） | `references.md` 未作成、フッター未配置、`ideas.md` 未更新 |
| `post-compact-remind.sh` | SessionStart（圧縮後） | コンテキスト圧縮による必須ルールの消失 |

## セットアップ

1. `.claude/hooks/` にスクリプトを配置
2. `.claude/settings.json` にhook定義を追加（本リポジトリの設定を参考にしてください）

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

## カスタマイズのポイント

これらのhookはブログ執筆用に作られていますが、パターンを参考にして自分のプロジェクトに合わせたhookを作ることができます。

- **PreToolUse + `exit 2`**: AIの操作をブロックする（書き込み前のlint）
- **PostToolUse + `additionalContext`**: AIにフィードバックを返す（書き込み後の警告）
- **Stop + `decision: block`**: セッション終了を阻止する（やり残しチェック）
- **SessionStart(compact) + `additionalContext`**: 圧縮後に重要ルールを再注入する

## ライセンス

MIT
