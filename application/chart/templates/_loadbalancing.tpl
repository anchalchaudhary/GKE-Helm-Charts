{{/* Gateway API + HealthCheckPolicy. HTTPRoute(s) for HTTP and gRPC attach (GKE supports HTTPRoute for gRPC); HCP gated by internal toggles + gateway name. */}}

{{- define "chart.loadbalancingInternalHttp" -}}
{{- if index .Values "loadbalancing.internal.http.enabled" }}true{{- end -}}
{{- end -}}

{{- define "chart.loadbalancingInternalGrpc" -}}
{{- if index .Values "loadbalancing.internal.grpc.enabled" }}true{{- end -}}
{{- end -}}

{{- define "chart.loadbalancingInternalAny" -}}
{{- $h := index .Values "loadbalancing.internal.http.enabled" | default false }}
{{- $g := index .Values "loadbalancing.internal.grpc.enabled" | default false }}
{{- if or $h $g }}true{{- end -}}
{{- end -}}

{{/*
  Validates resolved HealthCheckPolicy scalars (args: list $ctx $hcp) after chart.healthCheckPolicyContextJSON.
  Does not change HCP resolution; only fails on unusable effective values. healthCheck.port may be omitted (primary port).
*/}}
{{- define "chart.assertInternalHealthCheckEffective" -}}
{{- $hcp := index . 1 -}}
{{- if index $hcp "emitHttp" }}
{{- $hp := index $hcp "httpPath" | default "" | toString | trim -}}
{{- if eq $hp "" }}{{- fail "gateway-chart: set loadbalancing.internal.http.healthCheck.path (non-empty) when internal HTTP load balancing emits an HTTP HealthCheckPolicy" -}}{{- end }}
{{- $hi := index $hcp "httpInterval" | int -}}
{{- $ht := index $hcp "httpTimeout" | int -}}
{{- $hh := index $hcp "httpHealthy" | int -}}
{{- $hu := index $hcp "httpUnhealthy" | int -}}
{{- $hcpPort := index $hcp "httpCheckPort" | int -}}
{{- if le $hi 0 }}{{- fail "gateway-chart: loadbalancing.internal.http.healthCheck.checkIntervalSec must resolve to a positive integer" -}}{{- end }}
{{- if le $ht 0 }}{{- fail "gateway-chart: loadbalancing.internal.http.healthCheck.timeoutSec must resolve to a positive integer" -}}{{- end }}
{{- if le $hh 0 }}{{- fail "gateway-chart: loadbalancing.internal.http.healthCheck.healthyThreshold must resolve to a positive integer" -}}{{- end }}
{{- if le $hu 0 }}{{- fail "gateway-chart: loadbalancing.internal.http.healthCheck.unhealthyThreshold must resolve to a positive integer" -}}{{- end }}
{{- if le $hcpPort 0 }}{{- fail "gateway-chart: HTTP HealthCheckPolicy port is invalid — set ports[] / primary or loadbalancing.internal.http.healthCheck.port" -}}{{- end }}
{{- end }}
{{- if index $hcp "emitGrpc" }}
{{- $gi := index $hcp "grpcInterval" | int -}}
{{- $gt := index $hcp "grpcTimeout" | int -}}
{{- $gh := index $hcp "grpcHealthy" | int -}}
{{- $gu := index $hcp "grpcUnhealthy" | int -}}
{{- $gcp := index $hcp "grpcCheckPort" | int -}}
{{- if le $gi 0 }}{{- fail "gateway-chart: loadbalancing.internal.grpc.healthCheck.* must resolve to positive checkIntervalSec (set explicitly or via HTTP healthCheck defaults)" -}}{{- end }}
{{- if le $gt 0 }}{{- fail "gateway-chart: loadbalancing.internal.grpc.healthCheck.* must resolve to positive timeoutSec" -}}{{- end }}
{{- if le $gh 0 }}{{- fail "gateway-chart: loadbalancing.internal.grpc.healthCheck.* must resolve to positive healthyThreshold" -}}{{- end }}
{{- if le $gu 0 }}{{- fail "gateway-chart: loadbalancing.internal.grpc.healthCheck.* must resolve to positive unhealthyThreshold" -}}{{- end }}
{{- if le $gcp 0 }}{{- fail "gateway-chart: gRPC HealthCheckPolicy port is invalid — set a gRPC ports[] entry or loadbalancing.internal.grpc.healthCheck.port" -}}{{- end }}
{{- end }}
{{- end }}

