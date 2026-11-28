# SkanAround encrypted recovery backups

Configured and tested on 28 November 2026. The owner chose VM and Mac backups only; Cloudflare R2 was not activated. No backup cloud subscription was added. The app icon was left unchanged.

## Destinations and schedule

| Copy | Location | Schedule | Retention |
| --- | --- | --- | --- |
| VM encrypted bundles | `skanaround-prod-01` (`40.114.198.118`), `/var/backups/skanaround/encrypted/` | 00:15, 06:15, 12:15, 18:15 UTC, with up to five minutes random delay | Approximately 14 days |
| Independent Mac copy | `/Users/felix/Documents/SkanAround Recovery/archives/` | Every hour while Felix is signed in and the Mac is awake and online | No automatic deletion |

VM timer: `skanaround-backup.timer`; job: `skanaround-backup.service`; installed script: `/usr/local/sbin/skanaround-backup-recovery`.
Mac LaunchAgent: `/Users/felix/Library/LaunchAgents/com.bytenetdigital.skanaround-backup.plist`, label `com.bytenetdigital.skanaround-backup`.
Scripts are versioned at `deploy/wsl/backup-recovery.sh`, `deploy/wsl/skanaround-backup.service`, `deploy/wsl/skanaround-backup.timer`, and `deploy/macos/pull-recovery.sh` on branch `codex/review-demo-access`.

The first verified archive was `skanaround-recovery-20261128T114809Z.tar.age`, approximately 34 MB. A successful VM backup does not prove that the Mac has pulled it. If the Mac is unavailable longer than VM retention, older bundles can be missed. Mac storage usage grows until the owner deliberately prunes old copies. There is no cloud copy, Azure VM image backup, point-in-time recovery, or automatic failure notification configured by this work.

## What is captured

- Custom-format logical dumps of every connectable non-template PostgreSQL database, including `postgres` and `_supabase`, and database roles.
- Supabase Compose files, backend settings, functions and configuration under `/srv/supabase`, excluding raw database and upload directories.
- Supabase's separate `/etc/postgresql-custom` named volume, saved as `database-custom-config.tar.gz`, including any custom database encryption material.
- Upload files under `/srv/supabase/volumes/storage`, separately archived.
- Application environment files, Caddy configuration, SkanAround systemd units and drop-ins, backup script and public recipient, and SSH authorized keys.
- Git history as `source.bundle`, tracked working changes as a patch, and deployed source revision.
- Resolved Compose configuration, container inventory, installed package inventory, and internal checksums.

Environment files, role hashes and container inventories contain secrets. They are only retained inside encrypted bundles. The job's temporary plaintext workspace is root-only and deleted when the job exits. Arbitrary untracked app files, raw database disks, full operating-system disks, and other services' resources are not backed up. Git source and configuration are used to rebuild the application; compiled app output and dependency directories are not included.

Database dumps are transactionally consistent per database. Uploads are copied separately. This is a logical recovery package, not an atomic full-VM snapshot. Writes made after the latest completed backup can be lost; independent recovery also depends on the latest successful Mac pull.

## Keys and account access

VM account: `azureuser`, host `40.114.198.118`. The Mac pull uses `/Users/felix/Documents/SkanAround Recovery/keys/vm-access.pem` (mode 600). Its original downloaded SSH identity is `/Users/felix/Downloads/skanaround-prod-01_key.pem`.

The private decryption identity is `/Users/felix/Documents/SkanAround Recovery/keys/recovery.agekey` (mode 600). The VM has only its public recipient in `/etc/skanaround-backup-recipient`; losing the VM does not reveal the decryption identity. Local age tools are under `/Users/felix/Documents/SkanAround Recovery/bin/`.

**The owner must save a separate secure copy of `recovery.agekey` in a password manager or an offline drive. Losing that identity makes the encrypted backups unusable.** Do not paste it into chat, commit it to GitHub, or upload it with the encrypted archives. The Mac and its local key are currently a shared failure point until that separate key copy is made.

Azure location: tenant `vmgrtech.com`, operator `development@vmgrtech.com`, Sponsorship subscription `91032d73-a975-4b9d-8b87-fdaa06276a59`, resource group `skanaround-production-rg`. The Mac copy survives loss of access to this Azure subscription. Account passwords and API credentials are deliberately excluded from repository documentation.

## Routine checks

On the VM:

```bash
sudo systemctl status skanaround-backup.timer --no-pager
sudo systemctl list-timers skanaround-backup.timer
sudo journalctl -u skanaround-backup.service -n 40 --no-pager
sudo cat /var/backups/skanaround/encrypted/status.json
```

