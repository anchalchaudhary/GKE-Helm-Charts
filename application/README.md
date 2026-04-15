# Gateway chart (GKE / Kubernetes)

Helm chart for deploying **HTTP/gRPC workloads**: Deployment, Service(s) (`<fullname>-http` / `<fullname>-grpc`), optional HPA, probes, scheduling, pod security, ServiceAccount, and **optional** load-balancing: set `loadbalancing.gateway.name` and `loadbalancing.internal.http.enabled` / `loadbalancing.internal.grpc.enabled` for GKE `HealthCheckPolicy` plus Gateway API **`HTTPRoute`** for both HTTP and gRPC attach (`ports[].lb` defines routes; GKE Gateway does not use `GRPCRoute`). See `values.main.yaml` and `chart/tests/fixtures/loadbalancing-*.yaml`. **`helm install` / `helm upgrade`** print chart notes from `templates/NOTES.txt` (useful kubectl commands and, when enabled, the validator hook).

## Prerequisites

- **Helm** 3.x or 4.x (`helm install` / `upgrade` print `NOTES.txt`; `helm template` does not).
- Kubernetes cluster (e.g. GKE).

## Resource naming

Resources follow the convention: `[ORG]-[ENV]-[LoB]-[REGION]-[TYPE]-[APP]-[N*]`

- **ORG**: organization prefix for labels (default `myorg`; set `org` to override)
- **ENV**: dev, stg, prd, npd (`env` or `deployer.environment`)
- **LoB**: dvop, htl, etc. (`lob`)
- **REGION**: mum (=asia-south1), del (=asia-south2) (`region`)
- **TYPE**: http, api, wrkr, web (`componentType`)
- **APP**: application name (`applicationName`)
- **N\***: deployer.taskId – only on resources that change per task (Deployment, HPA)

Example: `myorg-prd-my-lob-mum-http-myservice-01` (Deployment), `myorg-prd-my-lob-mum-http-myservice-http` / `…-grpc` (Services when applicable).

## Values files

| File | Purpose |
|------|---------|
| **chart/values.main.yaml** | Base values (devops-managed). org, env, region, componentType, probes, service, scaling. Use first. |
| **chart/values.yaml** | Chart defaults. Auto-loaded by Helm. |
| **chart/values.override.yaml** | App overrides. applicationName, imageTag, ports, scaling, probe paths. |
| **samples/values/values.sample.yaml** | Sample app values (values.override scope only). |
| **samples/values/misc/values-case-*.yaml** | Optional overlays: scheduling, pod security, advanced HPA (see [USE_CASES.md](USE_CASES.md)). |

**Scheduling and security (values only):** `scheduling.*` (nodeSelector, affinity, tolerations, topologySpreadConstraints), `podSpec.securityContext` (pod-level), and `securityContext` (container-level) are rendered only when explicitly provided in values.

## Quick start

From this directory (`application`):

```bash
# Template with base values (values.main + app overrides)
helm template myapp chart -f chart/values.main.yaml -f chart/values.override.yaml

# Template with sample values
helm template myapp chart -f chart/values.main.yaml -f samples/values/values.sample.yaml
```

**Important:** Always pass `values.main.yaml` first, then app overrides, then any optional overlay last.

## Use cases and examples

Sample overlays and `helm` commands are in **[USE_CASES.md](USE_CASES.md)**.

## Environment variables

- **commonEnv** (in values.main.yaml) – Environment variables added to every pod (e.g. GCP_REGION).
- **appEnv** (in values.override) – App-specific environment variables. Merged after commonEnv; same-name vars override.

## Service account

Control ServiceAccount creation via `serviceAccount.create`:

| `serviceAccount.create` | Behavior |
|-------------------------|----------|
| **`true`** | Chart creates a ServiceAccount. Deployment uses it (or `serviceAccount.name` if set). |
| **`false`** | Chart does **not** create a ServiceAccount. Deployment uses `serviceAccount.name` or falls back to `default`. |

**Pod-wise shared SA:** For services sharing a ServiceAccount at the Pod level (within a BU), create the SA once externally, then configure each service to use it:

```yaml
serviceAccount:
  create: false
  name: "bu-a-pod-x-sa"   # shared Pod SA name
```

**GKE Workload Identity:** To link the ServiceAccount to a GCP IAM identity for accessing GCP managed services, set `serviceAccount.gcpServiceAccount` to the GCP Service Account email. The `iam.gke.io/gcp-service-account` annotation is added only when this value is set:

```yaml
serviceAccount:
  gcpServiceAccount: "my-app@my-project.iam.gserviceaccount.com"
```

## Post-install validator (optional)

When **`validator.enabled`** is `true`, the chart renders a **post-install / post-upgrade** hook `Job` (`<fullnameWithTask>-validator`) that checks the release with `kubectl`: Deployment rollout and replica parity, **HTTPRoute** `Accepted=True` and `ResolvedRefs=True` (routes labeled for this release), **Service** endpoints, and—if internal load balancing emits them—**HealthCheckPolicy** objects (`networking.gke.io`): labels, target Service exists with endpoints, backend Pods ready, and **`Attached=True`** on status (GKE’s attachment signal; do not assume **`Available`** is set).

Grant the Job’s ServiceAccount **`get` / `list` / `watch`** on Deployments, ReplicaSets, Pods, Services, Endpoints, HTTPRoutes, and HealthCheckPolicies in the namespace (or set **`validator.serviceAccountName`** to an SA that already has that access). Defaults for retry windows live in **`values.main.yaml`**: `validator.deployReadyTimeoutSeconds`, `validator.deployReadyIntervalSeconds`, `validator.httprouteStatusTimeoutSeconds`, `validator.httprouteStatusIntervalSeconds`.

## Testing

Unit tests use [helm-unittest](https://github.com/helm-unittest/helm-unittest). Install the plugin and run:

```bash
# Install plugin (one-time)
helm plugin install https://github.com/helm-unittest/helm-unittest --verify=false

# Run tests (from application directory)
make test
# or
helm unittest chart
```

## Layout

```
application/
├── README.md           # this file
├── USE_CASES.md        # sample overlays and helm commands
├── chart/              # Helm chart
│   ├── Chart.yaml
│   ├── values.yaml         # chart defaults
│   ├── values.main.yaml    # base values (devops)
│   ├── values.override.yaml # app overrides template
│   ├── templates/
│   └── tests/          # helm-unittest YAML test files
└── samples/
    ├── values/         # values.sample.yaml; misc/, loadbalancing/, http-port/, grpc-port/
    └── manifests/      # example renders: misc/, loadbalancing/, http-port/, grpc-port/
```
