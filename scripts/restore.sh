#!/usr/bin/env bash
set -Eeuo pipefail

backup_dir="${1:?Usage: sudo bash scripts/restore.sh <backup-directory> <UTC-stamp>}"
stamp="${2:?Provide the exact timestamp suffix from the backup filenames}"

for f in "$backup_dir/postgres-${stamp}.dump" "$backup_dir/authentik-postgres-${stamp}.dump"; do
  [[ -s "$f" ]] || { echo "Missing or empty dump: $f" >&2; exit 1; }
done

read -r -p "This overwrites current database and file data. Type RESTORE to continue: " confirmation
[[ "$confirmation" == RESTORE ]] || { echo 'Restore cancelled.'; exit 1; }

docker compose down
docker compose create
docker compose up -d postgres authentik-postgres

for service in postgres authentik-postgres; do
  until docker compose exec -T "$service" pg_isready -q; do sleep 2; done
done

docker compose exec -T postgres pg_restore -U "${POSTGRES_USER:-outline}" -d "${POSTGRES_DB:-outline}" --clean --if-exists --no-owner < "$backup_dir/postgres-${stamp}.dump"
docker compose exec -T authentik-postgres pg_restore -U authentik -d authentik --clean --if-exists --no-owner < "$backup_dir/authentik-postgres-${stamp}.dump"

for volume_label in outline_data redis_data pgadmin_data authentik_media authentik_templates prometheus_data grafana_data; do
  archive="$backup_dir/${volume_label}-${stamp}.tar.gz"
  [[ -f "$archive" ]] || continue
  volume_name="$(docker volume ls -q --filter "label=com.docker.compose.volume=${volume_label}" | head -n 1)"
  [[ -n "$volume_name" ]] || { echo "Volume not found: $volume_label" >&2; exit 1; }
  docker run --rm -v "${volume_name}:/target" -v "$(realpath "$backup_dir"):/backup:ro" alpine:3.22 \
    sh -c "find /target -mindepth 1 -delete && tar -xzf /backup/${volume_label}-${stamp}.tar.gz -C /target"
done

docker compose up -d
echo 'Restore finished. Check docker compose ps and service logs.'