{{/* Internal LB attaches HTTPRoute / HealthCheckPolicy to chart Services; at least one ports[] entry is required. */}}
{{- define "chart.assertServiceWhenInternalLoadbalancing" -}}
{{- if eq (include "chart.loadbalancingInternalAny" .) "true" }}
{{- if ne (include "chart.hasKubernetesService" . | trim) "true" }}
{{- fail "gateway-chart: at least one ports[] entry is required when loadbalancing.internal.http.enabled or loadbalancing.internal.grpc.enabled is true (HTTPRoute and HealthCheckPolicy target Services)" }}
{{- end }}
{{- end }}
{{- end -}}

{{- define "chart.assertLoadbalancingGatewayWhenInternal" -}}
{{- if ne (include "chart.loadbalancingInternalAny" .) "true" }}{{- else }}
{{- $ctx := . }}
{{- $globalName := include "chart.loadbalancingGatewayName" . | trim }}
{{- $globalNsRaw := index .Values "loadbalancing.gateway.namespace" }}
{{- $globalNsSet := and (ne $globalNsRaw nil) (ne ($globalNsRaw | toString | trim) "") }}
{{- if ne $globalName "" }}
{{- else }}
{{- $state := dict "active" false }}
{{- range $p := .Values.ports | default list }}
{{- if hasKey $p "lb" }}
{{- $plb := $p.lb | default dict }}
{{- if ne ($plb.enabled | toString) "false" }}
{{- $_ := set $state "active" true }}
{{- $routes := $plb.routes | default list }}
{{- if gt (len $routes) 0 }}
{{- range $r := $routes }}
{{- if eq (include "chart.lbGatewayParentName" (list $ctx $r)) "" }}
{{- fail "gateway-chart: set routes[].name (parent Gateway) or loadbalancing.gateway.name when internal load balancing is enabled" }}
{{- end }}
{{- $rns := $r.namespace | default "" | toString | trim }}
{{- if and (not $globalNsSet) (eq $rns "") }}
{{- fail "gateway-chart: set routes[].namespace or loadbalancing.gateway.namespace when using per-route Gateways without loadbalancing.gateway.name" }}
{{- end }}
{{- end }}
{{- else }}
{{- if eq (include "chart.lbGatewayParentName" (list $ctx $plb)) "" }}
{{- fail "gateway-chart: set ports[].lb.name or loadbalancing.gateway.name when internal load balancing is enabled" }}
{{- end }}
{{- $pns := $plb.namespace | default "" | toString | trim }}
{{- if and (not $globalNsSet) (eq $pns "") }}
{{- fail "gateway-chart: set ports[].lb.namespace or loadbalancing.gateway.namespace when using per-port Gateway without loadbalancing.gateway.name" }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}
{{- if not (index $state "active") }}
{{- fail "gateway-chart: loadbalancing.gateway.name is required when internal load balancing is enabled and no active ports[].lb is configured" }}
{{- end }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
  Effective Gateway listener/section name: ports[].lb.listenerName (or routes[].listenerName);
  if empty, loadbalancing.internal.http.listenerName or .grpc.listenerName ($grpc true for gRPC).
  Supports flat keys (loadbalancing.internal.http.listenerName) and nested YAML
  (.Values.loadbalancing.internal.http.listenerName as a map under .Values.loadbalancing).
  Args: (list $ctx $block $grpc) — $block is ports[].lb, routes[] entry, etc.
*/}}
{{- define "chart.lbGlobalHttpListenerName" -}}
{{- $ctx := . -}}
{{- $flat := index $ctx.Values "loadbalancing.internal.http.listenerName" | default "" | toString | trim -}}
{{- if ne $flat "" -}}
{{- $flat -}}
{{- else -}}
{{- $lr := index $ctx.Values "loadbalancing" | default dict -}}
{{- $in := index $lr "internal" | default dict -}}
{{- $http := index $in "http" | default dict -}}
{{- index $http "listenerName" | default "" | toString | trim -}}
{{- end -}}
{{- end -}}

