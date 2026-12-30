#!/usr/bin/env bats
# Tests of the link scripts (link_apply, link_delete): how the routes of a link become
# operations of the service's API, which scope each forwards to, what two links may not
# share, and what an unlink removes. np, tofu and curl are stubbed (test_helper.bash).

# shellcheck disable=SC2030,SC2031  # each test sets its own platform configuration, on purpose
load test_helper

LINK8="9b2c6fbb"
API="orders-5d1e7c2a"

setup() {
  helper_setup
  service_fixture '{"path":"orders/v1","subscription_required":true,"api_url":"https://apim-example.azure-api.net/orders/v1","api_name":"orders-5d1e7c2a"}'
  fixture scopes.json "{\"results\":[$(scope 101 main main-orders.internal.example.com),$(scope 102 canary canary-orders.internal.example.com inactive)]}"
}

@test "link: each method of each route is an operation that forwards to the domain of its scope" {
  link_action create link_apply '{"routes":[{"path":"/orders","methods":["GET","post"],"scope":"main"},{"path":"/orders/:id","methods":["GET"],"scope":"canary"}]}'
  [ "$status" -eq 0 ]
  [ "$(cat "$FIXTURES/scope-list-application")" = "10" ]
  [ "$(link_vars apply .api_name)" = "$API" ]
  [ "$(link_vars apply .link_id)" = "9b2c6fbb-0000-0000-0000-000000000000" ]
  [ "$(link_vars apply '.backends | to_entries | map("\(.key)=\(.value)") | join(",")')" = "$API-$LINK8-101=https://main-orders.internal.example.com,$API-$LINK8-102=https://canary-orders.internal.example.com" ]
  [ "$(link_vars apply '[.operations[] | "\(.method) \(.path) \(.backend)"] | join(",")')" = "GET /orders $API-$LINK8-101,POST /orders $API-$LINK8-101,GET /orders/{id} $API-$LINK8-102" ]
  [ "$(link_vars apply '[.operations[].id | test("^9b2c6fbb-(get|post)-orders(-id)?-[0-9a-f]{8}$")] | all')" = "true" ]
  [ "$(link_vars apply .backend_validate_certificate)" = "true" ]
  not_logged '^import '
}

@test "link: the application receives the URL of the API and of each path" {
  link_action create link_apply '{"routes":[{"path":"/orders","methods":["GET"],"scope":"main"},{"path":"/files/*","scope":"main"}]}'
  [ "$status" -eq 0 ]
  [ "$(jq -r .attributes.apim_api_url "$FIXTURES/patch.json")" = "https://apim-example.azure-api.net/orders/v1" ]
  [ "$(jq -r '.attributes.endpoints | join(",")' "$FIXTURES/patch.json")" = "https://apim-example.azure-api.net/orders/v1/orders,https://apim-example.azure-api.net/orders/v1/files/*" ]
  [ "$(jq -r .attributes.apim_subscription_required "$FIXTURES/patch.json")" = "true" ]
  [ "$(jq -r '.attributes.routes[1] | "\(.path) \(.methods | length) \(.scope)"' "$FIXTURES/patch.json")" = "/files/* 7 main" ]
  [ "$(jq -r '.managed.operations | length' "$FIXTURES/results.json")" = "8" ]
  [ "$(jq -r '.managed.backends | join(",")' "$FIXTURES/results.json")" = "$API-$LINK8-101" ]
  [ "$(cat "$FIXTURES/action-id")" = "action-1" ]
}

@test "link: methods default to every verb, and the same route keeps its operation id" {
  link_action create link_apply '{"routes":[{"path":"/","scope":"main"}]}'
  [ "$status" -eq 0 ]
  [ "$(link_vars apply '[.operations[].method] | join(",")')" = "GET,POST,PUT,PATCH,DELETE,HEAD,OPTIONS" ]
  first=$(link_vars apply '.operations[0].id')
  [[ "$first" == 9b2c6fbb-get-root-* ]]
  link_action update link_apply '{"routes":[{"path":"/","methods":["GET"],"scope":"main"},{"path":"/a.b","methods":["GET"],"scope":"main"},{"path":"/a-b","methods":["GET"],"scope":"main"}]}'
  [ "$status" -eq 0 ]
  [ "$(link_vars apply '.operations[0].id')" = "$first" ]
  [ "$(link_vars apply '[.operations[].id] | unique | length')" = "3" ]
}

@test "link: a route without a scope takes the application's only active scope in the link's dimensions" {
  link_action create link_apply '{"routes":[{"path":"/orders","methods":["GET"]}]}'
  [ "$status" -eq 0 ]
  [ "$(link_vars apply '.backends | keys | join(",")')" = "$API-$LINK8-101" ]
  [ "$(jq -r '.attributes.routes[0].scope' "$FIXTURES/patch.json")" = "main" ]
}

