#!/usr/bin/env bats
# Tests of the service scripts (service_apply, service_delete, read): where the API
# forwards to, how its operations are derived, and what an update and a delete keep. np and
# tofu are stubbed (test_helper.bash).

# shellcheck disable=SC2030,SC2031  # each test sets its own platform configuration, on purpose
load test_helper

ROUTES='[{"path":"/orders","methods":["GET","POST"]},{"path":"/orders/{id}","methods":["GET"]}]'
CREATED='{"path":"orders/v1","scope":"main","backend_url":"","definition_type":"routes","routes":[{"path":"/orders","methods":["GET"]}],"openapi_specification":"","product_id":"","subscription_required":true,"display_name":"","api_url":"https://apim-example.azure-api.net/orders/v1","api_name":"orders-5d1e7c2a"}'

setup() {
  helper_setup
  service_fixture
  fixture links.json '{"results":[]}'
  fixture scopes.json "{\"results\":[$(scope 101 main main-orders.internal.example.com),$(scope 102 canary canary-orders.internal.example.com)]}"
}

openapi_parameters() { # <contract>
  jq -nc --arg c "$1" '{path: "orders", scope: "main", definition_type: "openapi", openapi_specification: $c}'
}

@test "create: the API forwards to the domain of the chosen scope" {
  service_action create service_apply '{"path":"orders/v1","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
  [ "$(cat "$FIXTURES/scope-list-application")" = "10" ]
  [ "$(deployment_vars apply .backend_url)" = "https://main-orders.internal.example.com" ]
  [ "$(deployment_vars apply .api_name)" = "orders-5d1e7c2a" ]
  [ "$(deployment_vars apply .api_management_name)" = "apim-example" ]
  [ "$(deployment_vars apply .resource_group_name)" = "rg-apim" ]
  [ "$(deployment_vars apply .display_name)" = "Orders" ]
  [ "$(deployment_vars apply .subscription_required)" = "true" ]
  [ "$(deployment_vars apply .product_id)" = "" ]
  [ "$(stored .api_url)" = "https://apim-example.azure-api.net/orders/v1" ]
  [ "$(stored .backend_service_url)" = "https://main-orders.internal.example.com" ]
  [ "$(stored .scope_id)" = "101" ]
  [ "$(stored .api_id)" = "$APIM/apis/orders-5d1e7c2a" ]
  [ "$(jq -r .api_url "$FIXTURES/service-results.json")" = "https://apim-example.azure-api.net/orders/v1" ]
  not_logged '^import '
}

@test "create: each method of each route is an operation with a stable id" {
  service_action create service_apply '{"path":"orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply '.operations | length')" = "3" ]
  [ "$(deployment_vars apply '[.operations[] | "\(.method) \(.path)"] | join(",")')" = "GET /orders,POST /orders,GET /orders/{id}" ]
  [ "$(deployment_vars apply '[.operations[].id | test("^(get|post)-orders(-id)?-[0-9a-f]{8}$")] | all')" = "true" ]
  first=$(deployment_vars apply '.operations[0].id')
  service_action create service_apply '{"path":"orders","scope":"main","routes":[{"path":"/orders","methods":["get"]}]}'
  [ "$(deployment_vars apply '.operations[0].id')" = "$first" ]
}

@test "create: the root route and paths that differ in punctuation get their own operation" {
  service_action create service_apply '{"path":"orders","scope":"main","routes":[{"path":"/","methods":["GET"]},{"path":"/a/b","methods":["GET"]},{"path":"/a-b","methods":["GET"]}]}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply '.operations[0].id | test("^get-root-[0-9a-f]{8}$")')" = "true" ]
  [ "$(deployment_vars apply '[.operations[].id] | unique | length')" = "3" ]
}

@test "create: the path loses the slashes around it" {
  service_action create service_apply '{"path":"/sales/orders/","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .path)" = "sales/orders" ]
  [ "$(stored .path)" = "sales/orders" ]
}

