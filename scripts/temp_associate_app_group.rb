# TEMP chai v3: enable the APP_GROUPS capability (plain flag) on the LoopFollow
# Notification Service App ID, attempt an explicit bundleId<->appGroup association,
# and dump current association state. Prints state only; never prints secrets.
require 'spaceship'

APP_GROUP = 'group.com.RN4R6FYB96.LoopFollow'
APP_ID    = 'com.RN4R6FYB96.LoopFollow.LoopFollowNotificationService'

token = Spaceship::ConnectAPI::Token.create(
  key_id: ENV.fetch('FASTLANE_KEY_ID'),
  issuer_id: ENV.fetch('FASTLANE_ISSUER_ID'),
  key: ENV.fetch('FASTLANE_KEY')
)
Spaceship::ConnectAPI.token = token
client = Spaceship::ConnectAPI.client

# 1) Bundle ID
bundle_id = Spaceship::ConnectAPI::BundleId.find(APP_ID)
abort("bundle ID not found: #{APP_ID}") unless bundle_id
puts "bundleId resource id=#{bundle_id.id} identifier=#{bundle_id.identifier}"

# 2) Current capabilities (plain flags; APP_GROUP_IDS is NOT a valid setting key)
caps = bundle_id.get_capabilities
puts "capabilities: #{caps.map(&:capability_type).inspect}"
cap = caps.find { |c| c.capability_type == 'APP_GROUPS' }
if cap.nil?
  puts 'APP_GROUPS capability missing -> enabling (plain flag, no settings)'
  bundle_id.create_capability(Spaceship::ConnectAPI::BundleIdCapability::Type::APP_GROUPS)
  puts 'APP_GROUPS capability enabled'
else
  puts 'APP_GROUPS capability already enabled'
end

# 3) Dump existing bundleIdAppGroups associations (diagnostics, read-only)
begin
  resp = client.get('v1/bundleIdAppGroups', { limit: 200 })
  data = (resp.body && resp.body['data']) || []
  puts "existing bundleIdAppGroups associations: #{data.size}"
  data.each do |a|
    rels = a['relationships'] || a.dig('attributes', 'relationships') || {}
    bid = rels.dig('bundleId', 'data', 'id')
    ag  = rels.dig('appGroup', 'data', 'id')
    puts "  association: bundleId=#{bid} appGroup=#{ag}"
  end
rescue => e
  puts "association dump failed: #{e.class}: #{e.message.to_s[0, 200]}"
end

# 4) Resolve the app group resource id
agid = nil
begin
  resp = client.get('v1/appGroups', { filter: { identifier: APP_GROUP }, limit: 1 })
  data = (resp.body && resp.body['data']) || []
  agid = data.first && data.first['id']
rescue => e
  puts "appGroups filtered lookup raised (endpoint may be unreadable for API keys): #{e.class}: #{e.message.to_s[0, 150]}"
end
if agid.nil?
  begin
    resp = client.get('v1/appGroups', { limit: 200 })
    data = (resp.body && resp.body['data']) || []
    match = data.find { |g| (g.dig('attributes', 'identifier') || '').end_with?('RN4R6FYB96.LoopFollow') }
    agid = match && match['id']
  rescue => e
    puts "appGroups list lookup raised: #{e.class}: #{e.message.to_s[0, 150]}"
  end
end

# 5) Explicit association (best effort; 409 = already linked is fine)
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
  puts 'app group resource id not resolvable via API; skipping explicit association'
end

puts 'TEMP associate script v3 finished'