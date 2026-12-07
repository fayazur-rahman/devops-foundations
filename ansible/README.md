# ansible/ — one VPS, two apps, one command

Terraform (`vps.tf`) makes the server; Ansible (`site.yml` + `roles/`) makes everything on it.

| Role | What it does |
|---|---|
| `baseline` | `deploy` user (key + passwordless sudo), SSH keys-only + no root, ufw 22/80/443, daily security updates, Docker |
| `nginx` | front door on :80, picks the app by hostname, unknown names get 404 |
| `notes_api` | built on the server from a Git tag (`notes_api_version`), Postgres 16 with TLS |
| `laravel_shop_api` | images from ECR (`laravel_shop_api_version`), MySQL 8.4, Redis 7.4, queue worker; migrations before the switch |

Settings: `group_vars/vps/vars.yml`. Secrets: `group_vars/vps/vault.yml` (Ansible Vault).

## On the laptop

- ansible-core, collections `community.general`, `community.docker`, `ansible.posix`; Terraform; AWS CLI logged in
  (the ECR token is made here; the server has no AWS keys)
- `~/.ssh/vps-lab` (+ `.pub`), `~/.ansible/vault-pass` (keep a copy in a password manager)

## From zero (measured: 8 minutes)

    export TF_VAR_my_ip_cidr=<your /24>
    terraform apply
    IP=$(terraform output -raw public_ip)
    printf '[vps]\nlab ansible_host=%s\n' "$IP" > inventory.ini
    ssh -i ~/.ssh/vps-lab ubuntu@"$IP" 'cloud-init status --wait'
    ansible-playbook site.yml -u ubuntu      # first run only: deploy doesn't exist yet
    ansible-playbook site.yml                # every run after: changed=0 if nothing drifted

Test: `curl --resolve shop.test:80:$IP http://shop.test/health` and the same for `notes.test`.

## Release and rollback (laravel-shop-api)

- Release: set `laravel_shop_api_version` to a tag that exists in ECR, commit, `ansible-playbook site.yml --check --diff`, then run it.
- Rollback: `git revert` the release commit, run again.
- Before either: `git diff --stat OLD NEW -- database/migrations` in laravel-shop-api must be empty, or the schema won't match.
- A release shows users a few seconds of 502 (measured: 01 responses at 0.5 s). ECR keeps the newest 10 images: that's the rollback window.

## Backup and restore (MySQL)

    set -o pipefail
    ssh -i ~/.ssh/vps-lab deploy@"$IP" "cd /opt/apps/laravel-shop-api && sudo docker compose exec -T mysql sh -c 'mysqldump --single-transaction --no-tablespaces -u\"\$MYSQL_USER\" -p\"\$MYSQL_PASSWORD\" \"\$MYSQL_DATABASE\"'" | gzip > ~/backups/shop-$(date +%F-%H%M).sql.gz
    gunzip -c <file> | ssh -i ~/.ssh/vps-lab deploy@"$IP" "cd /opt/apps/laravel-shop-api && sudo docker compose exec -T mysql sh -c 'mysql -u\"\$MYSQL_USER\" -p\"\$MYSQL_PASSWORD\" \"\$MYSQL_DATABASE\"'"

Manual only; nothing backs up on its own. notes-api's Postgres is not backed up.

## Tear down

`terraform destroy`, then `ssh-keygen -R <ip>`. Data on the server is gone unless you made a backup.

## Known limits

One server (no failover); a few seconds of downtime per release; HTTP only, made-up `.test` names; backups by hand.