@test "link: without a scope, several active ones or none in the dimensions are refused" {
  fixture scopes.json "{\"results\":[$(scope 101 main a.example.com),$(scope 102 canary b.example.com)]}"
  link_action create link_apply '{"routes":[{"path":"/orders"}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"more than one scope"*"Name the scope on each route"* ]]
  fixture scopes.json "{\"results\":[$(scope 101 main a.example.com active production)]}"
  link_action create link_apply '{"routes":[{"path":"/orders"}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no scope for dimensions"* ]]
  no_tofu_run
}

@test "link: a scope the application does not have, deleted or without a domain is refused" {
  link_action create link_apply '{"routes":[{"path":"/orders","scope":"other"}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"application 10 has no scope 'other'"* ]]
  fixture scopes.json "{\"results\":[$(scope 101 main a.example.com deleted)]}"
  link_action create link_apply '{"routes":[{"path":"/orders","scope":"main"}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no scope 'main'"* ]]
  fixture scopes.json "{\"results\":[$(scope 101 main "To be defined")]}"
  link_action create link_apply '{"routes":[{"path":"/orders","scope":"main"}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no domain yet"* ]]
  no_tofu_run
}

@test "link: the scopes are the linking application's own, read from the link when the notification lacks it" {
  export LINK_JSON='{"id":"9b2c6fbb-0000-0000-0000-000000000000"}'
  fixture link-9b2c6fbb-0000-0000-0000-000000000000.json '{"id":"9b2c6fbb-0000-0000-0000-000000000000","entity_nrn":"organization=1:account=2:namespace=3:application=77","dimensions":{"environment":"development"},"attributes":{}}'
  link_action create link_apply '{"routes":[{"path":"/orders","scope":"main"}]}'
  [ "$status" -eq 0 ]
  [ "$(cat "$FIXTURES/scope-list-application")" = "77" ]
  fixture link-9b2c6fbb-0000-0000-0000-000000000000.json '{"id":"9b2c6fbb-0000-0000-0000-000000000000","entity_nrn":"organization=1:account=2:namespace=3","attributes":{}}'
  link_action create link_apply '{"routes":[{"path":"/orders","scope":"main"}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not belong to an application"* ]]
}

@test "link: invalid routes are refused before anything is asked of Azure" {
  for routes in '[]' '[{"path":"orders"}]' '[{"path":"/a//b"}]' '[{"path":"/a/../b"}]' '[{"path":"/a/./b"}]' \
    '[{"path":"/a/*/b"}]' '[{"path":"/a*"}]' '[{"path":"/a/:"}]' '[{"path":"/a/{id"}]' '[{"path":"/a?x=1"}]' \
    '[{"path":"/a","methods":[]}]' '[{"path":"/a","methods":["TRACE"]}]' '[{"path":"/a","scope":"Main Scope"}]' '"x"'; do
    link_action create link_apply '{"routes":'"$routes"'}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"invalid route"* ]] || [[ "$output" == *"has no routes"* ]]
  done
  no_tofu_run
  [ ! -f "$FIXTURES/curl.log" ]
}

@test "link: the same method and path twice in a link is refused, whatever the parameter is called" {
  link_action create link_apply '{"routes":[{"path":"/orders/:id","methods":["GET"],"scope":"main"},{"path":"/orders/{order}","scope":"main"}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"given more than once in this link: GET /orders/{}"* ]]
  no_tofu_run
}

@test "link: a method and path another link already exposes on the API is refused" {
  operations_fixture "aaaaaaaa-get-orders-id-00000000=GET=/orders/{orderId}" "aaaaaaaa-post-orders-00000000=POST=/orders"
  link_action create link_apply '{"routes":[{"path":"/orders/:id","methods":["GET","DELETE"],"scope":"main"}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"another link already exposes on this API: GET /orders/{id} (operation aaaaaaaa-get-orders-id-00000000)"* ]]
  no_tofu_run
  link_action create link_apply '{"routes":[{"path":"/orders/:id","methods":["DELETE"],"scope":"main"},{"path":"/orders","methods":["GET"],"scope":"main"}]}'
  [ "$status" -eq 0 ]
  grep -q "H @- https://management.azure.com$APIM/apis/$API/operations?api-version=" "$FIXTURES/curl.log"
}