{{- define "chart.lbGlobalGrpcListenerName" -}}
{{- $ctx := . -}}
{{- $flat := index $ctx.Values "loadbalancing.internal.grpc.listenerName" | default "" | toString | trim -}}
{{- if ne $flat "" -}}
{{- $flat -}}
{{- else -}}
{{- $lr := index $ctx.Values "loadbalancing" | default dict -}}
{{- $in := index $lr "internal" | default dict -}}
{{- $grpc := index $in "grpc" | default dict -}}
{{- index $grpc "listenerName" | default "" | toString | trim -}}
{{- end -}}
{{- end -}}

{{- define "chart.lbListenerName" -}}
{{- $ctx := index . 0 -}}
{{- $lb := index . 1 -}}
{{- $grpc := index . 2 -}}
{{- $v := $lb.listenerName | default "" | toString | trim -}}
{{- if ne $v "" -}}
{{- $v -}}
{{- else if $grpc -}}
{{- include "chart.lbGlobalGrpcListenerName" $ctx -}}
{{- else -}}
{{- include "chart.lbGlobalHttpListenerName" $ctx -}}
{{- end -}}
{{- end -}}

{{- define "chart.loadbalancingGatewayName" -}}
{{- index .Values "loadbalancing.gateway.name" | default "" | toString | trim -}}
{{- end -}}

{{- define "chart.loadbalancingGatewayNamespace" -}}
{{- $ns := index .Values "loadbalancing.gateway.namespace" -}}
{{- if or (eq $ns nil) (eq ($ns | toString) "") -}}
{{- include "chart.namespace" . -}}
{{- else -}}
{{- $ns | toString -}}
{{- end -}}
{{- end -}}

{{/* Gateway parentRefs: optional ports[].lb.name / .namespace (or routes[]) override defaults. Args: (list $ctx $block) */}}
{{- define "chart.lbGatewayParentName" -}}
{{- $ctx := index . 0 -}}
{{- $block := index . 1 -}}
{{- $n := $block.name | default "" | toString | trim -}}
{{- if ne $n "" -}}
{{- $n -}}
{{- else -}}
{{- include "chart.loadbalancingGatewayName" $ctx -}}
{{- end -}}
{{- end -}}

{{- define "chart.lbGatewayParentNamespace" -}}
{{- $ctx := index . 0 -}}
{{- $block := index . 1 -}}
{{- $ns := $block.namespace -}}
{{- if and (ne $ns nil) (ne ($ns | toString) "") -}}
{{- $ns | toString | trim -}}
{{- else -}}
{{- include "chart.loadbalancingGatewayNamespace" $ctx -}}
{{- end -}}
{{- end -}}

{{/* Service spec.ports[].port number for a ports[] entry (matches service.yaml). Args: (list $ctx $portEntry) */}}
{{- define "chart.servicePortForEntry" -}}
{{- $ctx := index . 0 -}}
{{- $p := index . 1 -}}
{{- $svcPort := index $ctx.Values "service.port" -}}
{{- $p.port | default $svcPort | default 80 | int -}}
{{- end -}}

{{/* Path match type from ports[].lb.path (default PathPrefix). */}}
{{- define "chart.lbPathType" -}}
{{- $lb := index . 0 -}}
{{- $path := $lb.path | default dict -}}
{{- $path.type | default "PathPrefix" -}}
{{- end -}}

{{- define "chart.lbPathValue" -}}
{{- $lb := index . 0 -}}
{{- $path := $lb.path | default dict -}}
{{- $path.value | default "/" -}}
{{- end -}}

