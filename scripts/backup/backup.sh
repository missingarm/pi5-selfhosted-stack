#!/usr/bin/env bash
# Nightly encrypted off-site backup with restic over SFTP (e.g. to the edge VPS via the tailnet).
# Data is encrypted on the Pi before it leaves; the remote only ever sees ciphertext.
#
# Needs /etc/restic.env (0600):
#   RESTIC_REPOSITORY=sftp:backup@edge:/srv/backups/pi5
#   RESTIC_PASSWORD_FILE=/root/.restic-pass
#   BACKUP_PATHS="/srv/nas/vaultwarden /srv/nas/nextcloud/html/data /opt/stack/n8n"
set -euo pipefail

# shellcheck source=/dev/null
source /etc/restic.env
export RESTIC_REPOSITORY RESTIC_PASSWORD_FILE

mountpoint -q /srv/nas || { echo "NAS not unlocked; skipping backup" >&2; exit 0; }

# Consistent DB dump instead of copying live MariaDB files
DUMP_DIR=/var/backups/stack
mkdir -p "$DUMP_DIR"
docker exec nextcloud-db sh -c 'mariadb-dump -uroot -p"$MARIADB_ROOT_PASSWORD" --single-transaction nextcloud' \
  | gzip > "$DUMP_DIR/nextcloud-db.sql.gz"

# Vaultwarden: SQLite online backup
docker exec vaultwarden sh -c 'command -v sqlite3 >/dev/null && sqlite3 /data/db.sqlite3 ".backup /data/db-backup.sqlite3"' || true

restic snapshots >/dev/null 2>&1 || restic init

# shellcheck disable=SC2086
restic backup --tag nightly --exclude-caches $BACKUP_PATHS "$DUMP_DIR"
restic forget --tag nightly --keep-daily 7 --keep-weekly 4 --keep-monthly 6 --prune
restic check --read-data-subset=2%

echo "Backup finished $(date -Is)"
