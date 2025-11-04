#!/bin/bash


# distディレクトリを作成
mkdir -p "$DIST_DIR"

# 出力ファイルを初期化
echo "[]" > "$OUTPUT_FILE"

# プルリクエスト一覧を取得（最新10個）
gh api "/repos/$OWNER/$REPO/pulls?state=all&per_page=10&sort=created&direction=desc" > "$DIST_DIR/prs.json"

# 各PRのレビューコメントを取得
jq -r '.[].number' "$DIST_DIR/prs.json" | while read pr_number; do
  echo "Processing PR #$pr_number"

  # レビューコメント取得
  gh api "/repos/$OWNER/$REPO/pulls/$pr_number/comments" > "$DIST_DIR/comments_$pr_number.json"

  # 特定ユーザーのコメントをフィルタリングして必要なフィールドのみ抽出し、既存のJSONに追加
  jq --arg user "$USERNAME" --arg since "$SINCE" --arg pr "$pr_number" --slurpfile existing "$OUTPUT_FILE" '
    $existing[0] + (
      map(select(.user.login == $user and .created_at >= $since)) |
      map({
        pr_number: ($pr | tonumber),
        path: .path,
        commit_id: .commit_id,
        diff_hunk: .diff_hunk,
        original_start_line: .original_start_line,
        original_line: .original_line,
        body: .body
      })
    )
  ' "$DIST_DIR/comments_$pr_number.json" > "$OUTPUT_FILE.tmp" && mv "$OUTPUT_FILE.tmp" "$OUTPUT_FILE"
done