{{/*
  Effective spec.hostnames for ports[].lb or lb.routes[] entry: uses .hostnames when non-empty;
  else loadbalancing.internal.http.(hostname|extrahostsnames) or .grpc.* when $grpc is true.
  Args: (list $ctx $hostBlock $grpc) — $hostBlock is a dict with optional .hostnames (e.g. $p.lb or $r).
*/}}
{{- define "chart.lbEffectiveHostnamesJSON" -}}
{{- $ctx := index . 0 -}}
{{- $block := index . 1 -}}
{{- $grpc := index . 2 -}}
{{- $fromLb := $block.hostnames | default list -}}
{{- $out := list -}}
{{- if gt (len $fromLb) 0 -}}
{{- $out = $fromLb -}}
{{- else -}}
{{- $hn := "" -}}
{{- $extra := list -}}
{{- if $grpc -}}
{{- $hn = index $ctx.Values "loadbalancing.internal.grpc.hostname" | default "" | toString -}}
{{- $extra = index $ctx.Values "loadbalancing.internal.grpc.extrahostsnames" | default list -}}
{{- else -}}
{{- $hn = index $ctx.Values "loadbalancing.internal.http.hostname" | default "" | toString -}}
{{- $extra = index $ctx.Values "loadbalancing.internal.http.extrahostsnames" | default list -}}
{{- end -}}
{{- if ne $hn "" -}}{{- $out = append $out $hn -}}{{- end -}}
{{- range $e := $extra -}}{{- $es := $e | toString -}}{{- if ne $es "" -}}{{- $out = append $out $es -}}{{- end -}}{{- end -}}
{{- end -}}
{{- $out | toJson -}}
{{- end -}}

{{/* YAML lines under spec.hostnames (4-space indent). Args: (list $ctx $hostBlock $grpc) */}}
{{- define "chart.lbHostnamesYAML" -}}
{{- $ctx := index . 0 -}}
{{- $block := index . 1 -}}
{{- $grpc := index . 2 -}}
{{- $fromLb := $block.hostnames | default list -}}
{{- $out := list -}}
{{- if gt (len $fromLb) 0 -}}
{{- $out = $fromLb -}}
{{- else -}}
{{- $hn := "" -}}
{{- $extra := list -}}
{{- if $grpc -}}
{{- $hn = index $ctx.Values "loadbalancing.internal.grpc.hostname" | default "" | toString -}}
{{- $extra = index $ctx.Values "loadbalancing.internal.grpc.extrahostsnames" | default list -}}
{{- else -}}
{{- $hn = index $ctx.Values "loadbalancing.internal.http.hostname" | default "" | toString -}}
{{- $extra = index $ctx.Values "loadbalancing.internal.http.extrahostsnames" | default list -}}
{{- end -}}
{{- if ne $hn "" -}}{{- $out = append $out $hn -}}{{- end -}}
{{- range $e := $extra -}}{{- $es := $e | toString -}}{{- if ne $es "" -}}{{- $out = append $out $es -}}{{- end -}}{{- end -}}
{{- end -}}
{{- range $out }}
    - {{ . | quote }}
{{- end -}}
{{- end -}}

{{/* JSON text for effective hostnames (HTTPRoute merge key only; do not fromJson this Helm version). Args: (list $ctx $lb) */}}
{{- define "chart.lbHostnamesKey" -}}
{{- $ctx := index . 0 -}}
{{- $lb := index . 1 -}}
{{- include "chart.lbEffectiveHostnamesJSON" (list $ctx $lb false) -}}
{{- end -}}

{{/* Merge key: listener + hostnames + parent Gateway (name/namespace) → one HTTPRoute. Args: (list $ctx $p) */}}
{{- define "chart.lbHttpRouteMergeKey" -}}
{{- $ctx := index . 0 -}}
{{- $p := index . 1 -}}
{{- $lb := index $p "lb" | default dict -}}
{{- $lis := include "chart.lbListenerName" (list $ctx $lb false) -}}
{{- $hk := include "chart.lbHostnamesKey" (list $ctx $lb) -}}
{{- $gn := include "chart.lbGatewayParentName" (list $ctx $lb) -}}
{{- $gns := include "chart.lbGatewayParentNamespace" (list $ctx $lb) -}}
{{- printf "%s#%s#%s#%s" $lis $hk $gn $gns -}}
{{- end -}}

{{/* gRPC via HTTPRoute: hostnames JSON for merge key (grpc global fallbacks). Args: (list $ctx $lb) */}}
{{- define "chart.lbHostnamesKeyGrpc" -}}
{{- $ctx := index . 0 -}}
{{- $lb := index . 1 -}}
{{- include "chart.lbEffectiveHostnamesJSON" (list $ctx $lb true) -}}
{{- end -}}

