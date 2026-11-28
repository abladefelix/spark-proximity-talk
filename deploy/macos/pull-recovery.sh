#!/bin/bash
# LaunchAgent entry point. Pull ciphertext only; never delete local history.
set -euo pipefail
umask 077
recovery_root="${1:?Pass the private recovery folder}"
remote="${2:-azureuser@40.114.198.118}"
key="$recovery_root/keys/vm-access.pem"
[[ -f "$key" ]] || { echo "Backup SSH identity is missing" >&2; exit 1; }
mkdir -p "$recovery_root/archives" "$recovery_root/logs"
export RSYNC_RSH="/usr/bin/ssh -i \"$key\" -o BatchMode=yes -o ConnectTimeout=15 -o StrictHostKeyChecking=yes"
/usr/bin/rsync -a --no-owner --no-group --no-perms --partial-dir=.partial \
  --include='skanaround-recovery-*.tar.age' \
  --include='skanaround-recovery-*.tar.age.sha256' --exclude='*' \
  "$remote:/var/backups/skanaround/encrypted/" "$recovery_root/archives/"
cd "$recovery_root/archives"
shopt -s nullglob
checksums=(skanaround-recovery-*.tar.age.sha256)
[[ ${#checksums[@]} -gt 0 ]] || { echo "No completed recovery bundles found" >&2; exit 1; }
for checksum in "${checksums[@]}"; do /usr/bin/shasum -a 256 -c "$checksum"; done
date -u '+%Y-%m-%dT%H:%M:%SZ' > "$recovery_root/last-pull-utc.txt"
echo "Encrypted recovery copies verified on the Mac."
