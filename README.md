# services-azure-api-management

Nullplatform **dependency service** that publishes the paths of your applications in an **existing Azure API
Management instance**, each forwarding to a **nullplatform scope**. It follows the model of the
[endpoint exposer](https://github.com/nullplatform/services-endpoint-exposer): a **service** is the place where
paths are exposed, and each **link** exposes the paths of the application that links.

- A **service** is one API of the instance: its public path, whether it takes a subscription, and optionally its
  place in a product. It is created empty.
- A **link** adds the routes of one application to that API. Each route is a path, its methods and the scope
  that receives its traffic, so one application can send `/v1` to one scope and `/v2` to another. Nothing is
  typed twice: the domain is read from the scope.

The service manages its own API and what its links add to it, nothing else. The instance, its products, its
subscriptions and their keys, and the policies of the instance and of its products belong to whoever runs the
instance.

## What it does

| Capability | Notes |
| :---- | :---- |
| API | One per service, on the public path given (`<gateway URL>/<path>`), HTTPS only, with no operation of its own: a request no link exposes is answered 404 by the gateway |
| Product | Optional: the API is added to an existing product, by its identifier, and takes its policies and subscriptions. Only products the platform lists can be chosen; the platform can also set a default product for the APIs that choose none |
| Subscription | `subscription_required` (default `true`; `false` only when the platform sets `APIM_ALLOW_ANONYMOUS`). The service creates no subscription and hands out no key |
| Operations | Owned by the links: one operation per method of each route (`/orders/:id` becomes `/orders/{id}`; `/files/*`), named `<first 8 characters of the link id>-<method>-<path>-<hash>` |
| Backends | Owned by the links: one per scope the routes of a link forward to, pointing at `https://<domain of the scope>`, named `<API>-<link>-<scope id>`. The domain is read from nullplatform on every link and link update |
| Policy | One per operation: it sends the operation to the backend of its route's scope (`set-backend-service`), around `<base />`, so the policies of the instance, of the product and of the API still apply. The gateway removes the API's path before forwarding and sends the backend's host name as `Host`, which is what routes the request inside the cluster |
| Names | The API is named `<service slug>-<first 8 characters of the service id>`: identifiers are unique in the instance, which several teams may share |
| Delete | A service is refused while applications are still linked; then its API is deleted. An unlink deletes only the operations and backends of that link: the other links keep answering |
| State | OpenTofu, in an Azure Storage container when configured (keys `azure-api-management/<service id>/api.tfstate` and `.../<service id>/links/<link id>.tfstate`), on the worker's disk otherwise. Update, link update, unlink and delete re-import their resources when the local state was lost |

The form of the service:

| Field | Editable | Notes |
| :---- | :---- | :---- |
| Path | create, update | Required. It must not be, start, nor continue the path of another API of the instance, and must be under the platform's prefix when it sets one |
| Product | create, update | Identifier of an existing product, not its display name. Refused unless the platform lists it |
| Subscription required | create, update | Default `true` |
| Display name | create, update | Empty uses the service name |

After each create or update the service shows the API URL, the identifier of the API, the product in use and
the instance.

### Not supported yet

- an OpenAPI contract: the operations come from the routes of the links;
- a backend that is not a scope of the linking application;
- authorization by groups or tokens on a route: access is the subscription and the product of the API, and
  whatever the policies of the instance add;
- policies of your own, on the API or on an operation (the operation-level policy is the link's);
- creating products or subscriptions, or handing a subscription key to an application;
- a client certificate, or any credential, from the gateway to the backend;
- revisions and versions (version sets): the API is always revision 1, unversioned;
- creating or changing the API Management instance, or its custom domains;
- an API on the root path of the gateway: a service needs a path;
- HTTP (non-TLS) on the gateway side, WebSocket, GraphQL and SOAP APIs;
- following the scope: when a scope gets another domain, update the link to point its backend at it;
- Azure clouds other than the public one: the checks call `management.azure.com`.

## Links

**Connect** exposes paths of the linking application on the service's API. nullplatform allows one link per
application and dimensions, so a link carries a **list of routes**:

| Field | Notes |
| :---- | :---- |
| Path | After the API's own path, starting with `/`. Exact (`/orders`), with parameters (`/orders/:id` or `/orders/{id}`) or with a final wildcard (`/files/*`). No `.` or `..` segment |
| Verbs | `ALL` (default: GET, POST, PUT, PATCH, DELETE, HEAD and OPTIONS) or the ones chosen |
| Scope | Slug of a scope of the linking application. Empty takes the application's scope in the link's dimensions: its only active one, or its only one when none is active; anything else asks for the scope |

A route that could answer the requests of a route another link exposes on the same API is refused: same
method, and paths that meet (`/orders/:id` meets `/orders/{order}` and `/orders/pending`; `/files/*` meets
everything under `/files`). Updating a link replaces its operations in
place: removing a route takes down only that path.

The link changes nothing else in Azure: no role, no subscription. Whoever calls an API with subscription
required brings a subscription key of the instance.

After each link or link update the link shows the URL of every path it exposes, and the application receives
one variable, named `<service slug>_<attribute>` in upper case (a service `apis` delivers `APIS_APIM_API_URL`):

| Variable | Value |
| :---- | :---- |
| `<SLUG>_APIM_API_URL` | `<gateway URL>/<path of the API>` |

### Coming from 1.x

In 1.x a service was one API with one scope, and the link only handed its URL to an application. The two do
not convert in place: create a 2.x service, link the application with its routes, and delete the 1.x service
with the 1.x revision of the package it was created with.

## Layout

```
azure-api-management/
  entrypoint/   entrypoint (agent calls it), service and link (route an action to its workflow)
  workflows/    one YAML per action: create, update, delete, read, link, link-update, unlink
  scripts/      one script per action; lib/context (configuration, the service's API), lib/api (the guards of a service), lib/routes (the routes of a link: scopes, backends, operations), lib/arm (lists the instance's APIs and an API's operations), lib/link and lib/tofu
  deployment/   OpenTofu of a service: the API and its product link
  link/         OpenTofu of a link: its operations, their policies and its backends
  specs/        service-spec.json.tpl, links/connect.json.tpl and requirements/azure (the worker's Azure roles)
  publish/      publishes the service as the package np-azure-api-management (release workflow only)
  tests/        bats tests of the scripts, with np and tofu stubbed
  values.yaml   static configuration, optional
Dockerfile      worker image: worker-bridge + OpenTofu + this service
mise.toml       run it on your machine as a package (`np package run`)
```

## Configuration

The worker's environment, set by the organization when installing (see below). The API Management instance is
never a field of the form: a developer cannot point a service at another instance.

| Variable | Required | Purpose |
| :---- | :---- | :---- |
| `APIM_NAME` | yes | The existing API Management instance the APIs are published in |
| `APIM_RESOURCE_GROUP` | yes, or `RESOURCE_GROUP` | The resource group of that instance |
| `APIM_SUBSCRIPTION_ID` | no | The subscription of that instance, when it is not the worker's |
| `AZURE_SUBSCRIPTION_ID` | yes, or `ARM_SUBSCRIPTION_ID` | The worker's subscription. The workload identity webhook does not set it |
| `APIM_GATEWAY_URL` | no | Public base URL of the gateway, when clients reach it through a custom domain or another entry point; defaults to the instance's own gateway URL |
| `APIM_BACKEND_SCHEME` | no | Scheme towards the domain of a scope: `https` (default) or `http` |
| `APIM_BACKEND_VALIDATE_CERTIFICATE` | no | Whether the gateway validates the backend's certificate chain and name; default `true`. With a private certificate authority, add it to the instance instead of turning this off |
| `APIM_PATH_PREFIX` | no | A prefix every API path of this installation must start with, for example `teams/payments`. Empty by default |
| `APIM_ALLOWED_PRODUCTS` | no | Identifiers of the products a service may add its API to, comma-separated, exact match. Empty by default: the product field cannot be used |
| `APIM_DEFAULT_PRODUCT` | no | Identifier of the product an API goes in when its service chooses none, so every API starts with that product's policies. Empty by default. It need not be in `APIM_ALLOWED_PRODUCTS` |
| `APIM_ALLOW_ANONYMOUS` | no | `true` lets a service publish an API without a subscription (`subscription_required` false). `false` by default: such an API answers anyone who reaches the gateway, whatever product it is in |
| `AZURE_FEDERATED_TOKEN_FILE`, `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` | workload identity (recommended) | Set by the AKS workload identity webhook when the worker runs with a federated ServiceAccount; nothing to configure by hand. See [Azure identity](#azure-identity) |
| `ARM_CLIENT_ID`, `ARM_CLIENT_SECRET`, `ARM_TENANT_ID` | client secret, instead | A service principal (`AZURE_*` names work too). Used only when there is no federated token |
| `AZURE_TFSTATE_STORAGE_ACCOUNT`, `AZURE_TFSTATE_CONTAINER` | no, but set them beyond a trial | Where the OpenTofu state lives. Without them it stays on the worker's disk and is lost with the pod |
| `AZURE_TFSTATE_RESOURCE_GROUP` | no | Resource group of that storage account; defaults to the instance's |

[`values.yaml`](./azure-api-management/values.yaml) can pin any of these settings; a value there wins over the
environment.

The gateway must resolve and reach the domain of each scope: an instance inside (or peered with) the cluster's
network, with the private DNS zone of the scopes linked to it.

## Security

An API Management instance is usually shared: other teams publish there, and the gateway reaches networks a
developer does not. Whoever can create this service must not be able to expose, or take over, what is not
theirs. The instance, and everything below, is set by the platform on the worker; none of it is a field of the
form.

- **Where a route forwards to.** Only to a scope of the application that links: the worker looks the scope up
  by slug among that application's scopes and reads its domain from nullplatform. Nobody types a URL, and a
  link cannot name a scope of another application.
- **Which paths a link takes.** Before every link and link update the worker lists the operations of the API
  and refuses a route that could answer a request an operation of another link answers: same method, and paths
  that meet, where a parameter meets any segment and a final `*` any remainder. With `/orders/{id}` exposed by
  one link, `/orders/pending` of another is refused: the gateway prefers the most specific path, and the second
  application would take part of the first one's requests. If the list cannot be read, nothing is applied.
- **What a link touches.** Only the operations and backends that carry its own id in their name. On an unlink
  they are read from Azure by that id, not from the link's attributes, which whoever owns the link can write
  through the API; if Azure cannot be read, nothing is removed and the unlink fails.
- **Which path an API takes.** The gateway refuses a path another API has, but accepts one that starts or
  continues it, and then sends each request to the longest match: with `orders` published, a new `orders/v1`
  would take part of its traffic. Before every create and update the worker lists the APIs of the instance and
  refuses a path that is, starts, or continues the path of an API that is not this service's (by segments and
  ignoring case: `orders` and `orders-v2` do not overlap). If the list cannot be read, nothing is applied.
  `APIM_PATH_PREFIX` also keeps an installation inside its own part of the gateway.
- **Which product an API joins.** A product brings its policies and opens the API to its subscriptions. A
  service can only choose a product of `APIM_ALLOWED_PRODUCTS`; with none listed, the field is refused.
  `APIM_DEFAULT_PRODUCT` puts every API that chooses none in a product.
- **Whether an API can be anonymous.** A product only protects an API that requires a subscription: with
  `subscription_required` false the API answers anyone who reaches the gateway. A service can only turn it off
  when the platform sets `APIM_ALLOW_ANONYMOUS`. Authentication that must hold for every API belongs in the
  instance's global policy, which the service cannot change.
- **Dot segments.** A path with a `.` or `..` segment is refused, in the service's path, in the paths of a
  link's routes and in `APIM_PATH_PREFIX`: something in front of the gateway could resolve it, and the guards above would have
  compared a path requests do not arrive on.
- **Deleting while linked.** A delete is refused while an application is linked. The worker lists the links
  from the organization; when its API key is granted on one account only, it can list them from that account
  alone, and a link made from another account does not stop the delete. The paths of that link stop
  answering with the API.
- **Which API a service touches.** Only the API named after its own service id, whatever the action or the
  stored attributes say.

Tightening any of these later is enforced on the next update: a service whose stored product is no longer
allowed is refused until it is changed. What exists in the gateway stays as it was meanwhile.

What these checks do not cover: an API on the root path (empty) of the instance matches every request by
design and is not counted as an overlap; an API someone publishes later, outside this service, over a path in
use; two services created at the same instant with overlapping paths, or two links with the same route (the
check and the apply are not one step); and the paths of other instances behind the same public entry point.

## Install in your organization

The service is published as the package `np-azure-api-management` (specification "Azure API Management"),
visible to every organization. How installing a package works, how to upgrade and when to fork instead are in
the [package installation guide](https://docs.nullplatform.com/docs/packages/install).

Installing it touches two layers:

| Layer | What | Module |
| :---- | :---- | :---- |
| infrastructure (Azure credentials) | The worker's identity, its role on the API Management instance and on the tfstate container | [`azure-api-management/specs/requirements/azure`](./azure-api-management/specs/requirements/azure) |
| nullplatform (nullplatform API key) | The installation of the package and the agent channel | tofu-modules' `service_package_installation` |

Pick ONE release of this repository and use its version in every `ref` and `package_version` below: the roles
are the ones the worker of that same release needs.

```hcl
# ── infrastructure layer ─────────────────────────────────────────────
# Run with an identity that can create role definitions on the instance's resource group and role
# assignments on the instance (Owner or User Access Administrator on the resource group) and, with
# workload_identity, managed identities in the identity's resource group (Managed Identity
# Contributor there).
module "api_management_requirements" {
  source = "git::https://github.com/nullplatform/services-azure-api-management.git//azure-api-management/specs/requirements/azure?ref=vX.Y.Z"

  # The worker's identity for AKS Workload Identity, created here (see "Azure identity").
  # For an identity managed elsewhere, set principal_id = "<its object id>" instead.
  workload_identity = {
    resource_group_name  = "<resource group of the identity>"
    location             = "<region>"
    oidc_issuer_url      = "<the AKS cluster's oidc_issuer_url>"
    kubernetes_namespace = "<the agent's worker namespace>"
  }

  api_management_id    = "<resource id of the API Management instance>"
  tfstate_container_id = "<the tfstate container's Resource Manager id>" # null without Azure state
}

# ── agent ────────────────────────────────────────────────────────────
# In tofu-modules' nullplatform/agent (v9.28.0 or later): the worker runs with its own
# ServiceAccount, federated with the managed identity; the module labels the pod for
# workload identity. The package must NOT also be in worker_orchestrated_packages.
  worker_service_accounts = [module.api_management_requirements.worker_service_account]

  worker = {
    patches = [{
      target = { package = "np-azure-api-management" }
      merge = {
        spec = {
          containers = [{
            name = "worker"
            env = [
              { name = "AZURE_SUBSCRIPTION_ID",         value = "<subscription id>" },
              { name = "APIM_NAME",                     value = "<API Management instance>" },
              { name = "APIM_RESOURCE_GROUP",           value = "<its resource group>" },
              { name = "AZURE_TFSTATE_STORAGE_ACCOUNT", value = "<tfstate account>" },
              { name = "AZURE_TFSTATE_CONTAINER",       value = "<tfstate container>" },
              { name = "AZURE_TFSTATE_RESOURCE_GROUP",  value = "<tfstate account's resource group>" },
            ]
          }]
        }
      }
    }]
  }

# ── nullplatform layer ───────────────────────────────────────────────
module "azure_api_management" {
  source = "git::https://github.com/nullplatform/tofu-modules.git//nullplatform/service_package_installation?ref=v9.16.0"

  nrn                  = var.nrn
  package_slug         = "np-azure-api-management"
  package_version      = "X.Y.Z" # a release of this repository, without the v
  agent_tags_selectors = { cluster = "runtime" } # must match the agent's TAGS
}
```

Prerequisites: an agent whose `TAGS` match the channel's `tags_selectors`, with
`public.ecr.aws/nullplatform/*` in `worker.allowedRegistries`; the API Management instance, able to resolve and
reach the scopes' domains; and, to add APIs to a product, the product.

### Azure identity

The worker authenticates with **AKS Workload Identity**: no client secret exists to store or rotate. With
`workload_identity` set, the [requirements module](./azure-api-management/specs/requirements/azure) creates
a user-assigned managed identity (`id-np-worker-azure-api-management` by default), its federated credential
for `system:serviceaccount:<kubernetes_namespace>:np-worker-azure-api-management`, and the output
`worker_service_account`, the `worker_service_accounts` entry of the agent. The cluster needs its OIDC issuer
and workload identity on. When `AZURE_FEDERATED_TOKEN_FILE` is set the service uses workload identity and
ignores any client secret in the environment; otherwise it needs `ARM_CLIENT_SECRET`.

### Azure permissions

The [requirements module](./azure-api-management/specs/requirements/azure) grants the worker's identity:

- **on the API Management instance only**, a custom role (defined on the instance's resource group, where
  Azure allows custom roles to be assigned from) with what publishing an API takes: read the instance; list
  and manage `apis` with their operations and policies; read, write and delete `backends`; read `products` and add or
  remove an API in them;
- `Storage Blob Data Contributor` on the tfstate container, when used.

The role cannot change the instance, its products, its subscriptions or their keys, its named values, its
certificates or its global policy. It does reach every API and backend of the instance, not only the ones this
service created: the service only ever touches the API named after its own service id, and the operations
and backends that carry the id of one of its links. The
built-in `API Management Service Contributor` would also work and is far wider (it manages the whole
instance); prefer the custom role. Nothing at subscription level: the provider does not register resource
providers.

## Tests

```bash
bats azure-api-management/tests                           # scripts, np and tofu stubbed
for m in deployment link specs/requirements/azure; do (cd azure-api-management/$m && tofu init -backend=false && tofu test); done
```

## Run locally as a package

`np package run` runs this service on your machine the way production does: a
local controlplane-agent that registers with the platform, spawns the worker
image built from this repo, and hands it every action routed to it. No cluster,
no publish. The two tasks in `mise.toml` are the whole contract with the CLI:

| Command | Runs | Does |
|---|---|---|
| `np package build --image` | `mise run build:image` | Builds `azure-api-management-worker:dev` |
| `np package run` | `mise run run` | Builds the image, then starts the local agent |

Prerequisites: **Docker** with host networking (Linux as is; on Docker Desktop
enable *host networking*), **[mise](https://mise.jdx.dev)** (`mise trust` once
here), an **`NP_API_KEY`** for the agent to register with, and `np` from the
**alpha** channel, which carries `np package run`:

```bash
curl -fsSL https://cli.nullplatform.com/install.sh | VERSION=alpha sh   # ~/.local/bin/np
np package run --help                                                   # must list --no-forward-env
```

```bash
export NP_API_KEY=...
export ARM_CLIENT_ID=... ARM_CLIENT_SECRET=... ARM_TENANT_ID=... ARM_SUBSCRIPTION_ID=... APIM_NAME=... APIM_RESOURCE_GROUP=...
np package run --log-level DEBUG                          # Ctrl+C to stop
```

The agent is tagged `package:azure-api-management` and `local:<your user>`. It receives an
action only when the service's notification channel selects those tags, so
point a channel at `local:<your user>` to route work to your machine.

> **Tags decide who gets the work.** Never start a local agent with tags a
> production channel selects: it would receive production actions.

`np package run` forwards your shell's environment to the agent container,
minus what describes your machine (`PATH`, `HOME`, `DOCKER_*`, `KUBECONFIG`,
`AWS_PROFILE` and the other file-pointing AWS variables), and the `run` task
passes the same variables to the worker through an `NP_WORKER_RULES` entry.
Every secret in your shell crosses too, and is readable with `docker inspect`;
pass `--no-forward-env` to forward nothing.

| Variable | Default | Purpose |
|---|---|---|
| `NP_API_KEY` | required | The key the agent registers with (`--api-key` also sets it) |
| `NP_LOG_LEVEL` | `INFO` | Agent log level (`--log-level` also sets it) |
| `NP_PACKAGE_SLUG` | `azure-api-management` | The slug in the `package:<slug>` tag, when published under another slug |
| `NP_LOCAL_USER` | `$USER` | The value of the `local:<user>` tag |
| `NP_AGENT_IMAGE` | `controlplane-agent:latest` | The agent image; needs worker rules (0.11.1+) |

The local run never changes what the platform runs. To ship the change, merge
it: the release publishes the image and registers the artifact.

## CI

| Workflow | When | What |
|---|---|---|
| branch-validation | PR | branch named `feat/…`, `fix/…`, `chore/…` |
| conventional-commit | PR | commit messages (release-please reads them) |
| shellcheck | PR | every bash script |
| trivy | PR | IaC misconfiguration and image scan, to the Security tab |
| beta | PR (opened, push, reopened) | publish-test-image-oci: pushes `beta/<image>:test-<branch>-<short sha>` and registers it as a nullplatform artifact |
| release | push to `main` | release-please → build and push `vX.Y.Z` and `latest` to ECR Public → nullplatform artifact → GitHub release |
| auto-merge-release | after release | merges the release PR |
| delete-merged-branch | PR merged | deletes the pull request branch, unless another open PR still uses it (new repositories start with "Automatically delete head branches" disabled) |
| dependabot | daily / weekly | base image and shared workflow bumps |

## Image tags

| Image | Moved by | Use it to |
|---|---|---|
| `agent-plugins/services/<name>:vX.Y.Z` | its release, once | pin an exact version |
| `agent-plugins/services/<name>:latest` | each release | follow the last released version |
| `beta/agent-plugins/services/<name>:test-<branch>-<short sha>` | each push to a pull request of this repository | deploy a change to a test scope before merging it |

Beta images live in a separate repository that the beta role can write and the production role cannot, so a beta can never overwrite a released image. Pull requests from this repository can assume the beta role (fork and bot pull requests are skipped), and the tag carries the commit SHA, so two pull requests never overwrite each other by accident. Nothing deletes beta tags: they are ephemeral by convention. Each beta is also registered as its own nullplatform oci_image artifact (the `beta/` repository, under `NP_ARTIFACT_NRN`), separate from the release artifact, so it can be deployed to a test scope from the platform.

## Publishing

After adding the **Public ECR** service to the application, set in this repository:

| Name | Kind | Value |
|---|---|---|
| `AWS_ROLE_ARN_ECR_PUSH` | secret | the publisher role ARN the Public ECR service returns |
| `NP_ARTIFACT_NRN` | variable | the NRN of the organization that owns the artifacts |

`ARTIFACT_NP_API_KEY` comes from the organization. The release checks all three before building and fails with a clear error if one is missing. Beta images assume the role in the organization secret `AWS_BETA_ROLE_ARN` (no role is written in the workflow) and push to the image's `beta/` repository in ECR Public, which the dispatcher creates together with the production one. In this template repository neither workflow runs.
