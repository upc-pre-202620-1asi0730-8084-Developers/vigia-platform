#!/usr/bin/env bash
# Deploys the latest commit of main when it changes.
# Installed as /usr/local/bin/vigia-update and run by vigia-update.timer.
set -euo pipefail

repo=/opt/vigia
backups=/var/backups/vigia
compose=(docker compose -f "$repo/deploy/azure/compose.yaml")

exec 9>/run/vigia-update.lock
flock -n 9 || exit 0

cd "$repo"
git fetch --quiet origin main
target=$(git rev-parse origin/main)
deployed=$(cat .deployed-commit 2>/dev/null || true)
failed=$(cat .failed-commit 2>/dev/null || true)
if [[ $target == "$deployed" || $target == "$failed" ]]; then
    exit 0
fi

echo "Deploying $target (current: ${deployed:-none})"

if "${compose[@]}" ps --status running --services | grep -qx mysql; then
    mkdir -p "$backups"
    chmod 700 "$backups"
    file="$backups/$(date -u +%Y%m%d-%H%M%S)-${deployed:0:7}.sql.gz"
    "${compose[@]}" exec -T mysql sh -c \
        'exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --routines --triggers --no-tablespaces --databases "$MYSQL_DATABASE"' \
        2>/dev/null | gzip > "$file"
    ls -1t "$backups"/*.sql.gz | tail -n +11 | xargs -r rm --
    echo "Database backup saved to $file"
fi

git checkout --quiet --detach "$target"

if ! bash deploy/azure/deploy.sh; then
    echo "$target" > .failed-commit
    echo "Deployment of $target failed; the previous containers may still be running." >&2
    exit 1
fi

domain=$(grep -E '^API_DOMAIN=' deploy/azure/.env | cut -d= -f2-)
if ! curl --fail --silent --show-error --retry 10 --retry-delay 3 --retry-all-errors \
        --resolve "$domain:443:127.0.0.1" "https://$domain/health" > /dev/null; then
    echo "$target" > .failed-commit
    echo "Health check failed after deploying $target." >&2
    exit 1
fi

echo "$target" > .deployed-commit
rm -f .failed-commit
echo "Deployed $target"
