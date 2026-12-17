# GCP Pub/Sub Topic (nullplatform service)

A Pub/Sub topic per service, and access to it per app through a link: publish to the topic, consume from a subscription of the link's own, or both.

- **Service** (`create`, `update`, `delete`):
  - `mode: create` (default): a topic this service owns, named once from the service slug and id, `np-ps-<slug>-<id>`, and then pinned. `message_retention_days` (0 to 31, 0 is off) keeps published messages, acknowledged or not, so a subscription can seek back to them. `restrict_to_region` (on by default) stores messages only in the platform's region (message storage policy).
  - `mode: import`: references an existing topic, `projects/<project>/topics/<name>`, possibly in another project. The service only reads it: an update never changes it and a delete never touches it.
  - The mode and an imported topic are fixed at creation; `build_context` refuses a change, from the UI or the API.
  - The app gets the topic from the service: `PUBSUB_TOPIC` (`projects/<project>/topics/<name>`) and `PUBSUB_PROJECT_ID` (the project of the links' subscriptions).
- **Link** `connect` (`link`, `link-update`, `unlink`): `access` is `publish` (default), `subscribe` or `publish-subscribe`.
  - `publish` grants `roles/pubsub.publisher` on the topic.
  - `subscribe` creates a subscription of the link's own in the service's project, `np-ps-<slug>-<service id>-<link id>`, and grants `roles/pubsub.subscriber` on that subscription only (never on the topic, so the app cannot attach subscriptions of its own). It goes out to the app as `PUBSUB_SUBSCRIPTION`. The subscription never expires and redeliveries back off from 10 s to 600 s.
  - Subscription settings: `delivery` `pull` (default) or `push` (`push_endpoint`, an `https://` URL), `ack_deadline_seconds` (10 to 600, default 60), `message_retention_days` (1 to 7, default 7), `filter` (on attributes), `enable_message_ordering`, `enable_exactly_once_delivery` (pull only) and `dead_letter_max_attempts` (0 is off, or 5 to 100). `filter` and `enable_message_ordering` are set at creation only: changing them would recreate the subscription and drop its backlog.
  - Dead letter: a topic and a subscription of the link's own, `<subscription>-dlq`. Pub/Sub's service agent gets publisher on that topic and subscriber on the link's subscription to move messages; the app gets subscriber on `<subscription>-dlq` to read them.
  - The link exports nothing secret and creates no key. **Unlink** revokes the access and deletes the subscription and its dead letter, from the link's own state.

## Identity model
The worker runs as a Kubernetes service account through Workload Identity, with no keys: the agent's by default, or one of its own (see [Worker service account](#worker-service-account)).

Linked apps get access as their own identity, so only the linked app reaches the topic or its subscription. This **requires the scopes to run with `IAM.ENABLED: true` and `IAM.MODE: gke`** ([nullplatform/scopes](https://github.com/nullplatform/scopes), Kubernetes scope). The link grants to the Workload Identity principal of a Kubernetes service account, `principal://iam.googleapis.com/projects/<project number>/locations/global/workloadIdentityPools/<project id>.svc.id.goog/subject/ns/<namespace>/sa/<name>`, one per scope the link covers:

- **A scope with an identity of its own** (the scopes run with `IAM.IDENTITY: scope`): the service account `np-scope-<scope id>`, read from the `scope_identity` attribute (`{namespace, name}`) of the scope's service. Only that name, in the app's namespace (`app_k8s_namespace` rendered for the scope), is accepted; any other value fails the link. A link to a scope accepts only a scope of the linking app.
- **Any other scope:** the app's shared service account in the scope's environment, `np-<application id>-<environment>`, derived with the scopes' own rule:
  - **Environment:** the value of the identity dimension, `environment` unless `identity_dimension` says otherwise. `identity_dimension` **has to be the same dimension the scopes' IAM (`IAM.MODE: gke`) names the service account by**.
  - **Name:** `<environment>` is the dimension value in lowercase, which must be a DNS-1123 label; `np-<application id>-<environment>` must fit in 63 characters. Nothing is rewritten or truncated.
  - **Namespace:** `app_k8s_namespace` (`values.yaml` or `PUBSUB_APP_K8S_NAMESPACE`), set to the scopes' `cluster.namespace`; `nullplatform` by default. A pattern such as `{.namespace.slug}` or `{.namespace.slug}-{.scope.dimensions.environment}` is rendered per scope with the scopes' own engine (`scripts/render_k8s_namespace`, ported from nullplatform/scopes `k8s/naming/resolve_names`).

Which scopes a link covers:

- **A link to a scope:** that scope only.
- **A link to dimensions:** every scope of the app, not deleted or being deleted, whose dimensions include all of the link's (values compared lowercased). With no such scope yet, the shared identity of the link's environment, so a link can exist before its scopes; a link without that dimension then fails.
- **Scopes created after the link:** a shared identity already has access, so a scope created later that runs as it needs nothing. A scope with an identity of its own gets access when the link is updated, which works out again which scopes it covers; a deleted scope loses it the same way (until then its binding stays, on a service account that no longer exists).

The link records the principals it granted in `granted_to`.

- The cluster's Workload Identity pool must be the service's project (`<project id>.svc.id.goog`). Every GKE cluster with Workload Identity in that project shares it, so a pod with the same namespace and service account name in another cluster of the project gets the same access. Only the nullplatform agent (and cluster admins) should be able to create service accounts in the apps' namespace.

### Worker service account
By default `specs/requirements/gcp` grants the worker's roles to the agent's Kubernetes service account, which every worker of the agent runs as: any of them can then manage topics and set IAM on them. To keep those roles to this worker only, run it as a Kubernetes service account of its own. It needs no Kubernetes permissions: the worker calls only the Google Cloud and nullplatform APIs.

1. In the [`nullplatform/agent`](https://github.com/nullplatform/tofu-modules/tree/main/nullplatform/agent) module (chart `nullplatform-agent` >= 5.0.0), add the package to `worker_service_accounts` and leave it out of `worker_orchestrated_packages`. The chart creates the service account in the worker namespace and runs the package's workers with it. Empty `rules` gives it the nullplatform/scopes rules, so give it a single rule that reads a ConfigMap that does not exist:

   ```hcl
   worker_service_accounts = [{
     name     = "np-worker-pubsub"
     packages = ["np-gcp-pubsub-topic"]
     scope    = "namespace"
     rules = [{
       apiGroups     = [""]
       resources     = ["configmaps"]
       verbs         = ["get"]
       resourceNames = ["np-worker-pubsub"]
     }]
   }]
   ```

   Keep the patch that mounts the agent's secret into the worker (see [Install](#install)): the service account does not carry the worker's environment.
2. Grant the roles to that service account: `agent_service_account = "np-worker-pubsub"` (and `agent_namespace`, the worker namespace, if it is not `nullplatform-tools`) in `specs/requirements/gcp`. The output `worker_principal` is its Workload Identity principal.

A worker already running keeps the service account it started with until the agent replaces it, so delete its pod after the change. The roles move in one apply: the grants to the previous principal are removed and the new ones created.

## Imported topics
Which topics can be imported (`scripts/import_policy`, checked when the service is created and again on every link):

- never a topic named `np-ps-*`: it belongs to another service of this platform, so link to that service instead;
- with `importable_topics` set (`values.yaml` or `PUBSUB_IMPORTABLE_TOPICS`, full names separated by spaces or commas), only the topics it lists, in any project: the platform decides, and no label overrides it;
- otherwise, a topic in the service's own project only when it carries the label `nullplatform-importable=true`, since the worker can manage every topic there: the topic's owner opts in;
- otherwise, any topic in another project.

To bring existing topics of the project under nullplatform, their owners label them, e.g. `gcloud pubsub topics update <topic> --update-labels=nullplatform-importable=true`; the worker reads the label with `pubsub.topics.get`, and a topic whose labels it cannot read is not imported.

A label is metadata, not a permission: anyone with `pubsub.topics.update` on the topic can set it, and the links then grant access to it through the worker. Give that permission only to whoever may also decide who accesses the topic (it is in `roles/pubsub.editor`, which cannot set IAM on its own), or set `importable_topics` so the platform decides instead.

The worker acts on a topic another team owns, so the topic's owner grants the worker's identity (`specs/requirements/gcp` output `worker_principal`):

- `roles/pubsub.subscriber` on the topic, for `subscribe` links (`pubsub.topics.attachSubscription`: the link's subscription lives in the service's project and hangs from that topic);
- `roles/pubsub.admin` on the topic, for `publish` links, so the link can grant publisher on it. That role can also change or delete the topic; an owner who does not want that can grant `roles/pubsub.publisher` to the app's identity directly and link with `subscribe` only.

Before acting, the link asks Pub/Sub which of those permissions the worker holds (`topics.testIamPermissions`) and fails with what to ask for. `specs/requirements/gcp` grants both through `imported_topics` when it runs with credentials that can set IAM on those topics.

## Encryption (CMEK)
`kms_key_name` (`values.yaml` or `PUBSUB_KMS_KEY_NAME`), a Cloud KMS key `projects/<p>/locations/<l>/keyRings/<r>/cryptoKeys/<k>`, encrypts every topic this service creates and the links' dead-letter topics. It is platform configuration only: a value in the service's parameters is ignored. Pub/Sub's service agent needs `roles/cloudkms.cryptoKeyEncrypterDecrypter` on the key (`specs/requirements/gcp` `kms_key_name`). Use a key in the topics' region, or global. It applies to topics created after it is set; an existing topic keeps its key. Imported topics are never changed. Empty: Google-managed encryption.

## Install
- `specs/requirements/gcp` (google provider `>= 5.40, < 7.0`, usable as a module from your infrastructure code), for the worker's Kubernetes service account (Workload Identity; the agent's unless `agent_service_account` names one of the worker's own, see [Worker service account](#worker-service-account)):
  - a custom role on the project to manage topics and subscriptions and their IAM policy, attach subscriptions and read the project number. Its ID is `role_id` (default `nullplatformPubsubManager`); custom role IDs are unique per project and stay reserved for weeks after deletion, so set a prefixed one when several installs share a project;
  - `roles/iam.serviceAccountUser` on `push_service_account`, when set;
  - encrypt and decrypt on `kms_key_name` for Pub/Sub's service agent, when set;
  - the roles on `imported_topics`;
  - object access on the tfstate bucket only under `pubsub-topic/`, unless another install already grants it (`grant_tfstate_access = false`).
- Link settings: `app_k8s_namespace`, `identity_dimension` and `push_service_account` resolve from `values.yaml`, then the worker environment (`PUBSUB_APP_K8S_NAMESPACE`, `PUBSUB_IDENTITY_DIMENSION`, `PUBSUB_PUSH_SERVICE_ACCOUNT`), then the defaults (`nullplatform`, `environment`, none). `push_service_account` is the Google service account whose OIDC token push subscriptions attach to every request, so the endpoint can verify it comes from Pub/Sub; without it, push requests carry no token. To set them only in your IaC, pass them in the [`nullplatform/agent`](https://github.com/nullplatform/tofu-modules/tree/main/nullplatform/agent) module's `extra_envs`, and mount the agent's secret into this package's worker (the module hands its environment only to the `containers` worker):

  ```hcl
  extra_envs = {
    PUBSUB_APP_K8S_NAMESPACE  = "{.namespace.slug}-{.scope.dimensions.environment}" # the scopes' cluster.namespace
    PUBSUB_IDENTITY_DIMENSION = "environment"                                       # the scopes' IAM dimension
  }

  worker = {
    patches = [{
      target = { package = "np-gcp-pubsub-topic" }
      merge = {
        spec = {
          containers = [{
            name    = "worker"
            envFrom = [{ secretRef = { name = "<agent-secret>" } }]
          }]
        }
      }
    }]
  }
  ```
- Worker image: `Dockerfile` (`NP_PACKAGE_NAME=gcp-pubsub-topic`), with `tofu`.
- Published as the package `np-gcp-pubsub-topic` (specification "GCP Pub/Sub Topic") by `pubsub-topic/publish` on every release; install it with tofu-modules `nullplatform/service_package_installation`.

## Placement
`project_id`, `location` and `tfstate_bucket` resolve from `values.yaml`, then the cloud-providers provider (`.project.id`, `.services.region`, `.services.tfstate.bucket`), then the worker environment (`SERVICES_GCP_PROJECT`/`GOOGLE_CLOUD_PROJECT`, `SERVICES_GCP_REGION`, `SERVICES_TFSTATE_BUCKET`). State lives under `pubsub-topic/<service_id>/`: the topic's in `deployment`, each link's in `links/<link_id>`.

## Tests

| Command | Covers |
|---|---|
| `bats pubsub-topic/tests` | `build_context`: names, import, validations, link settings, identity, CMEK |
| `tofu -chdir=pubsub-topic/<module> test` | `deployment` and `permissions` with a mocked google provider, plan only: what a service and each kind of link create and grant |

## Run locally as a package

`np package run` runs this service on your machine the way production does: a
local controlplane-agent that registers with the platform, spawns the worker
image built from this repo, and hands it every action routed to it. No cluster,
no publish. The two tasks in `mise.toml` are the whole contract with the CLI:

| Command | Runs | Does |
|---|---|---|
| `np package build --image` | `mise run build:image` | Builds `gcp-pubsub-worker:dev` |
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
np package run --log-level DEBUG                          # Ctrl+C to stop
```

The agent is tagged `package:gcp-pubsub-topic` and `local:<your user>`. It receives an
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
| `NP_PACKAGE_SLUG` | `gcp-pubsub-topic` | The slug in the `package:<slug>` tag, when published under another slug |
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
| bats | PR | `pubsub-topic/tests` |
| terraform | PR | `tofu fmt`, `validate` and `test` on `deployment`, `permissions` and `specs/requirements/gcp` |
| trivy | PR | IaC misconfiguration and image scan, to the Security tab |
| beta | PR (opened, push, reopened) | publish-test-image-oci: pushes `beta/<image>:test-<branch>-<short sha>` and registers it as a nullplatform artifact |
| release | push to `main` | release-please → build and push `vX.Y.Z` and `latest` to ECR Public → nullplatform artifact → GitHub release |
| auto-merge-release | after release | merges the release PR |
| dependabot | daily / weekly | base image and shared workflow bumps |

## Image tags

| Image | Moved by | Use it to |
|---|---|---|
| `agent-plugins/services/<name>:vX.Y.Z` | its release, once | pin an exact version |
| `agent-plugins/services/<name>:latest` | each release | follow the last released version |
| `beta/agent-plugins/services/<name>:test-<branch>-<short sha>` | each push to a pull request of this repository | deploy a change to a test scope before merging it |

Beta images live in a separate repository that the beta role can write and the production role cannot, so a beta can never overwrite a released image. Pull requests from this repository can assume the beta role (fork and bot pull requests are skipped), and the tag carries the commit SHA, so two pull requests never overwrite each other by accident. Nothing deletes beta tags: they are ephemeral by convention. Each beta is also registered as its own nullplatform oci_image artifact (the `beta/` repository, under `NP_ARTIFACT_NRN`), separate from the release artifact, so it can be deployed to a test scope from the platform.

## Publishing

Set in this repository:

| Name | Kind | Value |
|---|---|---|
| `AWS_ROLE_ARN_ECR_PUSH` | secret | the publisher role ARN for `agent-plugins/services/gcp-pub-sub`, created by the agent-plugins registration |
| `NP_ARTIFACT_NRN` | variable | the NRN of the organization that owns the artifacts |
| `PACKAGE_STATE_AWS_ACCOUNT_ID`, `PACKAGE_TFSTATE_BUCKET`, `PACKAGE_TFSTATE_REGION` | organization secrets | where the publish stack keeps its state; the state role is `github-actions-<repository>-package-state` in that account, by convention |

`ARTIFACT_NP_API_KEY` comes from the organization. Each release publishes the
package `np-gcp-pubsub-topic` from `pubsub-topic/publish`.