@test "create: an invalid path is refused before tofu runs" {
  service_action create service_apply '{"path":"orders?x=1","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"invalid path"* ]]
  no_tofu_run
}

@test "create: a scope the application does not have is refused" {
  service_action create service_apply '{"path":"orders","scope":"other","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no scope 'other'"* ]]
  no_tofu_run
}

@test "create: a deleted scope is not a backend" {
  fixture scopes.json "{\"results\":[$(scope 101 main main-orders.internal.example.com deleted)]}"
  service_action create service_apply '{"path":"orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no scope 'main'"* ]]
}

@test "create: a scope without a domain is refused" {
  fixture scopes.json "{\"results\":[$(scope 101 main "")]}"
  service_action create service_apply '{"path":"orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no domain yet"* ]]
  no_tofu_run
}

@test "create: choosing a scope needs a service of an application" {
  service_fixture '{}' "organization=1:account=2"
  service_action create service_apply '{"path":"orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"needs a service that belongs to an application"* ]]
}

@test "create: a backend URL instead of a scope, for a domain the platform lists" {
  export APIM_ALLOW_BACKEND_URL=true APIM_BACKEND_URL_ALLOWED_HOSTS="example.org, *.example.com"
  service_action create service_apply '{"path":"orders","backend_url":"https://orders.example.com/api/","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .backend_url)" = "https://orders.example.com/api" ]
  [ "$(stored .scope_id)" = "" ]
  [ ! -f "$FIXTURES/scope-list-application" ]
}

@test "create: a scope and a backend URL together are refused, and so is neither" {
  export APIM_ALLOW_BACKEND_URL=true APIM_BACKEND_URL_ALLOWED_HOSTS="example.com"
  service_action create service_apply '{"path":"orders","scope":"main","backend_url":"https://orders.example.com","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"not both"* ]]
  service_action create service_apply '{"path":"orders","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"needs a backend"* ]]
  no_tofu_run
}

@test "create: a backend URL is refused unless the platform allows it" {
  service_action create service_apply '{"path":"orders","backend_url":"https://orders.example.com","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"only publishes scopes"* ]]
  export APIM_BACKEND_URL_ALLOWED_HOSTS="example.com"
  service_action create service_apply '{"path":"orders","backend_url":"https://orders.example.com","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"only publishes scopes"* ]]
  no_tofu_run
}

@test "create: a backend URL allowed without any domain listed is refused" {
  export APIM_ALLOW_BACKEND_URL=true
  service_action create service_apply '{"path":"orders","backend_url":"https://orders.example.com","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"is not one this installation publishes (APIM_BACKEND_URL_ALLOWED_HOSTS: none)"* ]]
  no_tofu_run
}

@test "create: a backend URL outside the listed domains is refused, by labels and not by text" {
  export APIM_ALLOW_BACKEND_URL=true APIM_BACKEND_URL_ALLOWED_HOSTS="example.com"
  for url in https://orders.example.org https://notexample.com https://example.com.attacker.test https://attacker.test/example.com; do
    service_action create service_apply '{"path":"orders","backend_url":"'"$url"'","routes":'"$ROUTES"'}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"is not one this installation publishes"* ]]
  done
  for url in https://example.com https://Orders.API.Example.com:8443/v1; do
    service_action create service_apply '{"path":"orders","backend_url":"'"$url"'","routes":'"$ROUTES"'}'
    [ "$status" -eq 0 ]
  done
  [ "$(deployment_vars apply .backend_url)" = "https://Orders.API.Example.com:8443/v1" ]
}

@test "create: credentials, addresses, localhost, queries and bare names are never a backend URL" {
  export APIM_ALLOW_BACKEND_URL=true APIM_BACKEND_URL_ALLOWED_HOSTS="example.com,localhost,1,0.1,svc,internal"
  for url in https://user:secret@orders.example.com https://orders.example.com@10.0.0.1 \
    https://10.0.0.1 http://169.254.169.254/metadata https://2130706433 https://0x7f.0.0.1 https://127.1 \
    'https://[::1]' 'https://[fd00::1]:8443' https://localhost https://api.localhost:8080 \
    'https://orders.example.com/?next=x' 'https://orders.example.com/#x' https://orders 'https://orders.example.com\@attacker.test'; do
    service_action create service_apply "$(jq -nc --arg u "$url" --argjson r "$ROUTES" '{path: "orders", backend_url: $u, routes: $r}')"
    [ "$status" -ne 0 ]
    [[ "$output" == *"invalid backend URL"* ]]
  done
  no_tofu_run
}

