#!/bin/bash

# 使い方を表示
usage() {
  echo "GitHub PR Review Comments Collector"
  echo "===================================="
  echo ""
  echo "Purpose:"
  echo "  This script collects code review comments from GitHub Pull Requests to create"
  echo "  training datasets for AI models learning code review patterns and best practices."
  echo "  It extracts review comments with their surrounding code context (diff_hunk),"
  echo "  file paths, line numbers, and commit information."
  echo ""
  echo "  Use cases:"
  echo "  - Analyzing code review patterns of specific reviewers"
  echo "  - Building AI training data for code quality improvement suggestions"
  echo "  - Understanding common code issues and review feedback patterns"
  echo ""
  echo "Usage: $0 -o OWNER -r REPO [-u USERNAME]... [-s SINCE] [-l LIMIT] [-d DIST_DIR]"
  echo ""
  echo "Options:"
  echo "  -o OWNER      GitHub repository owner (required, e.g., myOrg)"
  echo "  -r REPO       GitHub repository name (required, e.g., myRepo)"
  echo "  -u USERNAME   GitHub username to filter comments (optional, can be specified multiple times)"
  echo "                If not specified, all users' comments will be fetched"
  echo "  -s SINCE      Start date in YYYY-MM-DD format (optional, e.g., 2024-10-24)"
  echo "  -l LIMIT      Number of PRs to fetch (optional, e.g., 10)"
  echo "  -d DIST_DIR   Output directory (optional, default: {REPO}_all or {REPO}_{USERNAMES})"
  echo ""
  echo "Example: $0 -o myOrg -r myRepo -u coolReviewer"
  echo "Example: $0 -o myOrg -r myRepo -u user1 -u user2"
  echo "Example: $0 -o myOrg -r myRepo  # Fetch all users' comments"
  echo "Example: $0 -o myOrg -r myRepo -u coolReviewer -s 2024-10-24 -l 10"
  echo "Example: $0 -o myOrg -r myRepo -u coolReviewer -s 2024-10-24 -l 10 -d output"
  exit 1
}

# デフォルト値
DIST_DIR="dist"
USERNAMES=()

# オプション解析
while getopts "o:r:u:s:l:d:h" opt; do
  case $opt in
    o) OWNER="$OPTARG" ;;
    r) REPO="$OPTARG" ;;
    u) USERNAMES+=("$OPTARG") ;;
    s) SINCE_DATE="$OPTARG" ;;
    l) LIMIT="$OPTARG" ;;
    d) DIST_DIR="$OPTARG" ;;
    h) usage ;;
    \?) usage ;;
  esac
done

# 必須パラメータのチェック
if [ -z "$OWNER" ] || [ -z "$REPO" ]; then
  echo "Error: Missing required parameters (OWNER, REPO)"
  usage
fi

