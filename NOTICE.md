# NOTICE: DocuSeal template

## Software deployed

| Component | Version | Source | Licence | How it is used |
|---|---|---|---|---|
| DocuSeal | `3.3.6` (GitHub release 2026-11-09) | Docker Hub `docuseal/docuseal:3.3.6@sha256:df78e750ec0df42c121225875714487998048c9c80f412c1d5a0b9290887ba5c` (multi-arch index published by DocuSeal). Source: https://github.com/docusealco/docuseal/tree/3.3.6 | GNU Affero General Public License v3.0 with Additional Terms under section 7(b): a covered work must retain the original DocuSeal attribution in interactive user interfaces. Copyright 2023-2026 DocuSeal LLC. The image ships `LICENSE` and `LICENSE_ADDITIONAL_TERMS` in `/app`. | **Unmodified.** The image runs as published; a start script and helper scripts (below) are added next to it. No DocuSeal file is changed and the attribution in the UI is untouched. |
| PostgreSQL server | 18 | `ghcr.io/railwayapp-templates/postgres-ssl:18@sha256:4fc833b43d2aaf6ecc9b18615f5533602b723a32d0e2efe2dae8ca0f7217c863` (Railway) | PostgreSQL License | Database service, definition from Railway's Postgres template |

### AGPL-3.0 and where to get the source

DocuSeal is free software under the AGPL-3.0. This template deploys the upstream image without modification. The complete corresponding source of the deployed version is at https://github.com/docusealco/docuseal/tree/3.3.6, the licence at https://github.com/docusealco/docuseal/blob/3.3.6/LICENSE and the additional terms at https://github.com/docusealco/docuseal/blob/3.3.6/LICENSE_ADDITIONAL_TERMS. If you modify DocuSeal and offer it to users over a network, the AGPL requires you to offer them your modified source, and the attribution term applies.

## Written for this template

These files were written for this template and are not part of DocuSeal: `services/docuseal/Dockerfile`, `services/docuseal/railway-start.sh`, `services/docuseal/railway/setup.rb`, `services/docuseal/railway/has_users.rb`, `services/docuseal/railway/reset_password.rb`, `services/docuseal/test/railway-start.test.sh`, `template.json`, `TEMPLATE.md`, `README.md` and this file. They are a separate work that starts DocuSeal from the outside: the start script checks environment values, asks Postgres whether a user exists (`has_users.rb`, using the image's `pg` gem), runs DocuSeal's own puma command on 127.0.0.1 and submits DocuSeal's own `/setup` form there (`setup.rb`, plain Ruby `net/http`), and on request sets the admin password through DocuSeal's `User` model in `rails runner` (`reset_password.rb`). They contain no DocuSeal code. The Postgres service definition follows Railway's Postgres template.

The icon is the DocuSeal logo from the homarr-labs dashboard-icons collection, referenced by URL on jsDelivr. It identifies the software the template deploys; DocuSeal is a trademark of DocuSeal LLC.

## Upstream sources checked (2026-11-14, read only; nothing was executed locally)

| What | Source | Version |
|---|---|---|
| Releases | `gh api repos/docusealco/docuseal/releases` | `3.3.6` (2026-11-09) latest |
| Image tag and digest | Docker Hub registry API, `docuseal/docuseal` manifests for `3.3.6` and `latest` (same digest) | 2026-11-14 |
| Image build and start | `Dockerfile` (ruby 4.0.9 alpine, runs as root, `WORKDIR /data/docuseal`, `CMD bundle exec puma -C /app/config/puma.rb --dir /app`) | `3.3.6` |
| Start behaviour | `config/puma.rb` (embedded Sidekiq and Redis plugins), `lib/puma/plugin/redis_server.rb`, `lib/puma/plugin/sidekiq_embed.rb`, `config/dotenv.rb` (volume ownership, generated `SECRET_KEY_BASE` when empty, local Redis URL), `config/initializers/migrate.rb` (migrations on boot) | `3.3.6` |
| First run | `app/controllers/setup_controller.rb` (unauthenticated `/setup` creates the first user, account, app URL and signing certificate while no user exists), `app/views/setup/index.html.erb` (form fields), `app/controllers/application_controller.rb` | `3.3.6` |
| Validation | `app/models/user.rb` (`VALIDATE_EMAIL_REGEXP`, Devise lockable), `config/initializers/devise.rb` (password length 6-128) | `3.3.6` |
| Storage, SSL, e-mail | `config/storage.yml`, `config/environments/production.rb` (`FORCE_SSL`, SMTP variables), `app/controllers/email_smtp_settings_controller.rb`, `lib/action_mailer_configs_interceptor.rb` | `3.3.6` |
| Reference stack | `docker-compose.yml` (app + Postgres 18, volume `/data/docuseal`) | `3.3.6` |
| Licence | `LICENSE`, `LICENSE_ADDITIONAL_TERMS`, README "License" | `3.3.6` |

No environment-based admin bootstrap exists upstream (no seed task or `ADMIN_*` variable), which is why the setup is completed over loopback.

## Market templates reviewed

| Template | Source | Use |
|---|---|---|
| `IGoDnc` "DocuSeal" | repo `docusealco/docuseal-railway` (`FROM docuseal/docuseal`, unpinned), Postgres | Read for comparison only. Nothing copied. |
| `docuseal` | `docuseal/docuseal:latest`, Postgres 16, Redis | Read for comparison only. Nothing copied. |
| `docuseal-1` | `docuseal/docuseal`, Postgres 18, Redis | Read for comparison only. Nothing copied. |
| `docuseal-docusign-alternative` | `docuseal/docuseal:latest`, Postgres 18, Redis | Read for comparison only. Nothing copied. |

## Names and affiliation

DocuSeal is a product of DocuSeal LLC; DocuSign is a trademark of DocuSign, Inc. and is named only for comparison. This is a community template; it is not affiliated with, sponsored or endorsed by DocuSeal LLC, DocuSign or Railway.
