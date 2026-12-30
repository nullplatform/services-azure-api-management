#!/usr/bin/env bats
# Tests of the service scripts (service_apply, service_delete, read): the API a service
# is, what the platform lets it ask for in a shared instance, and what an update and a
# delete keep. np and tofu are stubbed (test_helper.bash).

# shellcheck disable=SC2030,SC2031  # each test sets its own platform configuration, on purpose
load test_helper

CREATED='{"path":"orders/v1","product_id":"","subscription_required":true,"display_name":"","api_url":"https://apim-example.azure-api.net/orders/v1","api_name":"orders-5d1e7c2a"}'

setup() {
  helper_setup
  service_fixture
  fixture links.json '{"results":[]}'
}

@test "create: the service is an empty API of the instance, waiting for links" {
  service_action create service_apply '{"path":"orders/v1"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .api_name)" = "orders-5d1e7c2a" ]
  [ "$(deployment_vars apply .api_management_name)" = "apim-example" ]
  [ "$(deployment_vars apply .resource_group_name)" = "rg-apim" ]
  [ "$(deployment_vars apply .path)" = "orders/v1" ]
  [ "$(deployment_vars apply .subscription_required)" = "true" ]
  [ "$(deployment_vars apply 'has("operations") or has("backend_url")')" = "false" ]
  [ "$(stored .api_url)" = "https://apim-example.azure-api.net/orders/v1" ]
  [ "$(stored .api_name)" = "orders-5d1e7c2a" ]
  [ "$(stored 'has("routes") or has("scope")')" = "false" ]
  not_logged '^import '
  [ ! -f "$FIXTURES/scope-list-application" ]
}

@test "update: keeps what the action does not carry, re-imports the API and protects it" {
  service_fixture "$CREATED"
  service_action update service_apply '{"display_name":"Orders API"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .path)" = "orders/v1" ]
  [ "$(deployment_vars apply .display_name)" = "Orders API" ]
  grep -qF "import azurerm_api_management_api.this $APIM/apis/orders-5d1e7c2a;rev=1" "$FIXTURES/tofu.log"
  not_logged 'azurerm_api_management_product_api|azurerm_api_management_backend|azurerm_api_management_api_operation'
}

@test "update: a stored product the platform no longer allows is refused" {
  service_fixture "$(echo "$CREATED" | jq -c '.product_id = "internal-apis"')"
  service_action update service_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"is not one this installation lets a service join"* ]]
  no_tofu_run
}

@test "delete: destroys the API, found again by its derived identifier" {
  service_fixture "$CREATED"
  service_action delete service_delete
  [ "$status" -eq 0 ]
  [ "$(deployment_vars destroy .api_name)" = "orders-5d1e7c2a" ]
  [ "$(deployment_vars destroy .api_management_name)" = "apim-example" ]
  grep -qF "import azurerm_api_management_api.this $APIM/apis/orders-5d1e7c2a;rev=1" "$FIXTURES/tofu.log"
  not_logged 'azurerm_api_management_backend'
}

@test "create: the path loses the slashes around it" {
  service_action create service_apply '{"path":"/sales/orders/"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .path)" = "sales/orders" ]
  [ "$(stored .path)" = "sales/orders" ]
}

@test "create: an invalid path is refused before tofu runs" {
  service_action create service_apply '{"path":"orders?x=1"}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"invalid path"* ]]
  no_tofu_run
}

@test "create: a path that starts or continues the path of another API is refused" {
  apis_fixture billing=sales/orders catalog=catalog/v1/
  for path in sales sales/orders/v1 SALES/Orders catalog catalog/v1/items sales/orders; do
    rm -f "$FIXTURES/tofu.log"
    service_action create service_apply '{"path":"'"$path"'"}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"overlaps the path of another API of apim-example"* ]]
    no_tofu_run
  done
  [[ "$output" == *"'sales/orders' (API billing)"* ]]
}

@test "create: a path that only shares text with another API's is free" {
  apis_fixture billing=sales/orders catalog=catalog/v1 root=
  for path in sales-v2 sales/orders-v2 sales/invoices catalog/v2 orders; do
    service_action create service_apply '{"path":"'"$path"'"}'
    [ "$status" -eq 0 ]
  done
  grep -q 'H @- https://management.azure.com/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-apim/providers/Microsoft.ApiManagement/service/apim-example/apis?api-version=' "$FIXTURES/curl.log"
}

@test "create: every page of the instance's APIs is checked" {
  jq -nc '{value: [{name: "a", properties: {path: "a"}}], nextLink: "https://management.azure.com/x/apis?api-version=1&page=2"}' >"$FIXTURES/apis.json"
  apis_fixture apis-2.json billing=sales/orders
  service_action create service_apply '{"path":"sales"}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"overlaps the path of another API"* ]]
}

