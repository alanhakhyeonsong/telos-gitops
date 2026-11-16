{{/* 리소스 이름은 앱 이름 하나로 둔다. 네임스페이스가 앱마다 따로라 충돌하지 않는다 (ADR 0008) */}}
{{- define "telos-app.fullname" -}}
{{- .Values.global.app -}}
{{- end -}}

{{/* 이미지 참조. 태그는 사람이 읽는 값, 실행 기준은 digest 다 (design.md §4.4.1, ADR 0013) */}}
{{- define "telos-app.image" -}}
{{- $i := .Values.image -}}
{{- if $i.tag -}}
{{- printf "%s:%s@%s" $i.repository $i.tag $i.digest -}}
{{- else -}}
{{- printf "%s@%s" $i.repository $i.digest -}}
{{- end -}}
{{- end -}}

{{/* app.kubernetes.io/version: 태그, 없으면 digest 앞 12자. 라벨 값 63자 제한을 지킨다 */}}
{{- define "telos-app.version" -}}
{{- if .Values.image.tag -}}
{{- regexReplaceAll "[-._]+$" (.Values.image.tag | trunc 63) "" -}}
{{- else -}}
{{- .Values.image.digest | trimPrefix "sha256:" | trunc 12 -}}
{{- end -}}
{{- end -}}

{{/* 셀렉터 라벨. 바뀌면 Deployment 를 다시 만들어야 하므로 이 두 개로 고정한다 */}}
{{- define "telos-app.selectorLabels" -}}
app.kubernetes.io/name: {{ .Values.global.app }}
app.kubernetes.io/instance: {{ .Release.Name | trunc 63 | trimSuffix "-" }}
{{- end -}}

{{- define "telos-app.labels" -}}
{{ include "telos-app.selectorLabels" . }}
app.kubernetes.io/version: {{ include "telos-app.version" . | quote }}
app.kubernetes.io/component: {{ .Values.workload.type }}
app.kubernetes.io/part-of: telos
app.kubernetes.io/managed-by: {{ .Release.Service }}
telos.io/tenant: {{ .Values.global.tenant }}
telos.io/app: {{ .Values.global.app }}
{{- end -}}

{{/* 유효 복제 수: HPA 를 쓰면 minReplicas, 아니면 replicas */}}
{{- define "telos-app.effectiveReplicas" -}}
{{- if .Values.autoscaling.enabled -}}
{{- .Values.autoscaling.minReplicas -}}
{{- else -}}
{{- .Values.workload.replicas -}}
{{- end -}}
{{- end -}}

{{- define "telos-app.isDeployment" -}}
{{- if has .Values.workload.type (list "service" "worker") -}}true{{- end -}}
{{- end -}}

{{/* 차트가 직접 넣는 환경변수 이름. 사용자 env 와 겹치면 실패시킨다 (_validate.tpl) */}}
{{- define "telos-app.reservedEnv" -}}
{{- toJson (list "TZ" "LOG_FORMAT" "TELOS_TENANT" "TELOS_APP" "TELOS_CLUSTER_ID" "K8S_POD_NAME" "K8S_NODE_NAME" "OTEL_SERVICE_NAME" "OTEL_EXPORTER_OTLP_ENDPOINT" "OTEL_EXPORTER_OTLP_PROTOCOL" "OTEL_RESOURCE_ATTRIBUTES" "OTEL_SDK_DISABLED") -}}
{{- end -}}