@test "create: a cluster or private suffix is a backend only when the platform lists it" {
  export APIM_ALLOW_BACKEND_URL=true APIM_BACKEND_URL_ALLOWED_HOSTS="example.com"
  for url in http://orders.default.svc http://orders.default.svc.cluster.local https://vault.corp.internal https://printer.local; do
    service_action create service_apply '{"path":"orders","backend_url":"'"$url"'","routes":'"$ROUTES"'}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"is not one this installation publishes"* ]]
  done
  no_tofu_run
  export APIM_BACKEND_URL_ALLOWED_HOSTS="example.com,apis.corp.internal"
  service_action create service_apply '{"path":"orders","backend_url":"https://orders.apis.corp.internal","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
  service_action create service_apply '{"path":"orders","backend_url":"https://vault.corp.internal","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
}

@test "create: a path that starts or continues the path of another API is refused" {
  apis_fixture billing=sales/orders catalog=catalog/v1/
  for path in sales sales/orders/v1 SALES/Orders catalog catalog/v1/items sales/orders; do
    rm -f "$FIXTURES/tofu.log"
    service_action create service_apply '{"path":"'"$path"'","scope":"main","routes":'"$ROUTES"'}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"overlaps the path of another API of apim-example"* ]]
    no_tofu_run
  done
  [[ "$output" == *"'sales/orders' (API billing)"* ]]
}

@test "create: a path that only shares text with another API's is free" {
  apis_fixture billing=sales/orders catalog=catalog/v1 root=
  for path in sales-v2 sales/orders-v2 sales/invoices catalog/v2 orders; do
    service_action create service_apply '{"path":"'"$path"'","scope":"main","routes":'"$ROUTES"'}'
    [ "$status" -eq 0 ]
  done
  grep -q 'H @- https://management.azure.com/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-apim/providers/Microsoft.ApiManagement/service/apim-example/apis?api-version=' "$FIXTURES/curl.log"
}

@test "create: every page of the instance's APIs is checked" {
  jq -nc '{value: [{name: "a", properties: {path: "a"}}], nextLink: "https://management.azure.com/x/apis?api-version=1&page=2"}' >"$FIXTURES/apis.json"
  apis_fixture apis-2.json billing=sales/orders
  service_action create service_apply '{"path":"sales","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"overlaps the path of another API"* ]]
}

@test "create: the token goes to Azure Resource Manager only, and never in a command line" {
  jq -nc '{value: [], nextLink: "https://attacker.test/apis?page=2"}' >"$FIXTURES/apis.json"
  service_action create service_apply '{"path":"orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"continues outside Azure Resource Manager"* ]]
  [ "$(grep -c attacker "$FIXTURES/curl.log")" = "0" ]
  [ "$(sed 's/ <<< .*//' "$FIXTURES/curl.log" | grep -cE 'arm-token|REDACTED')" = "0" ]
  no_tofu_run
}

@test "create: nothing is applied when the APIs of the instance cannot be listed" {
  touch "$FIXTURES/apis-forbidden"
  service_action create service_apply '{"path":"orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not list the APIs of apim-example: no rights"* ]]
  [[ "$output" == *"nothing was changed"* ]]
  rm "$FIXTURES/apis-forbidden"
  touch "$FIXTURES/token-denied"
  service_action create service_apply '{"path":"orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not get an Azure token"* ]]
  no_tofu_run
}

