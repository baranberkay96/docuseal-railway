# DocuSeal 3 Document Signing (Postgres): Railway template spec

## Listing

| Field | Value |
|---|---|
| Name | **DocuSeal 3 Document Signing (Postgres)** (38 chars) |
| Description | Self-hosted e-signature: PDF forms, signing links, audit log. Postgres. (71 chars) |
| Category | Other |
| Tags | docuseal, e-signature, document-signing, docusign-alternative, pdf, postgres |
| Icon | `https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/svg/docuseal.svg` (200, image/svg+xml) |
| Repo | `baranberkay96/docuseal-railway`, service root `/services/docuseal` |

## Base market templates (checked 2026-11-14)

| Code | Name | Active / recent / total | Health | Stack | Problems |
|---|---|---|---|---|---|
| `IGoDnc` | DocuSeal | 521 / 83 / 1085 | 100 | repo `docusealco/docuseal-railway` (`FROM docuseal/docuseal`, unpinned), Postgres | **No volume:** uploaded and signed documents are on the container disk and lost on every redeploy; setup page open to the first visitor; public Postgres TCP proxy |
| `docuseal` | Docuseal (Open-Source E-Signature ...) | 47 / 5 / 73 | 100 | `docuseal/docuseal:latest`, Postgres 16, Redis | Volume at `/data` while upstream's `STORAGE_PATH` is not read (files still under `/data/docuseal`, works by accident); open setup page; empty `SMTP_*` variables |
| `docuseal-1` | Docuseal | 14 / 0 / 18 | 100 | `docuseal/docuseal` (untagged), Postgres 18, Redis | Open setup page; port 8080 domain while DocuSeal listens on 3000 |
| `docuseal-docusign-alternative` | DocuSeal - Open-Source DocuSign ... | 9 / 0 / 17 | 100 | `docuseal/docuseal:latest`, Postgres 18, Redis | No volume; open setup page |

Kept from the market: DocuSeal + Postgres topology, `/up` healthcheck, `FORCE_SSL=true`, generated `SECRET_KEY_BASE`. Separate Redis is not used: DocuSeal 3 starts its own Redis for Sidekiq inside the container when `REDIS_URL` is empty, which is upstream's documented single-container setup. Nothing copied (no licence on those repos).

## Improvements over market templates

