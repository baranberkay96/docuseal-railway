# frozen_string_literal: true

# Written for this Railway template. Run with `rails runner`: sets the password
# of the admin user DOCUSEAL_ADMIN_EMAIL (or the first active admin) to
# RAILWAY_RESET_PASSWORD and unlocks the account.

email = ENV['DOCUSEAL_ADMIN_EMAIL'].to_s.strip.downcase
password = ENV.fetch('RAILWAY_RESET_PASSWORD')

user = User.find_by(email: email) if email.present?
user ||= User.where(role: User::ADMIN_ROLE, archived_at: nil).order(:id).first

if user.nil?
  warn '[railway-start] password reset: no admin user found'
  exit 1
end

user.password = password
user.locked_at = nil
user.failed_attempts = 0
user.unlock_token = nil

if user.save
  warn "[railway-start] password reset for #{user.email}"
else
  warn "[railway-start] password reset failed: #{user.errors.full_messages.join(', ')}"
  exit 1
end
