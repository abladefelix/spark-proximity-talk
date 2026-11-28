#!/usr/bin/env bash
# Root-only logical recovery bundle. The private age identity stays off the VM.
set -euo pipefail
umask 077
[[ $EUID -eq 0 ]] || { echo "Run as root" >&2; exit 1; }
exec 9>/run/skanaround-recovery-backup.lock
flock -n 9 || { echo "A recovery backup is already running"; exit 0; }
recipient="$(cat /etc/skanaround-backup-recipient)"
[[ "$recipient" =~ ^age1[0-9a-z]+$ ]] || { echo "Invalid backup recipient" >&2; exit 1; }
root=/var/backups/skanaround/encrypted
# Permit the deploy user to traverse to ciphertext, without listing private
# rollback files in the parent or granting access to their protected folders.
chgrp azureuser /var/backups/skanaround
chmod 0710 /var/backups/skanaround
install -d -m 0750 -o root -g azureuser "$root"
work="$(mktemp -d /var/backups/skanaround/recovery-work.XXXXXX)"
trap 'rm -rf "$work"' EXIT
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
archive="$root/skanaround-recovery-$stamp.tar.age"
mkdir "$work/databases"
docker exec supabase-db psql -U supabase_admin -d postgres -tA -v ON_ERROR_STOP=1 \
  -c 'select datname from pg_database where datallowconn and not datistemplate order by datname' > "$work/databases.txt"
while IFS= read -r db; do
  [[ "$db" =~ ^[a-zA-Z0-9_-]+$ ]] || { echo "Unexpected database name" >&2; exit 1; }
  docker exec supabase-db pg_dump -U supabase_admin -d "$db" -Fc > "$work/databases/$db.dump"
  docker exec -i supabase-db pg_restore --list < "$work/databases/$db.dump" > "$work/databases/$db.contents"
done < "$work/databases.txt"
docker exec supabase-db pg_dumpall -U supabase_admin --globals-only > "$work/roles.sql"
config_paths=()
for p in /srv/supabase /srv/skanaround/.env /etc/skanaround*.env /etc/skanaround*.key \
  /etc/skanaround-backup-recipient /usr/local/sbin/skanaround-backup-recovery \
  /etc/caddy /etc/systemd/system/skanaround* \
  /etc/systemd/system/caddy.service.d /home/azureuser/.ssh/authorized_keys; do
  [[ ! -e "$p" ]] || config_paths+=("${p#/}")
done
tar -C / --exclude='srv/supabase/.git' --exclude='srv/supabase/volumes/db/data' \
  --exclude='srv/supabase/volumes/storage' -czf "$work/configuration.tar.gz" "${config_paths[@]}"
tar -C /srv/supabase/volumes -czf "$work/uploads.tar.gz" storage
# Supabase keeps database custom configuration (including possible encryption
# material) in a named volume outside /srv/supabase. Capture it without raw DB data.
db_config="$(docker inspect supabase-db --format '{{range .Mounts}}{{if eq .Destination "/etc/postgresql-custom"}}{{.Source}}{{end}}{{end}}')"
[[ -n "$db_config" && -d "$db_config" ]] || { echo "Database configuration volume missing" >&2; exit 1; }
tar -C "$db_config" -czf "$work/database-custom-config.tar.gz" .
git -c safe.directory=/srv/skanaround -C /srv/skanaround bundle create "$work/source.bundle" --all
git -c safe.directory=/srv/skanaround -C /srv/skanaround diff --binary > "$work/source-working-changes.patch"
git -c safe.directory=/srv/skanaround -C /srv/skanaround rev-parse HEAD > "$work/source-revision.txt"
docker compose -f /srv/supabase/docker-compose.yml -f /srv/supabase/docker-compose.override.yaml config > "$work/compose-resolved.yaml"
containers="$(docker compose -f /srv/supabase/docker-compose.yml -f /srv/supabase/docker-compose.override.yaml ps -q)"
[[ -n "$containers" ]] || { echo "Backend containers missing" >&2; exit 1; }
# Container environment includes secrets; this inventory is encrypted below.
docker inspect $containers > "$work/containers.json"
dpkg-query -W > "$work/packages.txt"
printf '%s\n' "$stamp" > "$work/created-at-utc.txt"
printf '%s\n' 'Logical database snapshots are consistent per database. Uploads are captured separately; this is not an atomic whole-VM snapshot.' > "$work/CONSISTENCY.txt"
(cd "$work"; find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
tar -C "$work" -cf - . | age -r "$recipient" -o "$archive.partial"
mv "$archive.partial" "$archive"
(cd "$root"; sha256sum "$(basename "$archive")" > "$(basename "$archive").sha256")
chgrp azureuser "$archive" "$archive.sha256"
chmod 0640 "$archive" "$archive.sha256"
printf '{"last_success_utc":"%s","archive":"%s","offsite":"not_configured"}\n' \
  "$stamp" "$(basename "$archive")" > "$root/status.json"
chgrp azureuser "$root/status.json"
chmod 0640 "$root/status.json"
# Retain fourteen days of completed bundles. Failed partial files are not successes.
find "$root" -maxdepth 1 -type f -name 'skanaround-recovery-*.tar.age*' ! -name '*.partial' -mtime +14 -delete
echo "Recovery bundle complete: $(basename "$archive")"