`offsite: not_configured` refers to the absence of automatic cloud upload, not the Mac pull. The Mac verifies ciphertext checksums and records its own successful pull time:

```bash
cat '/Users/felix/Documents/SkanAround Recovery/last-pull-utc.txt'
cat '/Users/felix/Documents/SkanAround Recovery/logs/pull-error.log'
launchctl print gui/$(id -u)/com.bytenetdigital.skanaround-backup
```

Create an immediate VM backup with `sudo systemctl start skanaround-backup.service`, then run the Mac pull:

```bash
/bin/bash '/Users/felix/Documents/SkanAround Recovery/pull-recovery.sh' \
  '/Users/felix/Documents/SkanAround Recovery'
```

Check free disk space on the VM and Mac periodically. Confirm timestamps after deployment and before billing/subscription changes. Monitor Azure Sponsorship expiry separately; backups do not keep a suspended production VM running.

## Recovery procedure

Recover to a new isolated SkanAround VM; do not restore over a working production database. Keep the original encrypted archive unchanged.

1. Choose a completed archive on the Mac. Verify its adjacent `.sha256` file from the archives directory using `shasum -a 256 -c <filename>.sha256`.
2. With a private temporary directory and `umask 077`, decrypt and extract it:

   ```bash
   recovery_root='/Users/felix/Documents/SkanAround Recovery'
   recovery_dir=$(mktemp -d /private/tmp/skanaround-restore.XXXXXX)
   "$recovery_root/bin/age" -d -i "$recovery_root/keys/recovery.agekey" \
     "$recovery_root/archives/CHOSEN_ARCHIVE.tar.age" | tar -xf - -C "$recovery_dir"
   cd "$recovery_dir"
   shasum -a 256 -c SHA256SUMS
   ```

   Replace `CHOSEN_ARCHIVE.tar.age` with an actual completed filename. Never put the private age identity on the server. Decrypted files include credentials; protect and remove this temporary directory after recovery.
3. Provision Ubuntu, Docker Compose, the recorded Supabase image versions, Node/Bun and Caddy using the repository's deployment instructions. Clone from GitHub, or clone the included `source.bundle` if GitHub is unavailable. Check out `source-revision.txt`; review and apply `source-working-changes.patch` if it is nonempty.
4. Inspect the encrypted bundle's now-decrypted `configuration.tar.gz` before restoring selected files. Restore backend/app environments with root-only permissions, then initialize a compatible isolated Supabase stack. Do not start app traffic, outbound mail or scheduled jobs during the restore.
5. Use `supabase_admin` for database recovery. Restore required roles and custom database dumps with `psql`/`pg_restore`. Existing initialized roles need reconciliation; review duplicate-role messages rather than blindly ignoring all SQL errors. Preserve ownership and grants in the actual production restore. `pg_restore --list` provides each dump's object inventory. The package contains both database dumps and `roles.sql`.
6. Restore `database-custom-config.tar.gz` into the database's `/etc/postgresql-custom` named volume before starting the recovered database if its configuration or encryption material is needed. Restore `uploads.tar.gz` to the backend volumes directory, verify ownership against the recorded containers, and use both Compose files explicitly: `docker-compose.yml` and `docker-compose.override.yaml`. Keep gateway and database ports bound to localhost.
7. Restore environment settings and Caddy/systemd configuration, rebuild the app at the recorded revision, and verify authenticated API access before changing DNS. Reissue TLS certificates on the replacement VM as necessary. SSH host keys and the full OS image are not in the package.
8. Verify sign-in, review chats/questions, uploads, location privacy, billing verification and email delivery. Only then switch DNS. Reinstall the backup scripts/timer and update the Mac SSH host/IP and verified host key when moving servers. Do not disable host-key checking.

## Verification performed

The first archive was copied to the Mac, its ciphertext checksum passed, it decrypted with the Mac-held identity, and every internal manifest checksum passed. Both `postgres` and `_supabase` dumps restored successfully into a disposable container using `supabase/postgres:17.6.1.136`, `supabase_admin`, no network and no exposed ports. The restore test excluded ownership/privileges (`--no-owner --no-privileges`); production ownership, RLS behavior and a full app cutover were not tested by that exercise. Restored data included 5 Auth users, 5 profiles, 24 messages and 4 matches. Temporary restore resources and decrypted verification files were removed afterward. The Mac LaunchAgent's first unattended run exited successfully.
