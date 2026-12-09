#!/usr/bin/env bash
# Uploads one encrypted backup (made by backup.py) to Cloudflare R2, then
# deletes copies that are too old.
#
#   daily/    every night          kept 30 days
#   monthly/  the 1st of the month kept 365 days
#
# Usage:  bash upload_r2.sh <path/to/sweissa-backup-....tar.gz.enc>
#
# Settings (environment variables - GitHub secrets, never in this file):
#   R2_ACCOUNT_ID  R2_ACCESS_KEY_ID  R2_SECRET_ACCESS_KEY  R2_BUCKET
#   R2_ENDPOINT        optional, overrides the R2 address (local tests)
#   KEEP_DAILY_DAYS    optional, default 30
#   KEEP_MONTHLY_DAYS  optional, default 365
#   FORCE_MONTHLY=1    optional, also save this one as a monthly copy
set -euo pipefail

FILE="${1:?usage: upload_r2.sh <backup.tar.gz.enc>}"
[ -f "$FILE" ] || { echo "UPLOAD FAILED: $FILE not found" >&2; exit 1; }
[ -f "$FILE.sha256" ] || { echo "UPLOAD FAILED: $FILE.sha256 not found" >&2; exit 1; }
: "${R2_ACCESS_KEY_ID:?R2_ACCESS_KEY_ID is not set}"
: "${R2_SECRET_ACCESS_KEY:?R2_SECRET_ACCESS_KEY is not set}"
: "${R2_BUCKET:?R2_BUCKET is not set}"
if [ -z "${R2_ENDPOINT:-}" ]; then
  : "${R2_ACCOUNT_ID:?R2_ACCOUNT_ID is not set}"
  R2_ENDPOINT="https://${R2_ACCOUNT_ID}.r2.cloudflarestorage.com"
fi
KEEP_DAILY_DAYS="${KEEP_DAILY_DAYS:-30}"
KEEP_MONTHLY_DAYS="${KEEP_MONTHLY_DAYS:-365}"

export AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID"
export AWS_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY"
export AWS_DEFAULT_REGION=auto
s3() { aws --endpoint-url "$R2_ENDPOINT" s3 "$@"; }

name="$(basename "$FILE")"
size="$(wc -c < "$FILE" | tr -d ' ')"

put() {  # put <folder>
  s3 cp "$FILE" "s3://$R2_BUCKET/$1/$name" --only-show-errors
  s3 cp "$FILE.sha256" "s3://$R2_BUCKET/$1/$name.sha256" --only-show-errors
  # check it really arrived, with the same size
  local got
  got="$(s3 ls "s3://$R2_BUCKET/$1/$name" | awk -v n="$name" '$4 == n {print $3}')"
  if [ "$got" != "$size" ]; then
    echo "UPLOAD FAILED: $1/$name has size '$got', expected $size" >&2
    exit 1
  fi
  echo "uploaded $1/$name ($size bytes)"
}

prune() {  # prune <folder> <days>: delete backups older than <days>
  local folder="$1" days="$2" cutoff kept=0 removed=0
  cutoff="$(date -u -d "-$days days" +%Y-%m-%d)"
  while read -r _ _ _ key; do
    [[ "$key" =~ ^sweissa-backup-([0-9]{4}-[0-9]{2}-[0-9]{2})-[0-9]{4}\.tar\.gz\.enc(\.sha256)?$ ]] || continue
    if [[ "${BASH_REMATCH[1]}" < "$cutoff" ]]; then
      s3 rm "s3://$R2_BUCKET/$folder/$key" --only-show-errors
      removed=$((removed + 1))
    else
      kept=$((kept + 1))
    fi
  done < <(s3 ls "s3://$R2_BUCKET/$folder/" || true)
  echo "$folder: kept $kept file(s), removed $removed older than $cutoff"
}

put daily
if [ "$(date -u +%d)" = "01" ] || [ "${FORCE_MONTHLY:-}" = "1" ]; then
  put monthly
fi
# only reached if the upload above worked, so we never delete the last good copy
prune daily "$KEEP_DAILY_DAYS"
prune monthly "$KEEP_MONTHLY_DAYS"
