# TEMP chai: ensure the LoopFollow Notification Service App ID has the LoopFollow
# App Group capability (with the APP_GROUP_IDS setting) and an explicit app-group
# association, so a regenerated provisioning profile includes the group.
# Prints state only; never prints secret values.
require 'spaceship'

APP_GROUP = 'group.com.RN4R6FYB96.LoopFollow'
APP_ID    = 'com.RN4R6FYB96.LoopFollow.LoopFollowNotificationService'
GROUP_OPTION_KEY = APP_GROUP

token = Spaceship::ConnectAPI::Token.create(
  key_id: ENV.fetch('FASTLANE_KEY_ID'),
  issuer_id: ENV.fetch('FASTLANE_ISSUER_ID'),
  key: ENV.fetch('FASTLANE_KEY')
)
Spaceship::ConnectAPI.token = token
client = Spaceship::ConnectAPI.client

def setting_key(s)
  (s['key'] || s[:key]).to_s
end

def option_key(o)
  (o['key'] || o[:key]).to_s
end

def option_enabled?(o)
  v = o['enabled']
  v = o[:enabled] if v.nil?
  v
end

def cap_has_group?(cap, group)
  return false unless cap && cap.settings
  Array(cap.settings).any? do |s|
    next false unless setting_key(s) == 'APP_GROUP_IDS'
    Array(s['options'] || s[:options]).any? { |o| option_key(o) == group && option_enabled?(o) }
  end
end

# 1) Bundle ID
bundle_id = Spaceship::ConnectAPI::BundleId.find(APP_ID)
abort("bundle ID not found: #{APP_ID}") unless bundle_id
puts "bundleId resource id=#{bundle_id.id} identifier=#{bundle_id.identifier}"

# 2) APP_GROUPS capability carrying the group setting
caps = bundle_id.get_capabilities
puts "capabilities: #{caps.map(&:capability_type).inspect}"
cap = caps.find { |c| c.capability_type == 'APP_GROUPS' }
group_setting = [{ 'key' => 'APP_GROUP_IDS', 'options' => [{ 'key' => GROUP_OPTION_KEY, 'enabled' => true }] }]

if cap.nil?
  puts 'APP_GROUPS capability missing -> creating with APP_GROUP_IDS setting'
  bundle_id.create_capability(Spaceship::ConnectAPI::BundleIdCapability::Type::APP_GROUPS, settings: group_setting)
elsif cap_has_group?(cap, APP_GROUP)
  puts 'APP_GROUPS capability already has the target group setting'
else
  puts 'APP_GROUPS capability present but target group setting missing -> patching configuration'
  cap.update!(enabled: true, settings: group_setting)
end

# 3) Explicit bundleId <-> appGroup association (best effort)
agid = nil
begin
  resp = client.get('v1/appGroups', { filter: { identifier: APP_GROUP }, limit: 1 })
  data = (resp.body && resp.body['data']) || []
  agid = data.first && data.first['id']
rescue => e
  puts "appGroups filtered lookup raised (endpoint may be unreadable for API keys): #{e.class}"
end
if agid.nil?
  begin
    resp = client.get('v1/appGroups', { limit: 200 })
    data = (resp.body && resp.body['data']) || []
    match = data.find { |g| (g.dig('attributes', 'identifier') || '').end_with?('RN4R6FYB96.LoopFollow') }
    agid = match && match['id']
  rescue => e
    puts "appGroups list lookup raised: #{e.class}"
  end
end

if agid
  body = {
    data: {
      type: 'bundleIdAppGroups',
      relationships: {
        bundleId: { data: { type: 'bundleIds', id: bundle_id.id } },
        appGroup: { data: { type: 'appGroups', id: agid } }
      }
    }
  }
  begin
    client.post('v1/bundleIdAppGroups', body)
    puts "linked app group resource #{agid} to bundle id #{bundle_id.id}"
  rescue => e
    msg = e.message.to_s
    if msg.include?('409') || msg.downcase.include?('already')
      puts 'association already exists (409) - fine'
    else
      puts "association POST failed: #{e.class}: #{msg[0, 300]}"
    end
  end
else
  puts 'app group resource id not resolvable via API; skipping explicit association (any existing portal assignment is still valid)'
end

puts 'TEMP associate script finished'