@test "link-update: its own operations are not a conflict, and what it had is re-imported" {
  operations_fixture "$LINK8-get-orders-00000000=GET=/orders"
  link_action update link_apply '{"routes":[{"path":"/orders","methods":["GET"],"scope":"main"}]}' \
    '{"routes":[{"path":"/old","methods":["GET"],"scope":"main"}],"managed":{"operations":["9b2c6fbb-get-old-11111111"],"backends":["orders-5d1e7c2a-9b2c6fbb-999"]}}'
  [ "$status" -eq 0 ]
  [ "$(link_vars apply '[.operations[].path] | join(",")')" = "/orders" ]
  op=$(link_vars apply '.operations[0].id')
  grep -qF "import azurerm_api_management_api_operation.this[\"$op\"] $APIM/apis/$API/operations/$op" "$FIXTURES/tofu.log"
  grep -qF "import azurerm_api_management_api_operation_policy.this[\"$op\"] $APIM/apis/$API/operations/$op" "$FIXTURES/tofu.log"
  grep -qF "import azurerm_api_management_api_operation.this[\"9b2c6fbb-get-old-11111111\"] $APIM/apis/$API/operations/9b2c6fbb-get-old-11111111" "$FIXTURES/tofu.log"
  grep -qF "import azurerm_api_management_backend.this[\"$API-$LINK8-101\"] $APIM/backends/$API-$LINK8-101" "$FIXTURES/tofu.log"
  grep -qF "import azurerm_api_management_backend.this[\"$API-$LINK8-999\"] $APIM/backends/$API-$LINK8-999" "$FIXTURES/tofu.log"
}

@test "link-update: an action without routes keeps the ones the link has" {
  link_action update link_apply '{}' '{"routes":[{"path":"/kept","methods":["GET"],"scope":"main"}]}'
  [ "$status" -eq 0 ]
  [ "$(link_vars apply '[.operations[].path] | join(",")')" = "/kept" ]
}

@test "link: nothing is applied when the operations of the API cannot be listed" {
  touch "$FIXTURES/operations-forbidden"
  link_action create link_apply '{"routes":[{"path":"/orders","scope":"main"}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not list the operations of API $API of apim-example: no rights"* ]]
  [[ "$output" == *"nothing was changed"* ]]
  no_tofu_run
}

@test "link: refused while the service has no API" {
  service_fixture '{}'
  link_action create link_apply '{"routes":[{"path":"/orders","scope":"main"}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no API yet"* ]]
  [ ! -f "$FIXTURES/patch.json" ]
  no_tofu_run
}

@test "link: the platform decides the scheme and the certificate validation of the backends" {
  export APIM_BACKEND_SCHEME="http" APIM_BACKEND_VALIDATE_CERTIFICATE="false"
  link_action create link_apply '{"routes":[{"path":"/orders","scope":"main"}]}'
  [ "$status" -eq 0 ]
  [ "$(link_vars apply '.backends | to_entries[0].value')" = "http://main-orders.internal.example.com" ]
  [ "$(link_vars apply .backend_validate_certificate)" = "false" ]
}

@test "unlink: destroys only what the link stored as its own, found again by identifier" {
  link_action delete link_delete '{}' '{"routes":[{"path":"/orders","methods":["GET"],"scope":"main"}],"managed":{"operations":["9b2c6fbb-get-orders-11111111","9b2c6fbb-post-orders-22222222"],"backends":["orders-5d1e7c2a-9b2c6fbb-101"]}}'
  [ "$status" -eq 0 ]
  [ "$(link_vars destroy '[.operations[].id] | join(",")')" = "9b2c6fbb-get-orders-11111111,9b2c6fbb-post-orders-22222222" ]
  [ "$(link_vars destroy '.backends | keys | join(",")')" = "$API-$LINK8-101" ]
  grep -qF "import azurerm_api_management_api_operation.this[\"9b2c6fbb-get-orders-11111111\"] $APIM/apis/$API/operations/9b2c6fbb-get-orders-11111111" "$FIXTURES/tofu.log"
  grep -qF "import azurerm_api_management_backend.this[\"$API-$LINK8-101\"] $APIM/backends/$API-$LINK8-101" "$FIXTURES/tofu.log"
  [ ! -f "$FIXTURES/scope-list-application" ]
  [[ "$output" == *"2 operation(s) and 1 backend(s) deleted"* ]]
}

@test "unlink: a link that added nothing leaves Azure alone" {
  link_action delete link_delete
  [ "$status" -eq 0 ]
  [[ "$output" == *"had added nothing"* ]]
  [ ! -f "$FIXTURES/tofu.log" ]
}

@test "spec: the link asks for routes and exports only the API URL" {
  run jq -e '.attributes.schema as $s | ($s.required == ["routes"])
    and ([$s.properties | to_entries[] | select(.value.export == true) | .key] == ["apim_api_url"])
    and ($s.properties.routes.items.required == ["path"])' "$BATS_TEST_DIRNAME/../specs/links/connect.json.tpl"
  [ "$status" -eq 0 ]
}
