# getReview

A command-line tool for collecting code review comments from GitHub Pull Requests to create training datasets for AI models learning code review patterns and best practices.

## Overview

getReview extracts review comments from GitHub PRs along with their surrounding code context (diff hunks), file paths, line numbers, and commit information. This structured data can be used for:

- Analyzing code review patterns of specific reviewers
- Building AI training datasets for code quality improvement suggestions
- Understanding common code issues and review feedback patterns
- Creating custom code review bots based on historical review data

## Features

- Collect review comments from any public or private GitHub repository (with proper authentication)
- Filter comments by specific reviewers
- Filter PRs by date range
- Limit the number of PRs to fetch
- Export structured JSON data with:
  - PR metadata (number, author, state, merge status)
  - Review status and reviewers list
  - File changes with diff information
  - Review comments with code context (diff_hunk)
  - Line numbers and commit IDs

## Prerequisites

- [GitHub CLI (gh)](https://cli.github.com/) must be installed and authenticated
- `jq` command-line JSON processor
- Bash shell

### Installing Prerequisites

**macOS:**
```bash
brew install gh jq
gh auth login
```

**Linux:**
```bash
# GitHub CLI
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
sudo apt update
sudo apt install gh

# jq
sudo apt install jq

# Authenticate
gh auth login
```

## Installation

Clone the repository:

```bash
git clone https://github.com/krgpi/pr-review-data-collector.git
cd pr-review-data-collector
chmod +x getcomments.sh
```

## Usage

### Basic Syntax

```bash
./getcomments.sh -o OWNER -r REPO [OPTIONS]
```

### Required Parameters

- `-o OWNER` - GitHub repository owner (organization or username)
- `-r REPO` - GitHub repository name

### Optional Parameters

- `-u USERNAME` - GitHub username to filter comments (can be specified multiple times)
  - If not specified, collects comments from all reviewers
- `-s SINCE` - Start date in YYYY-MM-DD format
- `-l LIMIT` - Number of PRs to fetch
- `-d DIST_DIR` - Custom output directory (default: `dist/{REPO}_{USERNAME}` or `dist/{REPO}_all`)

### Examples

**Collect all review comments from a repository:**
```bash
./getcomments.sh -o myOrg -r myRepo
```

**Collect comments from a specific reviewer:**
```bash
./getcomments.sh -o myOrg -r myRepo -u coolReviewer
```

**Collect comments from multiple reviewers:**
```bash
./getcomments.sh -o myOrg -r myRepo -u reviewer1 -u reviewer2
```

**Collect recent PRs with date and limit filters:**
```bash
./getcomments.sh -o myOrg -r myRepo -u coolReviewer -s 2024-10-24 -l 10
```

**Specify custom output directory:**
```bash
./getcomments.sh -o myOrg -r myRepo -u coolReviewer -d my_custom_output
```

## Output Format

The tool generates a structured JSON file at `{OUTPUT_DIR}/result.json` with the following structure:

```json
{
  "pulls": [
    {
      "number": 123,
      "author": "contributor_username",
      "state": "closed",
      "merged": true,
      "review_status": "APPROVED",
      "reviewers": ["reviewer1", "reviewer2"],
      "finalized_files": [
        {
          "filename": "src/example.ts",
          "status": "modified",
          "additions": 10,
          "deletions": 5,
          "changes": 15,
          "patch": "@@ -1,5 +1,10 @@..."
        }
      ],
      "comments": [
        {
          "user": "reviewer1",
          "path": "src/example.ts",
          "commit_id": "abc123...",
          "diff_hunk": "@@ -10,7 +10,7 @@\n context line\n-old line\n+new line\n context line",
          "original_start_line": 10,
          "original_line": 12,
          "body": "Consider using a more descriptive variable name here."
        }
      ]
    }
  ]
}
```

### Output Directory Structure

```
dist/
└── {REPO}_{USERNAME}/
    ├── result.json          # Final output with all PR data
    └── tmp/                 # Temporary files (can be deleted after completion)
        ├── prs.json
        ├── {PR_NUMBER}_reviews.json
        ├── {PR_NUMBER}_files.json
        └── {PR_NUMBER}_comments.json
```

## Use Cases

### Training AI Code Review Models

The structured output is ideal for training machine learning models to:
- Suggest code improvements based on historical review patterns
- Identify common code quality issues
- Generate automated review comments
- Learn reviewer-specific coding standards

### Code Review Analytics

Analyze the data to:
- Identify frequently reviewed code patterns
- Measure review thoroughness
- Track reviewer expertise areas
- Generate review statistics and reports

### Building Custom Review Bots

Use the collected data to build custom review automation that mimics specific reviewers' styles and focuses.

## Security Considerations

This repository includes a pre-commit hook that prevents committing sensitive information. The hook checks for sensitive words defined in `.git/.sensitive-words`.

### Checking for Sensitive Data

Run the comprehensive scan script to check both current files and commit history:

```bash
.git/check-all-sensitive-words.sh
```

This script will scan:
- All currently tracked files
- All historical commits

If sensitive data is found, consider using tools like [git-filter-repo](https://github.com/newren/git-filter-repo) or [BFG Repo-Cleaner](https://rtyley.github.io/bfg-repo-cleaner/) to remove it from history.

## Limitations

- Requires GitHub CLI authentication with appropriate repository access
- Rate limited by GitHub API (typically 5,000 requests per hour for authenticated requests)
- Large repositories with many PRs may take considerable time to process
- Temporary files in `dist/{OUTPUT_DIR}/tmp/` directory consume disk space during execution

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request. For major changes, please open an issue first to discuss what you would like to change.

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Acknowledgments

- Built using [GitHub CLI](https://cli.github.com/)
- JSON processing powered by [jq](https://stedolan.github.io/jq/)

## Support

If you encounter any issues or have questions, please [open an issue](https://github.com/krgpi/pr-review-data-collector/issues) on GitHub.
