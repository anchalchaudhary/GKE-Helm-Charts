{{/* Sanitized app identifier for K8s names and app.kubernetes.io/name (hyphens + underscores removed). */}}
{{- define "chart.applicationName" -}}
{{- $name := .Values.applicationName | toString | trim }}
{{- $raw := required "gateway-chart: applicationName is required (set in values or --set applicationName=...)" $name }}
{{- $sanitized := $raw | replace "-" "" | replace "_" "" }}
{{- required "gateway-chart: applicationName must contain at least one non-hyphen/non-underscore character" $sanitized | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Organization prefix for labels (e.g. myorg, custom-org). Used in chart.labels and
resource-specific labels when used. Default: myorg.
*/}}
{{- define "chart.org" -}}
{{- .Values.org | default "myorg" | toString }}
{{- end }}

{{/*
Naming: myorg-[ENV]-[LoB]-[REGION]-[TYPE]-[COMPONENT/APP]-[N*]
N* (deployer.taskId) only for resources that change per task (Deployment).
*/}}
{{/* Six core name segments (org-env-lob-region-type-app); normalization applied by fullname* callers. */}}
{{- define "chart.fullnameSegments" -}}
{{- $org := include "chart.org" . }}
{{- $deployer:= .Values.deployer| default dict }}
{{- $env := .Values.env | default (index $deployer "environment") | default "dev" | toString }}
{{- $lob := .Values.lob | default "devops" | toString }}
{{- $region := .Values.region | default "mum" | toString }}
{{- $ctype := .Values.componentType | default "http" | toString }}
{{- $app := include "chart.applicationName" . | toString }}
{{- printf "%s-%s-%s-%s-%s-%s" $org $env $lob $region $ctype $app }}
{{- end }}

