# TEMP chai v4: dump bundleIdAppGroups associations, ensure the LoopFollow App
# Group is explicitly associated with the Notification Service App ID, and dump
# state. Raw calls go through provisioning_request_client (Provisioning::Client).
# Prints state only; never prints secret values.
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
prc = client.provisioning_request_client

# 1) Bundle ID + capabilities
bundle_id = Spaceship::ConnectAPI::BundleId.find(APP_ID)
abort("bundle ID not found: #{APP_ID}") unless bundle_id
puts "bundleId resource id=#{bundle_id.id} identifier=#{bundle_id.identifier}"
caps = bundle_id.get_capabilities
puts "capabilities: #{caps.map(&:capability_type).inspect}"

# 2) Dump existing bundleIdAppGroups associations (diagnostics, read-only)
begin
  params = prc.build_params(filter: nil, includes: nil, fields: nil, limit: 200, sort: nil)
  resp = prc.get("v1/bundleIdAppGroups", params)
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

# 3) Resolve the app group resource id
agid = nil
begin
  params = prc.build_params(filter: { identifier: APP_GROUP }, includes: nil, fields: nil, limit: 1, sort: nil)
  resp = prc.get('v1/appGroups', params)
  data = (resp.body && resp.body['data']) || []
  agid = data.first && data.first['id']
rescue => e
  puts "appGroups filtered lookup raised: #{e.class}: #{e.message.to_s[0, 150]}"
end
if agid.nil?
  begin
    params = prc.build_params(filter: nil, includes: nil, fields: nil, limit: 200, sort: nil)
    resp = prc.get('v1/appGroups', params)
    data = (resp.body && resp.body['data']) || []
    match = data.find { |g| (g.dig('attributes', 'identifier') || '').end_with?('RN4R6FYB96.LoopFollow') }
    agid = match && match['id']
  rescue => e
    puts "appGroups list lookup raised: #{e.class}: #{e.message.to_s[0, 150]}"
  end
end

# 4) Explicit association (best effort; 409 = already linked is fine)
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
    prc.post('v1/bundleIdAppGroups', body)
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

puts 'TEMP associate script v4 finished'