@test "create: the path must be under the platform's prefix when it sets one" {
  export APIM_PATH_PREFIX="/teams/payments/"
  for path in orders teams teams/payments teams/payments-v2/orders; do
    service_action create service_apply '{"path":"'"$path"'","scope":"main","routes":'"$ROUTES"'}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"must start with 'teams/payments/'"* ]]
  done
  no_tofu_run
  service_action create service_apply '{"path":"teams/payments/orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .path)" = "teams/payments/orders" ]
}

@test "create: routes without a method, with an unknown one or given twice are refused" {
  service_action create service_apply '{"path":"orders","scope":"main","routes":[{"path":"/orders","methods":[]}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"invalid route"* ]]
  service_action create service_apply '{"path":"orders","scope":"main","routes":[{"path":"orders","methods":["GET"]}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"invalid route"* ]]
  service_action create service_apply '{"path":"orders","scope":"main","routes":[{"path":"/orders","methods":["TRACE"]}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"invalid route"* ]]
  service_action create service_apply '{"path":"orders","scope":"main","routes":[{"path":"/orders","methods":["GET"]},{"path":"/orders","methods":["get"]}]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"more than once: GET /orders"* ]]
  service_action create service_apply '{"path":"orders","scope":"main","routes":[]}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"at least one route"* ]]
  no_tofu_run
}

@test "create: an OpenAPI 3 JSON contract is imported whole, without operations of its own" {
  contract='{"openapi":"3.0.1","info":{"title":"orders","version":"1"},"paths":{}}'
  service_action create service_apply "$(openapi_parameters "$contract" | jq -c '.routes = [{path: "/ignored", methods: ["GET"]}]')"
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .definition_type)" = "openapi" ]
  [ "$(deployment_vars apply .openapi_format)" = "openapi+json" ]
  [ "$(deployment_vars apply .openapi_specification)" = "$contract" ]
  [ "$(deployment_vars apply '.operations | length')" = "0" ]
  [ "$(stored .openapi_specification)" = "$contract" ]
}

@test "create: the format of the contract follows its content" {
  service_action create service_apply "$(openapi_parameters '{"swagger":"2.0","paths":{}}')"
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .openapi_format)" = "swagger-json" ]
  service_action create service_apply "$(openapi_parameters $'openapi: 3.0.1\ninfo:\n  title: orders\npaths: {}\n')"
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .openapi_format)" = "openapi" ]
}

@test "create: a contract that is not OpenAPI is refused before tofu runs" {
  service_action create service_apply '{"path":"orders","scope":"main","definition_type":"openapi","openapi_specification":""}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"needs the OpenAPI contract"* ]]
  service_action create service_apply "$(openapi_parameters '{"paths":{}}')"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not OpenAPI"* ]]
  service_action create service_apply "$(openapi_parameters $'swagger: "2.0"\npaths: {}\n')"
  [ "$status" -ne 0 ]
  [[ "$output" == *"Swagger 2 contract must be JSON"* ]]
  no_tofu_run
}

@test "create: product, subscription and display name come from the parameters" {
  export APIM_ALLOWED_PRODUCTS="partners, internal-apis" APIM_ALLOW_ANONYMOUS=true
  service_action create service_apply '{"path":"orders","scope":"main","product_id":"internal-apis","subscription_required":false,"display_name":"Orders API","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .product_id)" = "internal-apis" ]
  [ "$(deployment_vars apply .subscription_required)" = "false" ]
  [ "$(deployment_vars apply .display_name)" = "Orders API" ]
  [ "$(stored .subscription_required)" = "false" ]
  [ "$(stored .effective_product_id)" = "internal-apis" ]
}

@test "create: a product the platform does not list is refused, and none is listed by default" {
  service_action create service_apply '{"path":"orders","scope":"main","product_id":"internal-apis","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"the product 'internal-apis' is not one this installation lets a service join (APIM_ALLOWED_PRODUCTS: none)"* ]]
  export APIM_ALLOWED_PRODUCTS="partners,internal-apis-v2"
  for product in internal-apis unlimited Partners; do
    service_action create service_apply '{"path":"orders","scope":"main","product_id":"'"$product"'","routes":'"$ROUTES"'}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"is not one this installation lets a service join"* ]]
  done
  no_tofu_run
}