{{/* Merge key for gRPC ports rendered as HTTPRoute. Args: (list $ctx $p) */}}
{{- define "chart.lbGrpcHttpRouteMergeKey" -}}
{{- $ctx := index . 0 -}}
{{- $p := index . 1 -}}
{{- $lb := index $p "lb" | default dict -}}
{{- $lis := include "chart.lbListenerName" (list $ctx $lb true) -}}
{{- $hk := include "chart.lbHostnamesKeyGrpc" (list $ctx $lb) -}}
{{- $gn := include "chart.lbGatewayParentName" (list $ctx $lb) -}}
{{- $gns := include "chart.lbGatewayParentNamespace" (list $ctx $lb) -}}
{{- printf "%s#%s#%s#%s" $lis $hk $gn $gns -}}
{{- end -}}

{{- define "chart.grpcHttpRouteNameForMergedDefault" -}}
{{- $ctx := index . 0 -}}
{{- $mk := index . 1 | toString -}}
{{- $suffix := sha256sum $mk | trunc 12 -}}
{{- printf "%s-gr-m%s" (include "chart.fullname" $ctx) $suffix | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* Sanitized HTTPRoute name segment (HTTP and gRPC attach). */}}
{{- define "chart.lbRouteNameSafe" -}}
{{- $s := index . 0 | toString | lower -}}
{{- regexReplaceAll "[^a-z0-9-]+" $s "-" | trunc 50 | trimSuffix "-" -}}
{{- end -}}