@test "create: the token goes to Azure Resource Manager only, and never in a command line" {
  jq -nc '{value: [], nextLink: "https://attacker.test/apis?page=2"}' >"$FIXTURES/apis.json"
  service_action create service_apply '{"path":"orders"}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"continues outside Azure Resource Manager"* ]]
  [ "$(grep -c attacker "$FIXTURES/curl.log")" = "0" ]
  [ "$(sed 's/ <<< .*//' "$FIXTURES/curl.log" | grep -cE 'arm-token|REDACTED')" = "0" ]
  no_tofu_run
}

@test "create: nothing is applied when the APIs of the instance cannot be listed" {
  touch "$FIXTURES/apis-forbidden"
  service_action create service_apply '{"path":"orders"}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not list the APIs of apim-example: no rights"* ]]
  [[ "$output" == *"nothing was changed"* ]]
  rm "$FIXTURES/apis-forbidden"
  touch "$FIXTURES/token-denied"
  service_action create service_apply '{"path":"orders"}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not get an Azure token"* ]]
  no_tofu_run
}

@test "create: the path must be under the platform's prefix when it sets one" {
  export APIM_PATH_PREFIX="/teams/payments/"
  for path in orders teams teams/payments teams/payments-v2/orders; do
    service_action create service_apply '{"path":"'"$path"'"}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"must start with 'teams/payments/'"* ]]
  done
  no_tofu_run
  service_action create service_apply '{"path":"teams/payments/orders"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .path)" = "teams/payments/orders" ]
}

@test "create: product, subscription and display name come from the parameters" {
  export APIM_ALLOWED_PRODUCTS="partners, internal-apis" APIM_ALLOW_ANONYMOUS=true
  service_action create service_apply '{"path":"orders","product_id":"internal-apis","subscription_required":false,"display_name":"Orders API"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .product_id)" = "internal-apis" ]
  [ "$(deployment_vars apply .subscription_required)" = "false" ]
  [ "$(deployment_vars apply .display_name)" = "Orders API" ]
  [ "$(stored .subscription_required)" = "false" ]
  [ "$(stored .effective_product_id)" = "internal-apis" ]
}

@test "create: a product the platform does not list is refused, and none is listed by default" {
  service_action create service_apply '{"path":"orders","product_id":"internal-apis"}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"the product 'internal-apis' is not one this installation lets a service join (APIM_ALLOWED_PRODUCTS: none)"* ]]
  export APIM_ALLOWED_PRODUCTS="partners,internal-apis-v2"
  for product in internal-apis unlimited Partners; do
    service_action create service_apply '{"path":"orders","product_id":"'"$product"'"}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"is not one this installation lets a service join"* ]]
  done
  no_tofu_run
}

@test "create: the platform's default product applies when the service chooses none" {
  export APIM_DEFAULT_PRODUCT="authenticated" APIM_ALLOWED_PRODUCTS="partners"
  service_action create service_apply '{"path":"orders"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .product_id)" = "authenticated" ]
  [ "$(stored .product_id)" = "" ]
  [ "$(stored .effective_product_id)" = "authenticated" ]
  service_action create service_apply '{"path":"orders","product_id":"partners"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .product_id)" = "partners" ]
  service_action create service_apply '{"path":"orders","product_id":"other"}'
  [ "$status" -ne 0 ]
}

@test "create: the platform sets the instance, its subscription and the gateway URL" {
  export APIM_SUBSCRIPTION_ID="99999999-9999-9999-9999-999999999999"
  export APIM_GATEWAY_URL="https://api.example.com/"
  service_action create service_apply '{"path":"orders","api_management_name":"someone-else","resource_group_name":"other"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .subscription_id)" = "99999999-9999-9999-9999-999999999999" ]
  [ "$(deployment_vars apply .api_management_name)" = "apim-example" ]
  [ "$(deployment_vars apply .resource_group_name)" = "rg-apim" ]
  [ "$(stored .api_url)" = "https://api.example.com/orders" ]
}

@test "create: no instance configured is refused" {
  unset APIM_NAME
  service_action create service_apply '{"path":"orders"}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"set APIM_NAME"* ]]
}

@test "update: the API is always the service's own, whatever its attributes or the action say" {
  service_fixture "$(echo "$CREATED" | jq -c '.api_name = "someone-else" | .api_id = "/other"')"
  service_action update service_apply '{"api_name":"another-api"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .api_name)" = "orders-5d1e7c2a" ]
  [ "$(jq -r .api_name "$FIXTURES/service-results.json")" = "orders-5d1e7c2a" ]
}