1. **No claimable setup page.** Upstream has no environment-based admin bootstrap; the first visitor of `/setup` creates the admin and the account. The start script asks Postgres whether a user exists; if not, it runs DocuSeal on 127.0.0.1:39181 only, submits upstream's own setup form with `DOCUSEAL_ADMIN_*` values and a generated password, stops it, and only then starts DocuSeal on the public port. If setup fails three times it exits (fail closed).
2. **Documents persist:** volume at `/data/docuseal` (upstream `WORKDIR`; attachments, generated files). The market leader has no volume.
3. **Pinned by digest:** DocuSeal 3.3.6 and Postgres 18.
4. **Deploy-form values never fail the deploy** (STANDARD rule 29): invalid port, e-mail (DocuSeal's own regexp), app URL and wait time fall back with a warning; an unusable admin password locks the admin with a random one and the log explains the reset.
5. **Admin password reset and unlock** without database tools (`DOCUSEAL_RESET_ADMIN_PASSWORD=true`).
6. **Cold-start safe:** waits up to 10 minutes for Postgres before DocuSeal's boot-time migrations run.
7. **No empty SMTP variables:** DocuSeal switches to SMTP as soon as `SMTP_ADDRESS` exists, even empty; e-mail is configured in Settings > Email or by adding the variables.
8. No public TCP proxy on Postgres.

## Pinned versions

| Service | Source | Version | Released | Checked |
|---|---|---|---|---|
| DocuSeal | `docuseal/docuseal:3.3.6@sha256:df78e750ec0df42c121225875714487998048c9c80f412c1d5a0b9290887ba5c` (via `services/docuseal/Dockerfile`) | 3.3.6 | 2026-11-09 | 2026-11-14 |
| Postgres | `ghcr.io/railwayapp-templates/postgres-ssl:18@sha256:4fc833b43d2aaf6ecc9b18615f5533602b723a32d0e2efe2dae8ca0f7217c863` | 18 | Railway base | 2026-11-14 |

## Architecture

```
signers and senders (browser), API / webhook clients
        │ HTTPS
        ▼
Railway edge ──► [DocuSeal :3000]  railway-start → puma (Rails) + embedded Sidekiq + embedded redis-server 127.0.0.1:16379
                    │ pg                          │ files
                    ▼                             ▼
               [Postgres :5432]            volume /data/docuseal
                    volume
```

Start sequence of `railway-start`: sanitize values → `has_users.rb` (pg gem, waits up to `DOCUSEAL_WAIT_SECONDS`=600 for Postgres) → if no user: puma on 127.0.0.1:39181 + `setup.rb` (GET `/setup`, POST the form with the CSRF token) → stop → optional `rails runner reset_password.rb` → `exec bundle exec puma -C /app/config/puma.rb --dir /app` without the admin password in its environment.

## Services

### DocuSeal

- Source: repo `baranberkay96/docuseal-railway`, root `/services/docuseal` (upstream image + start script + Ruby helpers; helper tests run at build time under BusyBox)
- Healthcheck `/up`, timeout 900 s; public domain, target port 3000; volume `/data/docuseal`; restart ON_FAILURE (10); 1 replica (volume)

| Variable | Default | Description |
|---|---|---|
| `PORT` | `3000` | Listener |
| `DATABASE_URL` | `${{Postgres.DATABASE_URL}}` | Database |
| `SECRET_KEY_BASE` | `${{secret(128, hex)}}` | Sessions and encryption of stored settings and signing keys |
| `FORCE_SSL` | `true` | HTTPS cookies, HSTS |
| `DOCUSEAL_ADMIN_EMAIL` | `admin@example.com` | First admin login |
| `DOCUSEAL_ADMIN_PASSWORD` | `${{secret(24, alnum)}}` | First admin password |
| `DOCUSEAL_COMPANY_NAME` | `DocuSeal` | Account name |
| `DOCUSEAL_APP_URL` | `https://${{RAILWAY_PUBLIC_DOMAIN}}` | Base URL of signing links |
| `DOCUSEAL_RESET_ADMIN_PASSWORD` | `false` | Password reset switch |

Not exposed but honoured: `DOCUSEAL_ADMIN_FIRST_NAME` (Admin), `DOCUSEAL_ADMIN_LAST_NAME` (User), `DOCUSEAL_TIMEZONE` (UTC), `DOCUSEAL_LOCALE` (en-US), `DOCUSEAL_WAIT_SECONDS` (600), every upstream variable (`SMTP_*`, `S3_ATTACHMENTS_BUCKET` and `AWS_*`, `REDIS_URL`, `WEB_CONCURRENCY`, `RAILS_MAX_THREADS`, `SIDEKIQ_THREADS`, `LOG_FORMATTER`).

### Postgres

Railway's Postgres definition, digest-pinned, volume `/var/lib/postgresql/data`, no TCP proxy.

## Resource estimate

Measured on Railway (test deploy 2026-11-14, 60 s samples over 40 min, including a PDF upload and a submission):

| Service | RAM idle | CPU idle | Volume |
|---|---|---|---|
| DocuSeal | 173-198 MiB (puma + Sidekiq + embedded Redis) | < 0.02 vCPU | documents; grows with uploads |
| Postgres | 77-111 MiB | ~0 | ~0.1 GB at start |

Total idle ≈ 0.3 GB RAM → about $3/month RAM + CPU and volumes by size: roughly **$3-4/month idle**. Metrics peaked at 421 MiB during a redeploy (old and new deployment overlap).

Plans: Trial (1 GB per service) fits. Free (0.5 GB per service): DocuSeal was redeployed with a 0.5 GB / 1 vCPU limit and started, served sign-in, the template and the signing link (176-179 MiB idle). Large PDFs (rendering, field detection) may need more; the README says so. The first start boots DocuSeal twice in a row (loopback setup, then public), not in parallel, so it needs no extra memory.

## Verification checklist

Run on the pre-publish test deploy (2026-11-14), all passed:

- [x] Build: helper tests under the image's BusyBox shell (27 checks) and Ruby syntax checks pass; DocuSeal SUCCESS; `/up` 200 after the loopback setup.
- [x] Setup closed: anonymous `GET /setup` → 302 to `/sign_in`; sign-in with a guessed password → 422.
- [x] Sign-in with `DOCUSEAL_ADMIN_EMAIL`/`DOCUSEAL_ADMIN_PASSWORD` → 303 to the dashboard.
- [x] Upload a PDF through the web form (`/templates_upload`) → template created; API key revealed with the admin password; `PUT /api/templates/{id}` adds a signature field; template share link `/d/{slug}` → 200.
- [x] `POST /api/submissions` → submitter with signing link `/s/{slug}`; anonymous signer opens it → 200 with the document; the stored PDF downloads.
- [x] Redeploy with a 0.5 GB limit: start script logs "already has a user" (no second setup), sign-in, template, document and signing link survive; `/setup` still closed.

After publishing: the post-publish deploy by the real template id (ship.py publish).

## Open questions

- Invalid deploy-form values (e-mail, short password, URL, port) were covered by the BusyBox tests at build time, not by a live deploy (API rate limits during this run).
- The loopback setup depends on the field names of upstream's setup form (`user[...]`, `account[...]`, `encrypted_config[value]`). A future DocuSeal release that renames them makes the first start fail closed (service restarts, setup page never exposed); re-check on upgrades.
- E-mail is SMTP-only upstream; on non-Pro Railway plans users share signing links manually.
- Completing a signature (signer submits the form) was not automated; the signing page loads with the document.
