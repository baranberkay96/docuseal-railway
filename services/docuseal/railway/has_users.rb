# frozen_string_literal: true

# Written for this Railway template: tells railway-start whether DocuSeal's
# database already has a user (then the setup page is closed).
# Run with `bundle exec` from /app so the image's pg gem is used.
# Exit codes: 0 users exist, 1 no user yet (or tables not created),
# 2 database not reachable, 3 not a PostgreSQL DATABASE_URL.

require 'pg'

url = ENV['DATABASE_URL'].to_s
exit 3 unless url.match?(/\Apostgres(ql)?:/)

url += "#{url.include?('?') ? '&' : '?'}connect_timeout=5"

begin
  conn = PG.connect(url)
  table = conn.exec("SELECT to_regclass('public.users') IS NOT NULL").getvalue(0, 0)
  exit 1 unless table == 't'

  exit(conn.exec('SELECT 1 FROM users LIMIT 1').ntuples.positive? ? 0 : 1)
rescue PG::Error => e
  warn "[railway-start] database check: #{e.class}: #{e.message.lines.first.to_s.strip}"
  exit 2
ensure
  conn&.close
end
