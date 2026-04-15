# Gateway chart – sample value overlays

This chart renders the **workload** (Deployment, Service, HPA when enabled, ServiceAccount, probes, scheduling, and so on). It renders Gateway `**HTTPRoute`** (for **HTTP and gRPC** traffic attachment on GKE; no `GRPCRoute`) and GKE `**HealthCheckPolicy`** when `**loadbalancing.gateway.name**` is set and `**loadbalancing.internal.http.enabled**` and/or `**loadbalancing.internal.grpc.enabled**` is **true** (not from `ports[]` alone). `**ports[].lb`** supplies route rules when those toggles are on. The `**-grpc**` HealthCheckPolicy uses `**config.type: GRPC**`. See `**chart/values.main.yaml**` and `**chart/tests/fixtures/loadbalancing-*.yaml**`.

### Load-balancing case map (HTTP unless noted)


| Case | Pattern                                                                             | `ports[].lb` pattern                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| ---- | ----------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1    | 1 HTTP port, 1 listener, 1 HCP, 1 HTTPRoute, 1 Service                              | Single port with `listenerName`, `hostnames`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 2    | 2 HTTP ports, same Gateway, **different listeners**                                 | Two ports; **different** `listenerName`. → 2 HTTPRoute.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| 3    | 2 HTTP ports, **same listener**, **different hostnames**                            | Same `listenerName`; **different** `hostnames` per port → different merge keys → 2 HTTPRoute.                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 4    | 2 HTTP ports, same listener & hostnames, **different path/header** rules            | Same `listenerName` and `hostnames` on both; distinct `path` / `headers`. → **1 HTTPRoute**, 2 rules (merged automatically).                                                                                                                                                                                                                                                                                                                                                                                                                               |
| 5    | 1 HTTP port, **multiple listeners / FQDNs** (and **multiple Gateways** on one port) | One port; `**lb.routes`**: list of `{ listenerName, hostnames, path, optional name, optional namespace, … }`. Each item is a separate HTTPRoute. Omit `**name` / `namespace**` on a route to use `**loadbalancing.gateway.***`. → N HTTPRoute. Metadata names default to `**p<port>-<index>**` (0-based); optional `**httpRouteNameSuffix**` per route if you need a custom name. Prefer this over **duplicate `ports[]` rows** for the same `port:` when only Gateway / listener / host differ (avoids repeating the port and yields unique route names). |
| 6    | 1 HTTP + 1 gRPC                                                                     | Set `**loadbalancing.internal.grpc.enabled: true`** and gRPC healthCheck fields. → 2 Services, up to **2 HCP** (if both internal toggles on), **2 HTTPRoute** (one per protocol attach).                                                                                                                                                                                                                                                                                                                                                                   |


## Example `helm template` commands

Run from the **application** directory. Always pass **chart/values.main.yaml** first, then **samples/values/values.sample.yaml** (or your app overrides), then any optional overlay **last**.

```bash
# Base sample (HTTP + gRPC ports, scaling, probes)
helm template myapp chart -f chart/values.main.yaml -f samples/values/values.sample.yaml

# Probe port overrides (example keys in chart/tests/fixtures/ports-probes-flat-overrides.yaml)
# helm template myapp chart -f chart/values.main.yaml -f samples/values/values.sample.yaml -f chart/tests/fixtures/ports-probes-flat-overrides.yaml

# Scheduling: nodeSelector, affinity, tolerations, topologySpreadConstraints
helm template myapp chart -f chart/values.main.yaml -f samples/values/values.sample.yaml -f samples/values/misc/case-3-scheduling.yaml

# Pod and container securityContext
helm template myapp chart -f chart/values.main.yaml -f samples/values/values.sample.yaml -f samples/values/misc/case-1-pod-security.yaml

# HPA: custom metrics and behavior (scaling.metrics, scaling.behavior)
helm template myapp chart -f chart/values.main.yaml -f samples/values/values.sample.yaml -f samples/values/misc/case-2-scaling.yaml
```

Rendered examples for some of these combinations live under `samples/manifests/` (e.g. `samples/manifests/misc/` for scheduling / scaling / security cases).

## Overlays reference


| File                                                    | Purpose                                                              |
| ------------------------------------------------------- | -------------------------------------------------------------------- |
| `chart/tests/fixtures/ports-probes-flat-overrides.yaml` | Example flat `probe.*.port` overrides (see `ports_probes_test.yaml`) |
| `samples/values/misc/values-case-3-scheduling.yaml`     | `scheduling.*`                                                       |
| `samples/values/misc/values-case-1-pod-security.yaml`   | `podSpec.securityContext`, `securityContext`                         |
| `samples/values/misc/values-case-2-scaling.yaml`        | `scaling.metrics`, `scaling.behavior`                                |
| `chart/tests/fixtures/loadbalancing-*.yaml`             | Reference values for Gateway + HCP (used by `helm unittest`)         |