@test "create: the platform's default product applies when the service chooses none" {
  export APIM_DEFAULT_PRODUCT="authenticated" APIM_ALLOWED_PRODUCTS="partners"
  service_action create service_apply '{"path":"orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .product_id)" = "authenticated" ]
  [ "$(stored .product_id)" = "" ]
  [ "$(stored .effective_product_id)" = "authenticated" ]
  service_action create service_apply '{"path":"orders","scope":"main","product_id":"partners","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .product_id)" = "partners" ]
  service_action create service_apply '{"path":"orders","scope":"main","product_id":"other","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
}

@test "create: the platform sets the instance, its subscription, the gateway URL and how the backend is reached" {
  export APIM_SUBSCRIPTION_ID="99999999-9999-9999-9999-999999999999"
  export APIM_GATEWAY_URL="https://api.example.com/"
  export APIM_BACKEND_SCHEME="http"
  export APIM_BACKEND_VALIDATE_CERTIFICATE="false"
  service_action create service_apply '{"path":"orders","scope":"main","api_management_name":"someone-else","resource_group_name":"other","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .subscription_id)" = "99999999-9999-9999-9999-999999999999" ]
  [ "$(deployment_vars apply .api_management_name)" = "apim-example" ]
  [ "$(deployment_vars apply .resource_group_name)" = "rg-apim" ]
  [ "$(deployment_vars apply .backend_url)" = "http://main-orders.internal.example.com" ]
  [ "$(deployment_vars apply .backend_validate_certificate)" = "false" ]
  [ "$(stored .api_url)" = "https://api.example.com/orders" ]
}

@test "create: no instance configured is refused" {
  unset APIM_NAME
  service_action create service_apply '{"path":"orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"set APIM_NAME"* ]]
}

@test "update: keeps what the action does not carry, re-imports the API and protects it" {
  service_fixture "$CREATED"
  service_action update service_apply '{"routes":[{"path":"/orders","methods":["GET","DELETE"]}]}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .path)" = "orders/v1" ]
  [ "$(deployment_vars apply .backend_url)" = "https://main-orders.internal.example.com" ]
  [ "$(deployment_vars apply '[.operations[].method] | join(",")')" = "GET,DELETE" ]
  grep -qF "import azurerm_api_management_api.this $APIM/apis/orders-5d1e7c2a;rev=1" "$FIXTURES/tofu.log"
  grep -qF "import azurerm_api_management_backend.this $APIM/backends/orders-5d1e7c2a" "$FIXTURES/tofu.log"
  grep -qF "import azurerm_api_management_api_policy.this $APIM/apis/orders-5d1e7c2a" "$FIXTURES/tofu.log"
  op=$(deployment_vars apply '.operations[1].id')
  grep -qF "import azurerm_api_management_api_operation.this[\"$op\"] $APIM/apis/orders-5d1e7c2a/operations/$op" "$FIXTURES/tofu.log"
  not_logged 'azurerm_api_management_product_api'
}

@test "update: the API is always the service's own, whatever its attributes or the action say" {
  service_fixture "$(echo "$CREATED" | jq -c '.api_name = "someone-else" | .api_id = "/other"')"
  service_action update service_apply '{"api_name":"another-api"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .api_name)" = "orders-5d1e7c2a" ]
  [ "$(jq -r .api_name "$FIXTURES/service-results.json")" = "orders-5d1e7c2a" ]
}

@test "update: the definition type is fixed at creation" {
  service_fixture "$CREATED"
  service_action update service_apply '{"definition_type":"openapi","openapi_specification":"{\"openapi\":\"3.0.1\"}"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .definition_type)" = "routes" ]
  [ "$(deployment_vars apply .openapi_specification)" = "" ]
}