{{- define "chart.fullname" -}}
{{- include "chart.fullnameSegments" . | replace "_" "-" | lower | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "chart.fullnameWithTask" -}}
{{- $base := include "chart.fullnameSegments" . }}
{{- $taskId := index .Values "deployer.taskId" | default "01" | toString }}
{{- printf "%s-%s" $base $taskId | replace "_" "-" | lower | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/* Service names: HTTP (non-gRPC) ports vs gRPC-only Service */}}
{{- define "chart.fullnameHttp" -}}
{{- printf "%s-http" (include "chart.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- define "chart.fullnameGrpc" -}}
{{- printf "%s-grpc" (include "chart.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/* HealthCheckPolicy metadata.name (networking.gke.io) — keep in sync with templates/healthcheckpolicy.yaml */}}
{{- define "chart.healthCheckPolicyNameHttp" -}}
{{- printf "%s-hcp-http" (include "chart.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- define "chart.healthCheckPolicyNameGrpc" -}}
{{- printf "%s-hcp-grpc" (include "chart.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
True when this chart renders Kubernetes Service manifests (requires at least one ports[] entry).
*/}}
{{- define "chart.hasKubernetesService" -}}
{{- $ports := .Values.ports | default list -}}
{{- if gt (len $ports) 0 }}true{{- end -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "chart.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Namespace in which resources will be provisioned
Value from helm release will always be given priority
*/}}
{{- define "chart.namespace" -}}
{{- .Release.Namespace -}}
{{- end }}

{{/*
Selector labels used by Service (name + instance only). No leading/trailing newlines.
*/}}
{{- define "chart.serviceSelectorLabels" -}}
{{- printf "app.kubernetes.io/name: %s\napp.kubernetes.io/instance: %s" (include "chart.applicationName" . | quote) (.Release.Name | quote) }}
{{- end }}

{{/*
Deployment selector labels (must match pod template labels). No leading/trailing newlines.
*/}}
{{- define "chart.deploymentSelectorLabels" -}}
{{- $org := include "chart.org" . }}
{{- printf "app.kubernetes.io/name: %s\napp.kubernetes.io/instance: %s\n%s/deployer.id: %s" (include "chart.applicationName" . | quote) (.Release.Name | quote) $org ((index .Values "deployer.taskId") | default "01" | quote) }}
{{- end }}

{{/*
imageTag for app.kubernetes.io/version label. When imageTag is a full path,
takes last two path segments joined by hyphens.
Otherwise applies replace ":" "-" and "." "-" for label-safe output.
*/}}
{{- define "chart.imageTagLabel" -}}
{{- $img := .Values.imageTag | default "latest" | toString }}
{{- $parts := splitList "/" $img }}
{{- if ge (len $parts) 2 }}
{{- $penult := index $parts (sub (len $parts) 2) }}
{{- $last := last $parts }}
{{- (printf "%s-%s" $penult $last) | replace ":" "-" | replace "." "-" }}
{{- else }}
{{- $img | replace ":" "-" | replace "." "-" }}
{{- end }}
{{- end }}

{{/*
Common labels applied to all resources and pod template. No leading/trailing newlines.
*/}}
{{- define "chart.labels" -}}
{{- $org := include "chart.org" . }}
{{- printf "helm.sh/chart: %s\napp.kubernetes.io/name: %s\napp.kubernetes.io/instance: %s\napp.kubernetes.io/version: %s\napp.kubernetes.io/managed-by: %s\n%s/deployer.id: %s\n%s/deployer.space: %s\n%s/deployer.environment: %s\n%s/deployer.project: %s\n%s/lob: %s\n%s/pod: %s\n%s/gitrepo: %s" (include "chart.chart" . | quote) (include "chart.applicationName" . | quote) (.Release.Name | quote) (include "chart.imageTagLabel" . | quote) (.Release.Service | quote) $org ((index .Values "deployer.taskId") | default "01" | quote) $org ((index .Values "deployer.space") | quote) $org ((index .Values "deployer.environment") | quote) $org ((index .Values "deployer.project") | quote) $org (.Values.lob | quote) $org (.Values.pod | quote) $org (.Values.gitrepo | quote) }}
{{- with .Values.extraLabels }}
{{- "\n" }}{{- toYaml . | trim }}
{{- end }}
{{- end }}

{{- define "chart.serviceAccountName" -}}
{{- $sa := index .Values "serviceAccount" | default dict }}
{{- $create := index $sa "create" | default (index .Values "serviceAccount.create") }}
{{- if $create }}
{{- include "chart.fullname" . }}
{{- else }}
{{- index .Values "serviceAccount.name" | default (index $sa "name") | default "default" }}
{{- end }}
{{- end }}

{{/*
When ports[] is non-empty, fail unless exactly one entry has primary: true (probes and chart.httpPort use that entry).
*/}}
{{- define "chart.validatePortsPrimary" -}}
{{- $ports := .Values.ports | default list }}
{{- if gt (len $ports) 0 }}
{{- $marked := list }}
{{- range $ports }}
{{- if .primary }}
{{- $marked = append $marked 1 }}
{{- end }}
{{- end }}
{{- if ne (len $marked) 1 }}
{{- fail (printf "gateway-chart: exactly one ports[] entry must have primary: true when ports is non-empty (found %d)" (len $marked)) }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Kubernetes port name for one ports[] entry.
Explicit name wins. Else if type is set: "<lowercase-type>-<port>" (e.g. http-80, grpc-50051).
Else: "http" (legacy default when only port is set).
*/}}
{{- define "chart.portItemName" -}}
{{- $p := index . 0 }}
{{- if and $p.name (ne ($p.name | toString) "") }}
{{- $p.name | toString }}
{{- else if and $p.type (ne ($p.type | toString) "") }}
{{- $raw := $p.type | toString | lower }}
{{- $ty := regexReplaceAll "[^a-z0-9-]+" $raw "-" }}
{{- $ty = trimAll "-" $ty }}
{{- $ty = regexReplaceAll "--+" $ty "-" }}
{{- if or (eq $ty "") (eq $ty "-") }}
{{- $ty = "http" }}
{{- end }}
{{- printf "%s-%d" $ty ($p.port | int) }}
{{- else }}
{{- "http" }}
{{- end }}
{{- end }}

{{/*
True (string "true") if ports[$idx] uses the same chart.portItemName as an earlier ports[] row.
Used to dedupe Service spec.ports and Pod container ports when the same listener is exposed via multiple Gateway routes.
Args: (list $portsList $idx)
*/}}
{{- define "chart.portItemIsEarlierDuplicate" -}}
{{- $list := index . 0 -}}
{{- $idx := index . 1 | int -}}
{{- $p := index $list $idx -}}
{{- $pn := include "chart.portItemName" (list $p) -}}
{{- $dup := false -}}
{{- range $j, $q := $list -}}
{{- if and (lt ($j | int) $idx) (eq (include "chart.portItemName" (list $q)) $pn) -}}
{{- $dup = true -}}
{{- end -}}
{{- end -}}
{{- if $dup -}}true{{- end -}}
{{- end -}}

{{/*
True (string "true") if this ports[] entry is gRPC (name grpc or type grpc, case-insensitive).
*/}}
{{- define "chart.isGrpcPortItem" -}}
{{- $p := index . 0 }}
{{- $n := $p.name | default "" | toString | lower }}
{{- $t := $p.type | default "" | toString | lower }}
{{- if or (eq $n "grpc") (eq $t "grpc") }}true{{- end }}
{{- end }}

{{/*
Container/Service port name for the primary ports[] entry (primary: true). If ports[] is empty, legacy name "http".
*/}}
{{- define "chart.httpPort" -}}
{{- $ports := .Values.ports | default list -}}
{{- if eq (len $ports) 0 -}}
{{- print "http" -}}
{{- else -}}
{{- $prim := list -}}
{{- range $ports }}{{- if .primary }}{{- $prim = append $prim . }}{{- end }}{{- end -}}
{{- include "chart.portItemName" (list (first $prim)) -}}
{{- end -}}
{{- end }}

{{- define "chart.port" -}}
{{- $ports := .Values.ports | default list -}}
{{- $svcPort := index .Values "service.port" }}
{{- $svcTarget := index .Values "service.targetPort" -}}
{{- if eq (len $ports) 0 -}}
{{- $svcPort | default $svcTarget | default 80 -}}
{{- else -}}
{{- $prim := list -}}
{{- range $ports }}{{- if .primary }}{{- $prim = append $prim . }}{{- end }}{{- end -}}
{{- (first $prim).port | default $svcPort | default $svcTarget | default 80 -}}
{{- end -}}
{{- end }}

{{/*
Probe port for startup/liveness/readiness. Args: (list . "startup"|"liveness"|"readiness").
Returns probe.<kind>.port if set, else primary port (ports[] entry with primary: true).
Supports flat keys (probe.liveness.port) and nested structure (probe.liveness.port).
*/}}
{{- define "chart.probePort" -}}
{{- $ctx := index . 0 -}}
{{- $kind := index . 1 -}}
{{- $flatKey := printf "probe.%s.port" $kind -}}
{{- $flat := index $ctx.Values $flatKey -}}
{{- $nest := index (index (index $ctx.Values "probe" | default dict) $kind | default dict) "port" -}}
{{- if not (kindIs "invalid" $flat) }}
{{- $flat }}
{{- else if not (kindIs "invalid" $nest) }}
{{- $nest }}
{{- else }}
{{- $ports := $ctx.Values.ports | default list -}}
{{- if eq (len $ports) 0 -}}
{{- include "chart.port" $ctx -}}
{{- else -}}
{{- include "chart.httpPort" $ctx -}}
{{- end -}}
{{- end }}
{{- end }}

{{/*
Explicit probe handler type for startup/liveness/readiness. Args: (list . "startup"|"liveness"|"readiness").
Returns lowercase "http", "grpc", or empty when unset (caller infers from matching ports[] entry).
Supports flat probe.<kind>.type and nested probe.<kind>.type.
*/}}
{{- define "chart.probeType" -}}
{{- $ctx := index . 0 -}}
{{- $kind := index . 1 -}}
{{- $flatKey := printf "probe.%s.type" $kind -}}
{{- $flat := index $ctx.Values $flatKey -}}
{{- $nest := index (index (index $ctx.Values "probe" | default dict) $kind | default dict) "type" -}}
{{- $raw := "" -}}
{{- if not (kindIs "invalid" $flat) -}}
{{- $raw = $flat | toString -}}
{{- else if not (kindIs "invalid" $nest) -}}
{{- $raw = $nest | toString -}}
{{- end -}}
{{- $t := $raw | lower | trim -}}
{{- if eq $t "http" -}}http{{- else if eq $t "grpc" -}}grpc{{- else if ne $t "" -}}
{{- fail (printf "gateway-chart: probe.%s.type must be http, grpc, or empty (got %q)" $kind $raw) -}}
{{- end -}}
{{- end }}

{{/*
Container port number for gRPC probes (API requires int). Args: (list $ctx $refStr $hit).
$refStr: trimmed chart.probePort output; $hit: matching ports[] entry or nil.
*/}}
{{- define "chart.grpcProbePortNumber" -}}
{{- $ctx := index . 0 -}}
{{- $refStr := index . 1 -}}
{{- $hit := index . 2 -}}
{{- if $hit -}}
{{- $hit.port | int -}}
{{- else if regexMatch "^[0-9]+$" $refStr -}}
{{- $refStr | int -}}
{{- else -}}
{{- include "chart.port" $ctx | int -}}
{{- end -}}
{{- end }}

{{/*
Startup/liveness/readiness probe body. Args: (list $ctx "startup"|"liveness"|"readiness").
Probe handler: probe.<kind>.type http|grpc when set; else inferred from the ports[] row matching chart.probePort.
If probe.<kind>.type is unset and there is no matching row but ports[] has exactly one entry, infer http/grpc from ports[0] (e.g. probe port override not listed in ports[]).
httpGet uses chart.probePort (name or number); grpc uses container port number (gRPC probe API requires int).
Optional: probe.<kind>.grpc.service (flat key) for GRPC health service name.
*/}}
{{- define "chart.containerProbe" -}}
{{- $ctx := index . 0 }}
{{- $kind := index . 1 }}
{{- $pre := printf "probe.%s" $kind }}
{{- $def := index (dict "startup" (dict "idl" 10 "per" 10 "to" 5 "fail" 30) "liveness" (dict "idl" 15 "per" 20 "to" 5 "fail" 3) "readiness" (dict "idl" 5 "per" 10 "to" 5 "fail" 3)) $kind }}
{{- $ports := $ctx.Values.ports | default list }}
{{- $refStr := include "chart.probePort" (list $ctx $kind) | trim }}
{{- $hits := list }}
{{- range $ports }}
{{- $pn := include "chart.portItemName" (list .) }}
{{- if or (eq $pn $refStr) (and .name (eq (.name | toString) $refStr)) }}
{{- $hits = append $hits . }}
{{- end }}
{{- end }}
{{- if not (first $hits) }}
{{- if regexMatch "^[0-9]+$" $refStr }}
{{- $want := int $refStr }}
{{- range $ports }}
{{- if eq (.port | int) $want }}
{{- $hits = append $hits . }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}
{{- $hit := first $hits }}
{{- $ptype := include "chart.probeType" (list $ctx $kind) | trim }}
{{- $useGrpc := false }}
{{- if eq $ptype "grpc" }}
{{- $useGrpc = true }}
{{- else if eq $ptype "http" }}
{{- $useGrpc = false }}
{{- else if $hit }}
{{- if eq (include "chart.isGrpcPortItem" (list $hit)) "true" }}
{{- $useGrpc = true }}
{{- end }}
{{- else if eq (len $ports) 1 }}
{{- if eq (include "chart.isGrpcPortItem" (list (first $ports))) "true" }}
{{- $useGrpc = true }}
{{- end }}
{{- end }}
{{- if $useGrpc }}
grpc:
  port: {{ include "chart.grpcProbePortNumber" (list $ctx $refStr $hit) }}
  {{- $grpcSvc := index $ctx.Values (printf "%s.grpc.service" $pre) }}
  {{- if $grpcSvc }}
  service: {{ $grpcSvc | quote }}
  {{- end }}
{{- else }}
httpGet:
  path: {{ (index $ctx.Values (printf "%s.path" $pre)) | default "/" | quote }}
  port: {{ include "chart.probePort" (list $ctx $kind) }}
{{- end }}
initialDelaySeconds: {{ index $ctx.Values (printf "%s.initialDelaySeconds" $pre) | default $def.idl }}
periodSeconds: {{ index $ctx.Values (printf "%s.periodSeconds" $pre) | default $def.per }}
timeoutSeconds: {{ index $ctx.Values (printf "%s.timeoutSeconds" $pre) | default $def.to }}
failureThreshold: {{ index $ctx.Values (printf "%s.failureThreshold" $pre) | default $def.fail }}
{{- end }}

{{- define "chart.startupProbe" -}}
{{- include "chart.containerProbe" (list . "startup") }}
{{- end }}

{{- define "chart.livenessProbe" -}}
{{- include "chart.containerProbe" (list . "liveness") }}
{{- end }}

{{- define "chart.readinessProbe" -}}
{{- include "chart.containerProbe" (list . "readiness") }}
{{- end }}

{{- define "chart.resources" -}}
cpu: {{ (.Values.cpu | default "500m") | quote }}
memory: {{ (.Values.memory | default "512Mi") | quote }}
{{- end }}

{{/*
Autoscaling on/off marker: outputs the string "true" when HPA should run, empty when not.
Nested scaling.enabled wins over flat scaling.enabled; default is on when both unset.
*/}}
{{- define "chart.scalingEnabled" -}}
{{- $scaling := .Values.scaling | default dict }}
{{- $nestEn := index $scaling "enabled" }}
{{- $flatEn := index .Values "scaling.enabled" }}
{{- $scaleOn := ternary $nestEn $flatEn (not (kindIs "invalid" $nestEn)) }}
{{- $use := ternary $scaleOn true (not (kindIs "invalid" $scaleOn)) }}
{{- if $use }}true{{- end }}
{{- end }}