{{- define "chart.httpRouteNameForPort" -}}
{{- $ctx := index . 0 -}}
{{- $p := index . 1 -}}
{{- $lb := index $p "lb" | default dict -}}
{{- $suffix := ($lb.httpRouteNameSuffix | default "") | toString -}}
{{- if ne $suffix "" -}}
{{- printf "%s-hr-%s" (include "chart.fullname" $ctx) (include "chart.lbRouteNameSafe" (list $suffix)) | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-hr-p%d" (include "chart.fullname" $ctx) ($p.port | int) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "chart.httpRouteNameForMergedDefault" -}}
{{- $ctx := index . 0 -}}
{{- $mk := index . 1 | toString -}}
{{- $suffix := sha256sum $mk | trunc 12 -}}
{{- printf "%s-hr-m%s" (include "chart.fullname" $ctx) $suffix | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "chart.grpcRouteNameForPort" -}}
{{- $ctx := index . 0 -}}
{{- $p := index . 1 -}}
{{- $lb := index $p "lb" | default dict -}}
{{- $suffix := ($lb.grpcRouteNameSuffix | default "") | toString -}}
{{- if ne $suffix "" -}}
{{- printf "%s-gr-%s" (include "chart.fullname" $ctx) (include "chart.lbRouteNameSafe" (list $suffix)) | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-gr-p%d" (include "chart.fullname" $ctx) ($p.port | int) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/*
  HealthCheckPolicy resolved scalars as JSON (use: $hcp := fromJson (include "chart.healthCheckPolicyContextJSON" .)).
  Keys: emitHttp, emitGrpc, httpInterval, httpTimeout, httpHealthy, httpUnhealthy, httpPath, httpCheckPort,
  grpcInterval, grpcTimeout, grpcHealthy, grpcUnhealthy, grpcCheckPort, grpcServiceName, grpcServiceNameEmit
*/}}
{{- define "chart.healthCheckPolicyContextJSON" -}}
{{- $root := . -}}
{{- $ports := $root.Values.ports | default list -}}
{{- $httpPorts := list -}}
{{- $grpcPorts := list -}}
{{- range $ports -}}
{{- if eq (include "chart.isGrpcPortItem" (list .)) "true" -}}
{{- $grpcPorts = append $grpcPorts . -}}
{{- else -}}
{{- $httpPorts = append $httpPorts . -}}
{{- end -}}
{{- end -}}
{{- $hasHttpSvc := gt (len $httpPorts) 0 -}}
{{- $hasGrpcSvc := gt (len $grpcPorts) 0 -}}
{{- $httpHcpOn := index $root.Values "loadbalancing.internal.http.enabled" | default false -}}
{{- $grpcHcpOn := index $root.Values "loadbalancing.internal.grpc.enabled" | default false -}}
{{- $emitHttp := and $hasHttpSvc $httpHcpOn -}}
{{- $emitGrpc := and $hasGrpcSvc $grpcHcpOn -}}
{{- $hcPortHttp := include "chart.port" $root | int -}}
{{- $httpPath := index $root.Values "loadbalancing.internal.http.healthCheck.path" | default "" | toString | trim -}}
{{- $httpPortOpt := index $root.Values "loadbalancing.internal.http.healthCheck.port" -}}
{{- $httpInterval := index $root.Values "loadbalancing.internal.http.healthCheck.checkIntervalSec" | default 5 -}}
{{- $httpTimeout := index $root.Values "loadbalancing.internal.http.healthCheck.timeoutSec" | default 5 -}}
{{- $httpHealthy := index $root.Values "loadbalancing.internal.http.healthCheck.healthyThreshold" | default 1 -}}
{{- $httpUnhealthy := index $root.Values "loadbalancing.internal.http.healthCheck.unhealthyThreshold" | default 3 -}}
{{- $hcGrpcPort := 50051 -}}
{{- if $hasGrpcSvc }}{{- $hcGrpcPort = (first $grpcPorts).port | int -}}{{- end -}}
{{- $grpcPortOpt := index $root.Values "loadbalancing.internal.grpc.healthCheck.port" -}}
{{- $grpcInterval := index $root.Values "loadbalancing.internal.grpc.healthCheck.checkIntervalSec" -}}
{{- if or (eq $grpcInterval nil) (eq ($grpcInterval | toString) "") }}{{- $grpcInterval = $httpInterval -}}{{- end -}}
{{- $grpcTimeout := index $root.Values "loadbalancing.internal.grpc.healthCheck.timeoutSec" -}}
{{- if or (eq $grpcTimeout nil) (eq ($grpcTimeout | toString) "") }}{{- $grpcTimeout = $httpTimeout -}}{{- end -}}
{{- $grpcHealthy := index $root.Values "loadbalancing.internal.grpc.healthCheck.healthyThreshold" -}}
{{- if or (eq $grpcHealthy nil) (eq ($grpcHealthy | toString) "") }}{{- $grpcHealthy = $httpHealthy -}}{{- end -}}
{{- $grpcUnhealthy := index $root.Values "loadbalancing.internal.grpc.healthCheck.unhealthyThreshold" -}}
{{- if or (eq $grpcUnhealthy nil) (eq ($grpcUnhealthy | toString) "") }}{{- $grpcUnhealthy = $httpUnhealthy -}}{{- end -}}
{{- $grpcSvcName := index $root.Values "loadbalancing.internal.grpc.healthCheck.grpcServiceName" -}}
{{- $grpcSvcStr := "" -}}
{{- if ne $grpcSvcName nil }}{{- $grpcSvcStr = $grpcSvcName | toString -}}{{- end -}}
{{- $httpCheckPort := $hcPortHttp -}}
{{- if and (ne $httpPortOpt nil) (ne ($httpPortOpt | toString) "") }}{{- $httpCheckPort = $httpPortOpt | int -}}{{- end -}}
{{- $grpcCheckPort := $hcGrpcPort -}}
{{- if and (ne $grpcPortOpt nil) (ne ($grpcPortOpt | toString) "") }}{{- $grpcCheckPort = $grpcPortOpt | int -}}{{- end -}}
{{- $grpcEmitName := ne $grpcSvcStr "" -}}
{{- dict
  "emitHttp" $emitHttp
  "emitGrpc" $emitGrpc
  "httpInterval" $httpInterval
  "httpTimeout" $httpTimeout
  "httpHealthy" $httpHealthy
  "httpUnhealthy" $httpUnhealthy
  "httpPath" $httpPath
  "httpCheckPort" $httpCheckPort
  "grpcInterval" $grpcInterval
  "grpcTimeout" $grpcTimeout
  "grpcHealthy" $grpcHealthy
  "grpcUnhealthy" $grpcUnhealthy
  "grpcCheckPort" $grpcCheckPort
  "grpcServiceName" $grpcSvcStr
  "grpcServiceNameEmit" $grpcEmitName
| toJson -}}
{{- end -}}
