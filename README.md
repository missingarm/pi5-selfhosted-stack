<p align="center"><img src="docs/banner.svg" alt="pi5-selfhosted-stack: Jellyfin, Seerr, Nextcloud, Vaultwarden and n8n on a Raspberry Pi 5" width="100%"></p>

# pi5-selfhosted-stack

**A Raspberry Pi 5 home server: your own cloud, password manager, automation and media, with every byte of data on an encrypted multi-disk NAS.**

Pairs with [tailnet-edge-gateway](https://github.com/missingarm/tailnet-edge-gateway), which publishes these services to the internet through a VPS so nothing is port-forwarded at home.

```mermaid
flowchart TB
    E[☁️ Edge VPS · Caddy] ==>|WireGuard tailnet| CORE
    L[🏠 LAN devices] --> CORE
    subgraph PI["🍓 Raspberry Pi 5"]
      subgraph CORE[core profile]
        NC[Nextcloud + MariaDB] ; VW[Vaultwarden] ; N8N[n8n]
      end
      subgraph MEDIA[media profile]
        JF[Jellyfin] ; OS[Overseerr] ; ARR[Sonarr · Radarr · Prowlarr · Bazarr]
      end
      PRIV[[automation network<br/>internal: true]] --- N8N
      NAS[(🔒 /srv/nas<br/>LUKS × N disks → btrfs)]
    end
    CORE --> NAS
    MEDIA --> NAS
    NAS -. restic, encrypted .-> E
```

## Highlights

- **Encryption at rest that's actually enforced.** Each NAS disk is LUKS-encrypted and pooled with btrfs (zstd compression). The passphrase is never stored on the device. After a reboot you run `unlock-nas.sh` by hand.
- **No silent data forks.** The empty mountpoint is made immutable (`chattr +i`). If Docker restarts containers before the NAS is unlocked, they fail loudly instead of creating a fresh, empty Nextcloud or vault on the root disk. (Uses [luks-btrfs-nas](https://github.com/missingarm/luks-btrfs-nas).)
- **Encrypted off-site backups.** A nightly restic job dumps MariaDB consistently, snapshots Vaultwarden, encrypts on the Pi, and ships ciphertext over SFTP. Retention is 7 daily / 4 weekly / 6 monthly, with a partial `restic check` after every run.
- **Network segmentation.** Private helper containers attach to an `internal: true` Docker network that only n8n can reach. They have no published ports and no internet access.
- **Proxy-aware.** Nextcloud trusts `X-Forwarded-*` from the edge VPS's tailnet IP only. n8n is set with `N8N_PROXY_HOPS=1`.
- **Profiles.** Bring up `core` alone, or add `media`.

## Services

| Profile | Service | Port | Purpose |
|---|---|---|---|
| core | Nextcloud + MariaDB | 8080 | Files, calendar, contacts |
| core | Vaultwarden | 8081 | Bitwarden-compatible password manager |
| core | n8n | 5678 | Workflow automation / webhooks |
| media | Jellyfin | 8096 | Media server |
| media | Overseerr | 5055 | Request UI |
| media | Sonarr / Radarr / Prowlarr / Bazarr | 8989 / 7878 / 9696 / 6767 | Library management (LAN/tailnet only) |

## Deploy

**1. Prepare the encrypted NAS** (one time, **destroys data on those disks**) with [luks-btrfs-nas](https://github.com/missingarm/luks-btrfs-nas). In `/etc/nas.conf`, set `STACK_DIR=/opt/pi5-selfhosted-stack` and `STACK_PROFILES="--profile core --profile media"` so unlocking also starts this stack.

**2. Clone and configure:**
```bash
sudo git clone https://github.com/missingarm/pi5-selfhosted-stack /opt/pi5-selfhosted-stack
cd /opt/pi5-selfhosted-stack
cp .env.example .env && nano .env              # generate secrets: openssl rand -base64 32
```

**3. Join the tailnet** (see the edge-gateway README) with `--tags tag:home`.

**4. Unlock and start:**
```bash
sudo unlock-nas.sh        # prompts for passphrase, mounts, runs docker compose up
```

**5. Backups:**
```bash
sudo cp scripts/backup/systemd/stack-backup.* /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now stack-backup.timer
sudo systemctl start stack-backup.service && journalctl -u stack-backup -f   # first run
```

## After a reboot

```bash
sudo unlock-nas.sh
```
That's it. Containers that couldn't start while the NAS was locked come up automatically.

## Restore test

```bash
source /etc/restic.env && export RESTIC_REPOSITORY RESTIC_PASSWORD_FILE
restic snapshots
restic restore latest --target /tmp/restore-test --include /srv/nas/vaultwarden
```
An untested backup is not a backup. Do this once a quarter.

## Structure

```
├── docker-compose.yml
├── .env.example
└── scripts/backup/   backup.sh · systemd/stack-backup.{service,timer}
```

## Credits

Maintained by [@missingarm](https://github.com/missingarm), with contributions from [@Alh1nai](https://github.com/Alh1nai). Part of the [homelab](https://github.com/missingarm/homelab).

## License

MIT
