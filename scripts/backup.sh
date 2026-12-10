#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

# Run from the directory containing compose.yaml and .env.
backup_dir="${BACKUP_DIR:-./backups}"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$backup_dir"
chmod 700 "$backup_dir"

for service in postgres authentik-postgres; do
  db_user="$(docker compose exec -T "$service" sh -lc 'printf "%s" "$POSTGRES_USER"')"
  db_name="$(docker compose exec -T "$service" sh -lc 'printf "%s" "$POSTGRES_DB"')"
  docker compose exec -T "$service" pg_dump -U "$db_user" -d "$db_name" --format=custom > "$backup_dir/${service}-${stamp}.dump"
done

for volume_label in outline_data redis_data pgadmin_data authentik_media authentik_templates prometheus_data grafana_data; do
  volume_name="$(docker volume ls -q --filter "label=com.docker.compose.volume=${volume_label}" | head -n 1)"
  if [[ -n "$volume_name" ]]; then
    docker run --rm -v "${volume_name}:/source:ro" -v "$(realpath "$backup_dir"):/backup" alpine:3.22 \
      sh -c "tar -czf /backup/${volume_label}-${stamp}.tar.gz -C /source ."
  fi
done

printf 'Backup completed in %s (UTC stamp %s)\n' "$backup_dir" "$stamp"
printf 'Store a protected copy of .env and certs/ca.key separately; do not put secrets in public Git.\n'