@test "update: the service's own API is not a conflict, another one still is" {
  service_fixture "$CREATED"
  apis_fixture "orders-5d1e7c2a;rev=1=orders/v1" billing=sales/orders
  service_action update service_apply
  [ "$status" -eq 0 ]
  service_action update service_apply '{"path":"orders/v2"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .path)" = "orders/v2" ]
  rm -f "$FIXTURES/tofu.log"
  service_action update service_apply '{"path":"sales/orders/v1"}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"overlaps the path of another API"* ]]
  no_tofu_run
}

@test "update: the product link is re-imported when the API has a product" {
  export APIM_ALLOWED_PRODUCTS="internal-apis"
  service_fixture "$(echo "$CREATED" | jq -c '.product_id = "internal-apis"')"
  service_action update service_apply
  [ "$status" -eq 0 ]
  grep -qF "import azurerm_api_management_product_api.this[0] $APIM/products/internal-apis/apis/orders-5d1e7c2a" "$FIXTURES/tofu.log"
}

@test "update: a change that would recreate the API is refused; leaving a product is not" {
  service_fixture "$CREATED"
  fixture plan-deletes 'azurerm_api_management_product_api.this[0]'
  service_action update service_apply
  [ "$status" -eq 0 ]
  printf 'azurerm_api_management_api.this\n' >"$FIXTURES/plan-deletes"
  rm -f "$FIXTURES/tofu.log"
  service_action update service_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"would destroy and recreate: azurerm_api_management_api.this"* ]]
  not_logged '^apply '
}

@test "delete: refused while applications are linked" {
  service_fixture "$CREATED"
  fixture links.json '{"results":[{"id":"link-1","status":"active","name":"app"}]}'
  service_action delete service_delete
  [ "$status" -ne 0 ]
  [[ "$output" == *"Unlink them before deleting the service"* ]]
  no_tofu_run
}

@test "delete: works for a service whose create stored nothing" {
  service_action delete service_delete
  [ "$status" -eq 0 ]
  [ "$(deployment_vars destroy .api_name)" = "orders-5d1e7c2a" ]
}

@test "read: returns the stored attributes" {
  service_fixture "$CREATED"
  service_action read read
  [ "$status" -eq 0 ]
  [ "$(jq -r .api_url "$FIXTURES/service-results.json")" = "https://apim-example.azure-api.net/orders/v1" ]
  [ "$(jq -r .path "$FIXTURES/service-results.json")" = "orders/v1" ]
}

@test "create: an API without a subscription is refused unless the platform allows it" {
  export APIM_DEFAULT_PRODUCT="authenticated"
  service_action create service_apply '{"path":"orders","subscription_required":false}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"APIM_ALLOW_ANONYMOUS"* ]]
  [ ! -f "$FIXTURES/tofu.log" ] || ! grep -q "apply" "$FIXTURES/tofu.log"
}

@test "create: a path with a dot segment is refused, whatever the prefix" {
  export APIM_PATH_PREFIX="teams/payments"
  for path in "teams/payments/../orders" "teams/payments/./orders" "teams/payments/.." "orders/../x"; do
    service_action create service_apply '{"path":"'"$path"'"}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"invalid path"* ]]
  done
  unset APIM_PATH_PREFIX
  service_action create service_apply '{"path":"sales/v1.2/orders"}'
  [ "$status" -eq 0 ]
}

@test "spec: the default values satisfy what the schema requires, or the platform refuses the specification" {
  run jq -e '.attributes as $a | ($a.schema.required // []) - ($a.values | keys) == []' "$BATS_TEST_DIRNAME/../specs/service-spec.json.tpl"
  [ "$status" -eq 0 ]
}

@test "create: a service without a path is refused" {
  service_action create service_apply '{}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"the path is required"* ]]
}

@test "delete: says why when the links cannot be listed, and deletes nothing" {
  service_fixture "$CREATED"
  rm -f "$FIXTURES/links.json"
  service_action delete service_delete
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not list the links of service"* ]]
  no_tofu_run
}

@test "delete: lists the links from the organization when the credential can, else from the account" {
  service_fixture "$CREATED"
  touch "$FIXTURES/organization-key"
  fixture links.json '{"results":[{"id":"link-1","status":"active","name":"app"}]}'
  service_action delete service_delete
  [ "$status" -ne 0 ]
  grep -q -- "--nrn organization=1 " "$FIXTURES/link-list.log"

  rm -f "$FIXTURES/organization-key" "$FIXTURES/link-list.log"
  service_action delete service_delete
  [ "$status" -ne 0 ]
  [[ "$output" == *"Unlink them before deleting the service"* ]]
  grep -q -- "--nrn organization=1:account=2 " "$FIXTURES/link-list.log"
}

@test "delete: refused when the organization list fails for anything but a refusal" {
  service_fixture "$CREATED"
  touch "$FIXTURES/organization-down"
  service_action delete service_delete
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not list the links of service"*"status 503"* ]]
  [ ! -f "$FIXTURES/link-list.log" ]
  no_tofu_run
}

