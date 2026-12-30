#!/usr/bin/env bats
# Tests of the link scripts (link_apply, link_delete): what the application receives, and
# that a link never reaches Azure. np and tofu are stubbed (test_helper.bash).

load test_helper

setup() {
  helper_setup
  service_fixture '{"path":"orders/v1","subscription_required":false,"api_url":"https://apim-example.azure-api.net/orders/v1","api_name":"orders-5d1e7c2a"}'
}

@test "link: the application receives the URL and the path of the API" {
  link_action create link_apply
  [ "$status" -eq 0 ]
  [ "$(jq -r .attributes.apim_api_url "$FIXTURES/patch.json")" = "https://apim-example.azure-api.net/orders/v1" ]
  [ "$(jq -r .attributes.apim_api_path "$FIXTURES/patch.json")" = "orders/v1" ]
  [ "$(jq -r .attributes.apim_subscription_required "$FIXTURES/patch.json")" = "false" ]
  [ "$(jq -r .apim_api_url "$FIXTURES/results.json")" = "https://apim-example.azure-api.net/orders/v1" ]
  [ "$(cat "$FIXTURES/action-id")" = "action-1" ]
  [ ! -f "$FIXTURES/tofu.log" ]
}

@test "link-update: the application receives the API's current URL" {
  service_fixture '{"path":"orders/v2","api_url":"https://apim-example.azure-api.net/orders/v2"}'
  link_action update link_apply
  [ "$status" -eq 0 ]
  [ "$(jq -r .attributes.apim_api_url "$FIXTURES/patch.json")" = "https://apim-example.azure-api.net/orders/v2" ]
  [ "$(jq -r .attributes.apim_subscription_required "$FIXTURES/patch.json")" = "true" ]
}

@test "link: refused while the service has no API" {
  service_fixture '{}'
  link_action create link_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no API yet"* ]]
  [ ! -f "$FIXTURES/patch.json" ]
}

@test "unlink: nothing to undo in Azure" {
  link_action delete link_delete
  [ "$status" -eq 0 ]
  [[ "$output" == *"Link link-1 removed"* ]]
  [ ! -f "$FIXTURES/tofu.log" ]
}
