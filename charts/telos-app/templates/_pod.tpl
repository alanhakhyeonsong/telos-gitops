{{/* httpGet 프로브 한 개. 인자: dict "p" <프로브 값> */}}
{{- define "telos-app.probe" -}}
httpGet:
  path: {{ .p.path }}
  port: http
{{- with .p.periodSeconds }}
periodSeconds: {{ . }}
{{- end }}
{{- with .p.timeoutSeconds }}
timeoutSeconds: {{ . }}
{{- end }}
{{- with .p.failureThreshold }}
failureThreshold: {{ . }}
{{- end }}
{{- end -}}

{{/*
공용 Pod 템플릿 (Deployment, CronJob). restricted PSS 를 만족하도록 고정하고,
앱이 고를 수 있는 것은 readOnlyRootFilesystem 하나다 (design.md §3.8, ADR 0008).
*/}}
{{- define "telos-app.podTemplate" -}}
{{- $v := .Values -}}
{{- $g := $v.global -}}
{{- $name := include "telos-app.fullname" . -}}
{{- $isCron := eq $v.workload.type "cronjob" -}}
{{- $platformAnnotations := dict "telos.io/image-digest" $v.image.digest -}}
{{- with $v.trace.sourceSha }}{{ $_ := set $platformAnnotations "telos.io/source-sha" . }}{{ end -}}
{{- with $v.trace.buildTag }}{{ $_ := set $platformAnnotations "telos.io/build-tag" . }}{{ end -}}
{{- with $v.trace.buildId }}{{ $_ := set $platformAnnotations "telos.io/build-id" (toString .) }}{{ end -}}
{{- /* 메트릭 scrape 보조 경로 (ADR 0030, D3). PodMonitor CRD 가 없는 대상 클러스터는 Alloy 가 이 어노테이션을 보고 scrape 한다 */ -}}
{{- if $v.observability.metrics.scrape }}{{ $_ := set $platformAnnotations "telos.io/metrics-scrape" "true" }}{{ $_ := set $platformAnnotations "telos.io/metrics-path" $v.observability.metrics.path }}{{ end -}}
{{- if or $v.config.env $v.config.files }}
{{- $_ := set $platformAnnotations "checksum/config" (include (print .Template.BasePath "/configmap.yaml") . | sha256sum) }}
{{- end -}}
{{- $serviceVersion := $v.trace.sourceSha | default $v.image.tag | default (include "telos-app.version" .) -}}
metadata:
  labels:
    {{- include "telos-app.labels" . | nindent 4 }}
    {{- with $v.podLabels }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
  annotations:
    {{- /* 플랫폼 값이 사용자 값보다 우선한다 */}}
    {{- merge $platformAnnotations $v.podAnnotations | toYaml | nindent 4 }}
spec:
  serviceAccountName: {{ $name }}
  automountServiceAccountToken: {{ $v.serviceAccount.automountToken }}
  {{- /* 테넌트 pull robot Secret. 플랫폼이 네임스페이스에 배포한다 (ADR 0011) */}}
  imagePullSecrets:
    - name: {{ $v.imagePullSecretName }}
  {{- if $isCron }}
  restartPolicy: Never
  {{- end }}
  terminationGracePeriodSeconds: {{ $v.shutdown.terminationGracePeriodSeconds }}
  securityContext:
    runAsNonRoot: true
    seccompProfile:
      type: RuntimeDefault
  {{- if and $v.topologySpread.enabled (not $isCron) }}
  topologySpreadConstraints:
    {{- range list "kubernetes.io/hostname" "topology.kubernetes.io/zone" }}
    - topologyKey: {{ . }}
      maxSkew: 1
      whenUnsatisfiable: ScheduleAnyway
      labelSelector:
        matchLabels:
          {{- include "telos-app.selectorLabels" $ | nindent 10 }}
      matchLabelKeys:
        - pod-template-hash
    {{- end }}
  {{- end }}
  {{- with $v.nodeSelector }}
  nodeSelector:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- with $v.tolerations }}
  tolerations:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  containers:
    - name: app
      image: {{ include "telos-app.image" . | quote }}
      imagePullPolicy: IfNotPresent
      {{- with $v.workload.command }}
      command:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with $v.workload.args }}
      args:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      ports:
        - name: http
          containerPort: {{ $v.containerPort }}
          protocol: TCP
        {{- if $v.observability.metrics.scrape }}
        - name: metrics
          containerPort: {{ $v.observability.metrics.port }}
          protocol: TCP
        {{- end }}
      env:
        - name: TZ
          value: {{ $v.timeZone | quote }}
        - name: LOG_FORMAT
          value: {{ $v.observability.logFormat | quote }}
        - name: TELOS_TENANT
          value: {{ $g.tenant | quote }}
        - name: TELOS_APP
          value: {{ $g.app | quote }}
        - name: TELOS_CLUSTER_ID
          value: {{ $g.clusterId | quote }}
        - name: K8S_POD_NAME
          valueFrom:
            fieldRef:
              fieldPath: metadata.name
        - name: K8S_NODE_NAME
          valueFrom:
            fieldRef:
              fieldPath: spec.nodeName
        {{- if $v.observability.otel.enabled }}
        {{- /* OTel SDK 표준 환경변수 (design.md §6.5). $(VAR) 는 위에서 정의한 변수만 참조할 수 있다 */}}
        - name: OTEL_SERVICE_NAME
          value: {{ $g.app | quote }}
        {{- with $g.otlpEndpoint }}
        - name: OTEL_EXPORTER_OTLP_ENDPOINT
          value: {{ . | quote }}
        {{- end }}
        - name: OTEL_EXPORTER_OTLP_PROTOCOL
          value: {{ $v.observability.otel.protocol | quote }}
        {{- $attrs := list (printf "service.namespace=%s" $g.tenant) (printf "deployment.environment=%s" $g.clusterId) (printf "service.version=%s" $serviceVersion) "k8s.pod.name=$(K8S_POD_NAME)" "k8s.node.name=$(K8S_NODE_NAME)" }}
        {{- range $k, $val := $v.observability.otel.resourceAttributes }}
        {{- $attrs = append $attrs (printf "%s=%v" $k $val) }}
        {{- end }}
        - name: OTEL_RESOURCE_ATTRIBUTES
          value: {{ join "," $attrs | quote }}
        {{- else }}
        - name: OTEL_SDK_DISABLED
          value: "true"
        {{- end }}
        {{- range $k, $val := $v.env }}
        - name: {{ $k }}
          value: {{ $val | toString | quote }}
        {{- end }}
      {{- if or $v.config.env $v.secrets.env }}
      envFrom:
        {{- if $v.config.env }}
        - configMapRef:
            name: {{ $name }}-config-env
        {{- end }}
        {{- if $v.secrets.env }}
        - secretRef:
            name: {{ $name }}-secret-env
        {{- end }}
      {{- end }}
      {{- if not $isCron }}
      {{- range $kind := list "startup" "liveness" "readiness" }}
      {{- $p := index $v.probes $kind }}
      {{- if and $p (ne $p.enabled false) }}
      {{ $kind }}Probe:
        {{- include "telos-app.probe" (dict "p" $p) | nindent 8 }}
      {{- end }}
      {{- end }}
      {{- if gt (int $v.shutdown.preStopSleepSeconds) 0 }}
      {{- /* 엔드포인트 제거가 퍼질 때까지 기다린다. 이미지에 sleep 바이너리가 없어도 되는 네이티브 sleep (1.32 GA) */}}
      lifecycle:
        preStop:
          sleep:
            seconds: {{ $v.shutdown.preStopSleepSeconds }}
      {{- end }}
      {{- end }}
      {{- with $v.resources }}
      resources:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      securityContext:
        runAsNonRoot: true
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: {{ $v.security.readOnlyRootFilesystem }}
        capabilities:
          drop: ["ALL"]
        seccompProfile:
          type: RuntimeDefault
      volumeMounts:
        - name: tmp
          mountPath: /tmp
        {{- if $v.config.files }}
        - name: config-files
          mountPath: {{ $v.config.mountPath }}
          readOnly: true
        {{- end }}
        {{- if $v.secrets.files }}
        - name: secret-files
          mountPath: {{ $v.secrets.mountPath }}
          readOnly: true
        {{- end }}
        {{- range $i, $c := $v.config.existing }}
        - name: existing-config-{{ $i }}
          mountPath: {{ $c.mountPath }}
          readOnly: true
        {{- end }}
        {{- range $i, $t := $v.serviceAccount.projectedTokens }}
        - name: projected-token-{{ $i }}
          mountPath: {{ $t.mountPath }}
          readOnly: true
        {{- end }}
  volumes:
    - name: tmp
      emptyDir:
        sizeLimit: {{ $v.security.tmpSizeLimit }}
    {{- if $v.config.files }}
    - name: config-files
      configMap:
        name: {{ $name }}-config-files
    {{- end }}
    {{- if $v.secrets.files }}
    - name: secret-files
      secret:
        secretName: {{ $name }}-secret-files
    {{- end }}
    {{- range $i, $c := $v.config.existing }}
    - name: existing-config-{{ $i }}
      configMap:
        name: {{ $c.name }}
    {{- end }}
    {{- /* audience 를 정한 서비스 계정 토큰 (0.4.0). kubelet 이 만료 전에 파일을 갈아 끼우므로 앱은 쓸 때마다 다시 읽는다 */}}
    {{- range $i, $t := $v.serviceAccount.projectedTokens }}
    - name: projected-token-{{ $i }}
      projected:
        sources:
          - serviceAccountToken:
              audience: {{ $t.audience | quote }}
              expirationSeconds: {{ $t.expirationSeconds | default 600 }}
              path: token
    {{- end }}
{{- end -}}