@test "update: a backend URL alone replaces the scope, and a scope alone the backend URL" {
  export APIM_ALLOW_BACKEND_URL=true APIM_BACKEND_URL_ALLOWED_HOSTS="example.com"
  service_fixture "$CREATED"
  service_action update service_apply '{"backend_url":"https://orders.example.com"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .backend_url)" = "https://orders.example.com" ]
  [ "$(stored .scope)" = "" ]
  service_fixture "$(echo "$CREATED" | jq -c '.scope = "" | .backend_url = "https://orders.example.com"')"
  service_action update service_apply '{"scope":"canary"}'
  [ "$status" -eq 0 ]
  [ "$(deployment_vars apply .backend_url)" = "https://canary-orders.internal.example.com" ]
  [ "$(stored .backend_url)" = "" ]
  [ "$(stored .scope_id)" = "102" ]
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

@test "update: a stored backend URL or product the platform no longer allows is refused" {
  service_fixture "$(echo "$CREATED" | jq -c '.scope = "" | .backend_url = "https://orders.example.com"')"
  service_action update service_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"only publishes scopes"* ]]
  service_fixture "$(echo "$CREATED" | jq -c '.product_id = "internal-apis"')"
  service_action update service_apply
  [ "$status" -ne 0 ]
  [[ "$output" == *"is not one this installation lets a service join"* ]]
  no_tofu_run
}

@test "update: the product link is re-imported when the API has a product" {
  export APIM_ALLOWED_PRODUCTS="internal-apis"
  service_fixture "$(echo "$CREATED" | jq -c '.product_id = "internal-apis"')"
  service_action update service_apply
  [ "$status" -eq 0 ]
  grep -qF "import azurerm_api_management_product_api.this[0] $APIM/products/internal-apis/apis/orders-5d1e7c2a" "$FIXTURES/tofu.log"
}

@test "update: a change that would recreate the API is refused; removing an operation is not" {
  service_fixture "$CREATED"
  fixture plan-deletes 'azurerm_api_management_api_operation.this["get-old-00000000"]'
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

@test "delete: destroys the API and its backend, found again by their derived identifier" {
  service_fixture "$CREATED"
  service_action delete service_delete
  [ "$status" -eq 0 ]
  [ "$(deployment_vars destroy .api_name)" = "orders-5d1e7c2a" ]
  [ "$(deployment_vars destroy .api_management_name)" = "apim-example" ]
  grep -qF "import azurerm_api_management_api.this $APIM/apis/orders-5d1e7c2a;rev=1" "$FIXTURES/tofu.log"
  grep -qF "import azurerm_api_management_backend.this $APIM/backends/orders-5d1e7c2a" "$FIXTURES/tofu.log"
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
  service_action create service_apply '{"path":"orders","scope":"main","subscription_required":false,"routes":'"$ROUTES"'}'
  [ "$status" -ne 0 ]
  [[ "$output" == *"APIM_ALLOW_ANONYMOUS"* ]]
  [ ! -f "$FIXTURES/tofu.log" ] || ! grep -q "apply" "$FIXTURES/tofu.log"
}

@test "create: a path with a dot segment is refused, whatever the prefix" {
  export APIM_PATH_PREFIX="teams/payments"
  for path in "teams/payments/../orders" "teams/payments/./orders" "teams/payments/.." "orders/../x"; do
    service_action create service_apply '{"path":"'"$path"'","scope":"main","routes":'"$ROUTES"'}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"invalid path"* ]]
  done
  unset APIM_PATH_PREFIX
  service_action create service_apply '{"path":"sales/v1.2/orders","scope":"main","routes":'"$ROUTES"'}'
  [ "$status" -eq 0 ]
}

@test "spec: the default values satisfy what the schema requires, or the platform refuses the specification" {
  run jq -e '.attributes as $a | ($a.schema.required // []) - ($a.values | keys) == []' "$BATS_TEST_DIRNAME/../specs/service-spec.json.tpl"
  [ "$status" -eq 0 ]
}

@test "create: a service without a path is refused" {
  service_action create service_apply '{"scope":"main","routes":'"$ROUTES"'}'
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

