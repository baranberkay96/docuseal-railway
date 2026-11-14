# frozen_string_literal: true

# First-run setup of DocuSeal over loopback, written for this Railway template.
#
# DocuSeal creates its first (admin) user through the public /setup page, and
# whoever submits it first owns the instance. railway-start runs DocuSeal on
# 127.0.0.1 only and this script submits upstream's own setup form there with
# the values from the environment, before the public port is opened.
#
# Plain Ruby (net/http), no gems. Values come from the environment:
#   SETUP_BASE_URL, SETUP_EMAIL, SETUP_PASSWORD, SETUP_FIRST_NAME,
#   SETUP_LAST_NAME, SETUP_COMPANY, SETUP_APP_URL, SETUP_TIMEZONE, SETUP_LOCALE
# Exit codes: 0 setup completed now, 10 already set up, 1 failed.

require 'net/http'
require 'uri'
require 'cgi'

BASE = URI(ENV.fetch('SETUP_BASE_URL'))
READY_TIMEOUT = Integer(ENV.fetch('SETUP_READY_TIMEOUT', '600'))

def log(msg)
  warn "[railway-setup] #{msg}"
end

def http
  Net::HTTP.start(BASE.host, BASE.port, open_timeout: 5, read_timeout: 120) { |h| yield h }
end

def wait_until_ready
  deadline = Time.now + READY_TIMEOUT
  loop do
    begin
      code = http { |h| h.get('/up').code }
      return true if code == '200'
    rescue StandardError
      nil
    end
    return false if Time.now > deadline

    sleep 2
  end
end

def cookie_header(response)
  Array(response.get_fields('set-cookie')).map { |c| c.split(';', 2).first }.join('; ')
end

def form_token(html)
  html[/name="authenticity_token" value="([^"]+)"/, 1] || html[/<meta name="csrf-token" content="([^"]+)"/, 1]
end

def error_text(html)
  CGI.unescapeHTML(html.gsub(/<script.*?<\/script>/m, '').gsub(/<[^>]+>/, ' ').squeeze(' '))
     .scan(/[^.]*(?:invalid|blank|taken|too short|too long|should be)[^.]*/i).first(3).join(' / ')[0, 300]
end

unless wait_until_ready
  log "DocuSeal did not answer on #{BASE} within #{READY_TIMEOUT}s"
  exit 1
end

page = http { |h| h.get('/setup') }
if page.is_a?(Net::HTTPRedirection)
  log 'DocuSeal already has a user; setup is closed'
  exit 10
end
unless page.is_a?(Net::HTTPSuccess) && (token = form_token(page.body.to_s))
  log "unexpected answer from /setup: HTTP #{page.code}"
  exit 1
end

form = {
  'authenticity_token' => token,
  'user[first_name]' => ENV.fetch('SETUP_FIRST_NAME'),
  'user[last_name]' => ENV.fetch('SETUP_LAST_NAME'),
  'user[email]' => ENV.fetch('SETUP_EMAIL'),
  'user[password]' => ENV.fetch('SETUP_PASSWORD'),
  'account[name]' => ENV.fetch('SETUP_COMPANY'),
  'account[timezone]' => ENV.fetch('SETUP_TIMEZONE', 'UTC'),
  'account[locale]' => ENV.fetch('SETUP_LOCALE', 'en-US'),
  'encrypted_config[value]' => ENV.fetch('SETUP_APP_URL')
}

request = Net::HTTP::Post.new('/setup')
request['Cookie'] = cookie_header(page)
request.set_form_data(form)
result = http { |h| h.request(request) }

if result.is_a?(Net::HTTPRedirection) && !result['location'].to_s.include?('/setup')
  log 'first user and account created'
  exit 0
end

log "setup was refused (HTTP #{result.code}): #{error_text(result.body.to_s)}"
exit 1
