# TEMP chai script - used by .github/workflows/chai-temp-app-group-fix.yml
# Associates the LoopFollow App Group with the LoopFollowNotificationService
# App ID via the App Store Connect API. Idempotent. Prints status only and
# never prints secret values.
require 'spaceship'

BUNDLE_ID = 'com.RN4R6FYB96.LoopFollow.LoopFollowNotificationService'
APP_GROUP = 'group.com.RN4R6FYB96.LoopFollow'

key_content = ENV.fetch('FASTLANE_KEY').gsub('\n', "\n")
token = Spaceship::ConnectAPI::Token.create(
  key_id: ENV.fetch('FASTLANE_KEY_ID'),
  issuer_id: ENV.fetch('FASTLANE_ISSUER_ID'),
  key: key_content
)
client = Spaceship::ConnectAPI::APIClient.new(token: token)

# 1. App ID must exist (created earlier by the Add Identifiers workflow).
bundle_items = client.get('bundleIds', { filter: { identifier: BUNDLE_ID } }).body['data'] || []
abort "ERROR: App ID #{BUNDLE_ID} not found - run the Add Identifiers workflow first" if bundle_items.empty?
bundle_id = bundle_items.first['id']
puts "App ID found: #{BUNDLE_ID} (id=#{bundle_id})"

# 2. App Group must exist.
group_items = client.get('appGroups', { limit: 200 }).body['data'] || []
group = group_items.find { |g| g.dig('attributes', 'identifier') == APP_GROUP }
abort "ERROR: App Group #{APP_GROUP} not found in the developer account" unless group
group_id = group['id']
puts "App Group found: #{APP_GROUP} (id=#{group_id})"

# 3. Safety net: ensure the APP_GROUPS capability is enabled on the App ID
#    (the Add Identifiers workflow already enables it).
cap_items = client.get("bundleIds/#{bundle_id}/bundleIdCapabilities").body['data'] || []
cap = cap_items.find { |c| c.dig('attributes', 'capabilityType') == 'APP_GROUPS' }
if cap.nil?
  puts 'APP_GROUPS capability missing - creating it'
  client.post('bundleIdCapabilities', {
    data: {
      type: 'bundleIdCapabilities',
      attributes: { capabilityType: 'APP_GROUPS', enabled: true },
      relationships: {
        bundleId: { data: { type: 'bundleIds', id: bundle_id } }
      }
    }
  })
else
  puts 'APP_GROUPS capability already present'
end

# 4. Associate the App Group with the App ID (idempotent).
begin
  client.post('bundleIdAppGroups', {
    data: {
      type: 'bundleIdAppGroups',
      relationships: {
        appGroup: { data: { type: 'appGroups', id: group_id } },
        bundleId: { data: { type: 'bundleIds', id: bundle_id } }
      }
    }
  })
  puts 'SUCCESS: App Group associated with App ID'
rescue StandardError => e
  msg = e.message.to_s.downcase
  if msg.include?('already') || msg.include?('duplicate') || msg.include?('conflict') || msg.include?('409')
    puts 'App Group association already exists - nothing to do'
  else
    raise
  end
end
