#!/bin/bash

# 使い方を表示
usage() {
  echo "Usage: $0 -o OWNER -r REPO -u USERNAME [-s SINCE] [-l LIMIT] [-d DIST_DIR]"
  echo ""
  echo "Options:"
  echo "  -o OWNER      GitHub repository owner (required, e.g., myOrg)"
  echo "  -r REPO       GitHub repository name (required, e.g., myRepo)"
  echo "  -u USERNAME   GitHub username to filter comments (required, e.g., coolReviewer)"
  echo "  -s SINCE      Start date in YYYY-MM-DD format (optional, e.g., 2024-10-24)"
  echo "  -l LIMIT      Number of PRs to fetch (optional, e.g., 10)"
  echo "  -d DIST_DIR   Output directory (optional, default: dist)"
  echo ""
  echo "Example: $0 -o myOrg -r myRepo -u coolReviewer"
  echo "Example: $0 -o myOrg -r myRepo -u coolReviewer -s 2024-10-24 -l 10"
  echo "Example: $0 -o myOrg -r myRepo -u coolReviewer -s 2024-10-24 -l 10 -d output"
  exit 1
}

# デフォルト値
DIST_DIR="dist"

# オプション解析
while getopts "o:r:u:s:l:d:h" opt; do
  case $opt in
    o) OWNER="$OPTARG" ;;
    r) REPO="$OPTARG" ;;
    u) USERNAME="$OPTARG" ;;
    s) SINCE_DATE="$OPTARG" ;;
    l) LIMIT="$OPTARG" ;;
    d) DIST_DIR="$OPTARG" ;;
    h) usage ;;
    \?) usage ;;
  esac
done

# 必須パラメータのチェック
if [ -z "$OWNER" ] || [ -z "$REPO" ] || [ -z "$USERNAME" ]; then
  echo "Error: Missing required parameters (OWNER, REPO, USERNAME)"
  usage
fi

# SINCE_DATEが指定されている場合、形式をチェック（YYYY-MM-DD）
if [ -n "$SINCE_DATE" ]; then
  if ! [[ "$SINCE_DATE" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
    echo "Error: SINCE must be in YYYY-MM-DD format"
    usage
  fi
  # ISO 8601形式に変換
  SINCE="${SINCE_DATE}T00:00:00Z"
fi

# LIMITが指定されている場合、数値かチェック
if [ -n "$LIMIT" ]; then
  if ! [[ "$LIMIT" =~ ^[0-9]+$ ]]; then
    echo "Error: LIMIT must be a positive integer"
    usage
  fi
fi

OUTPUT_FILE="$DIST_DIR/review_comments_with_context.json"

# distディレクトリを作成
mkdir -p "$DIST_DIR"

# 出力ファイルを初期化
echo "[]" > "$OUTPUT_FILE"

# プルリクエスト一覧を取得
if [ -n "$LIMIT" ] && [ -n "$SINCE_DATE" ]; then
  echo "Fetching $LIMIT PRs since $SINCE_DATE..."
  API_URL="/repos/$OWNER/$REPO/pulls?state=all&per_page=$LIMIT&sort=created&direction=desc"
elif [ -n "$LIMIT" ]; then
  echo "Fetching $LIMIT PRs..."
  API_URL="/repos/$OWNER/$REPO/pulls?state=all&per_page=$LIMIT&sort=created&direction=desc"
elif [ -n "$SINCE_DATE" ]; then
  echo "Fetching PRs since $SINCE_DATE..."
  API_URL="/repos/$OWNER/$REPO/pulls?state=all&sort=created&direction=desc"
else
  echo "Fetching PRs..."
  API_URL="/repos/$OWNER/$REPO/pulls?state=all&sort=created&direction=desc"
fi

gh api "$API_URL" > "$DIST_DIR/prs.json"

# 各PRのレビューコメントを取得
jq -r '.[].number' "$DIST_DIR/prs.json" | while read pr_number; do
  echo "Processing PR #$pr_number"

  # レビューコメント取得
  gh api "/repos/$OWNER/$REPO/pulls/$pr_number/comments" > "$DIST_DIR/comments_$pr_number.json"

  # 特定ユーザーのコメントをフィルタリングして必要なフィールドのみ抽出し、既存のJSONに追加
  if [ -n "$SINCE" ]; then
    # SINCE指定あり：日付フィルタリングも実行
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
  else
    # SINCE指定なし：ユーザーでのみフィルタリング
    jq --arg user "$USERNAME" --arg pr "$pr_number" --slurpfile existing "$OUTPUT_FILE" '
      $existing[0] + (
        map(select(.user.login == $user)) |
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
  fi
done
