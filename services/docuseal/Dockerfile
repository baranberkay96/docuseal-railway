# syntax=docker/dockerfile:1
#
# DocuSeal for Railway: the official upstream image, unmodified, plus a start
# script and three small Ruby helpers (written for this template) that
#   - wait for Postgres on cold start,
#   - replace invalid deploy-form values with safe defaults instead of failing,
#   - complete DocuSeal's first-run setup on 127.0.0.1 with a generated admin
#     password before the public port opens, so /setup is never claimable,
#   - can reset the admin password from a variable.
# The script then execs the image's own command (puma with embedded Sidekiq
# and Redis).
#
# Upstream: https://github.com/docusealco/docuseal (AGPL-3.0 with section 7(b)
# attribution terms), image docuseal/docuseal, tag 3.3.6 (released
# 2026-11-09), pinned by multi-arch index digest (checked 2026-11-14).
FROM docuseal/docuseal:3.3.6@sha256:df78e750ec0df42c121225875714487998048c9c80f412c1d5a0b9290887ba5c

RUN mkdir -p /usr/local/lib/docuseal-railway/test
COPY --chmod=0755 railway-start.sh /usr/local/lib/docuseal-railway/railway-start.sh
COPY --chmod=0644 railway/setup.rb railway/has_users.rb railway/reset_password.rb /usr/local/lib/docuseal-railway/
COPY --chmod=0644 test/railway-start.test.sh /usr/local/lib/docuseal-railway/test/

# Fail the build, not the deploy: syntax checks and the helper tests under the
# image's own BusyBox shell.
RUN set -eux; \
    ln -s /usr/local/lib/docuseal-railway/railway-start.sh /usr/local/bin/railway-start; \
    sh -n /usr/local/lib/docuseal-railway/railway-start.sh; \
    for f in setup has_users reset_password; do ruby -c "/usr/local/lib/docuseal-railway/$f.rb"; done; \
    sh /usr/local/lib/docuseal-railway/test/railway-start.test.sh

WORKDIR /data/docuseal
EXPOSE 3000
CMD ["/usr/local/bin/railway-start"]