# -d が指定されていない場合、REPOとUSERNAMESを組み合わせた名前を使用
if [ "$DIST_DIR" = "dist" ]; then
  if [ ${#USERNAMES[@]} -eq 0 ]; then
    # ユーザー指定なし：全ユーザー
    DIST_DIR="dist/${REPO}_all"
  elif [ ${#USERNAMES[@]} -eq 1 ]; then
    # 単一ユーザー
    DIST_DIR="dist/${REPO}_${USERNAMES[0]}"
  else
    # 複数ユーザー：カンマ区切りで連結
    USERS_STR=$(IFS=_; echo "${USERNAMES[*]}")
    DIST_DIR="dist/${REPO}_${USERS_STR}"
  fi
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

OUTPUT_FILE="$DIST_DIR/result.json"

# distディレクトリの存在確認と上書き確認
if [ -d "$DIST_DIR" ]; then
  echo "Directory '$DIST_DIR' already exists."
  read -p "Do you want to delete it and continue? (y/n): " -n 1 -r
  echo
  if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo "Deleting '$DIST_DIR'..."
    rm -rf "$DIST_DIR"
  else
    echo "Operation cancelled."
    exit 0
  fi
fi

mkdir -p "$DIST_DIR/tmp"

# 出力ファイルを初期化
echo '{"pulls": []}' > "$OUTPUT_FILE"
echo "[]" > "$DIST_DIR/tmp/pull.json"

# プルリクエスト一覧を取得
if [ -n "$LIMIT" ] && [ -n "$SINCE_DATE" ]; then
  echo "Fetching $LIMIT PRs since $SINCE_DATE..."
  API_URL="/repos/$OWNER/$REPO/pulls?state=all&per_page=$LIMIT&sort=created&direction=desc&since=$SINCE"
elif [ -n "$LIMIT" ]; then
  echo "Fetching $LIMIT PRs..."
  API_URL="/repos/$OWNER/$REPO/pulls?state=all&per_page=$LIMIT&sort=created&direction=desc"
elif [ -n "$SINCE_DATE" ]; then
  echo "Fetching PRs since $SINCE_DATE..."
  API_URL="/repos/$OWNER/$REPO/pulls?state=all&sort=created&direction=desc&since=$SINCE"
else
  echo "Fetching PRs..."
  API_URL="/repos/$OWNER/$REPO/pulls?state=all&sort=created&direction=desc"
fi

gh api "$API_URL" > "$DIST_DIR/tmp/prs.json"

# ユーザー名リストをJSON配列に変換
if [ ${#USERNAMES[@]} -gt 0 ]; then
  USERS_JSON=$(printf '%s\n' "${USERNAMES[@]}" | jq -R . | jq -s .)
else
  USERS_JSON="[]"
fi

# 各PRの情報を取得
jq -c '.[]' "$DIST_DIR/tmp/prs.json" | while read pr_info; do
  pr_number=$(echo "$pr_info" | jq -r '.number')
  pr_author=$(echo "$pr_info" | jq -r '.user.login')
  pr_state=$(echo "$pr_info" | jq -r '.state')
  pr_merged=$(echo "$pr_info" | jq -r '.merged // false')

  echo "Processing PR #$pr_number"

  # PRのレビュー情報を取得（レビュワーを特定）
  gh api "/repos/$OWNER/$REPO/pulls/$pr_number/reviews" > "$DIST_DIR/tmp/${pr_number}_reviews.json"

  # PRのファイル情報を取得
  gh api "/repos/$OWNER/$REPO/pulls/$pr_number/files" > "$DIST_DIR/tmp/${pr_number}_files.json"

  # レビューコメント取得
  gh api "/repos/$OWNER/$REPO/pulls/$pr_number/comments" > "$DIST_DIR/tmp/${pr_number}_comments.json"

  # PRのファイル情報をpull.jsonに追加
  jq --arg pr "$pr_number" --slurpfile existing "$DIST_DIR/tmp/pull.json" --slurpfile files "$DIST_DIR/tmp/${pr_number}_files.json" '
    $existing[0] + [{
      pr_number: ($pr | tonumber),
      files: $files[0]
    }]
  ' <<< '{}' > "$DIST_DIR/tmp/pull.json.tmp" && mv "$DIST_DIR/tmp/pull.json.tmp" "$DIST_DIR/tmp/pull.json"

  # レビュワーのリストを作成（ユニークなユーザー名）
  reviewers=$(jq -r '[.[].user.login] | unique | map(select(. != null))' "$DIST_DIR/tmp/${pr_number}_reviews.json")

  # 最新のレビューステータスを取得（最後のレビューのstate）
  latest_review_status=$(jq -r '[.[] | select(.state != null)] | if length > 0 then .[-1].state else "NO_REVIEW" end' "$DIST_DIR/tmp/${pr_number}_reviews.json")

  # コメントをフィルタリング
  if [ ${#USERNAMES[@]} -eq 0 ]; then
    # ユーザー指定なし：全ユーザーのコメントを取得
    if [ -n "$SINCE" ]; then
      # 日付フィルタリングあり
      filtered_comments=$(jq --arg since "$SINCE" '
        map(select(.created_at >= $since)) |
        map({
          user: .user.login,
          path: .path,
          commit_id: .commit_id,
          diff_hunk: .diff_hunk,
          original_start_line: .original_start_line,
          original_line: .original_line,
          body: .body
        })
      ' "$DIST_DIR/tmp/${pr_number}_comments.json")
    else
      # 日付フィルタリングなし
      filtered_comments=$(jq '
        map({
          user: .user.login,
          path: .path,
          commit_id: .commit_id,
          diff_hunk: .diff_hunk,
          original_start_line: .original_start_line,
          original_line: .original_line,
          body: .body
        })
      ' "$DIST_DIR/tmp/${pr_number}_comments.json")
    fi
  else
    # ユーザー指定あり：指定されたユーザーでフィルタリング
    if [ -n "$SINCE" ]; then
      # 日付フィルタリングあり
      filtered_comments=$(jq --argjson users "$USERS_JSON" --arg since "$SINCE" '
        map(select((.user.login as $login | $users | index($login)) and .created_at >= $since)) |
        map({
          user: .user.login,
          path: .path,
          commit_id: .commit_id,
          diff_hunk: .diff_hunk,
          original_start_line: .original_start_line,
          original_line: .original_line,
          body: .body
        })
      ' "$DIST_DIR/tmp/${pr_number}_comments.json")
    else
      # 日付フィルタリングなし
      filtered_comments=$(jq --argjson users "$USERS_JSON" '
        map(select(.user.login as $login | $users | index($login))) |
        map({
          user: .user.login,
          path: .path,
          commit_id: .commit_id,
          diff_hunk: .diff_hunk,
          original_start_line: .original_start_line,
          original_line: .original_line,
          body: .body
        })
      ' "$DIST_DIR/tmp/${pr_number}_comments.json")
    fi
  fi

  # ファイル情報を読み込み
  files=$(cat "$DIST_DIR/tmp/${pr_number}_files.json")

  # 1つのPRオブジェクトとして結合してresult.jsonに追加
  jq --arg pr "$pr_number" \
     --arg author "$pr_author" \
     --arg state "$pr_state" \
     --argjson merged "$pr_merged" \
     --arg review_status "$latest_review_status" \
     --argjson reviewers "$reviewers" \
     --argjson files "$files" \
     --argjson comments "$filtered_comments" \
     --slurpfile existing "$OUTPUT_FILE" '
    $existing[0] | .pulls += [{
      number: ($pr | tonumber),
      author: $author,
      state: $state,
      merged: $merged,
      review_status: $review_status,
      reviewers: $reviewers,
      finalized_files: $files,
      comments: $comments
    }]
  ' <<< '{}' > "$OUTPUT_FILE.tmp" && mv "$OUTPUT_FILE.tmp" "$OUTPUT_FILE"
done

echo "Completed."
