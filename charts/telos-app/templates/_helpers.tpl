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

{{/* 상시 실행 워크로드(service, worker). Deployment 또는 Rollout 이다 */}}
{{- define "telos-app.isLongRunning" -}}
{{- if has .Values.workload.type (list "service" "worker") -}}true{{- end -}}
{{- end -}}

{{/* 점진 배포(블루그린·카나리)면 Rollout, 아니면 Deployment (0.5.0, ADR 0035) */}}
{{- define "telos-app.isProgressive" -}}
{{- if has .Values.workload.strategy (list "BlueGreen" "Canary") -}}true{{- end -}}
{{- end -}}

{{- define "telos-app.isDeployment" -}}
{{- if and (include "telos-app.isLongRunning" .) (not (include "telos-app.isProgressive" .)) -}}true{{- end -}}
{{- end -}}

{{- define "telos-app.isRollout" -}}
{{- if and (include "telos-app.isLongRunning" .) (include "telos-app.isProgressive" .) -}}true{{- end -}}
{{- end -}}

{{/*
Rollout 이 보조 Service·트래픽 라우팅을 쓰는지. detach(점진 → 롤링 1단계)면 Rollout 이 Service 를 놓게 하려고 참조하지 않는다.
한 번에 Rollout → Deployment 로 바꾸면 Rollouts 가 Service selector 에 넣은 해시가 남아 약 2초 엔드포인트가 0개다 (ADR 0035 실측 8·9).
<app>-canary Service 와 HTTPRoute 모양은 이 값이 아니라 telos-app.hasCanaryService 를 따른다 (0.6.0)
*/}}
{{- define "telos-app.isCanary" -}}
{{- if and (include "telos-app.isRollout" .) (eq .Values.workload.strategy "Canary") (not .Values.workload.progressive.detach) -}}true{{- end -}}
{{- end -}}

{{- define "telos-app.isBlueGreen" -}}
{{- if and (include "telos-app.isRollout" .) (eq .Values.workload.strategy "BlueGreen") (not .Values.workload.progressive.detach) -}}true{{- end -}}
{{- end -}}

{{/*
<app>-canary Service 를 만드는지 (0.6.0). route.enabled 면 전략과 무관하게 늘 만들고 HTTPRoute 도 늘 backendRef 두 개다.
전략을 바꿔도 HTTPRoute 모양이 같아 Rollout 이 동기화가 HTTPRoute 를 적용하기를 기다리는 관계가 없다 (ADR 0035 실측 14·16).
route 가 없으면 카나리만 만든다 (Pod 수로 나눈다)
*/}}
{{- define "telos-app.hasCanaryService" -}}
{{- if eq .Values.workload.type "service" -}}
{{- if or .Values.route.enabled (include "telos-app.isCanary" .) -}}true{{- end -}}
{{- end -}}
{{- end -}}

{{/* 블루그린 미리보기 호스트. 테넌트 와일드카드 리스너·인증서(*.<tenant>.<appsDomain>) 안이다 */}}
{{- define "telos-app.previewHost" -}}
{{- printf "%s-preview.%s.%s" .Values.global.app .Values.global.tenant .Values.global.appsDomain -}}
{{- end -}}

{{/* 카나리 단계 프리셋. 사용자는 단계를 직접 쓰지 않는다 (ADR 0014 자유 입력 금지) */}}
{{- define "telos-app.canarySteps" -}}
{{- $weights := dict "standard" (list 20 50) "fast" (list 50) -}}
{{- $pause := dict -}}
{{- if not .Values.workload.progressive.manualGate -}}{{- $pause = dict "duration" "2m" -}}{{- end -}}
{{- $steps := list -}}
{{- range (get $weights .Values.workload.progressive.preset) -}}
{{- $steps = append $steps (dict "setWeight" .) -}}
{{- $steps = append $steps (dict "pause" $pause) -}}
{{- end -}}
{{- toYaml $steps -}}
{{- end -}}

{{/* 차트가 직접 넣는 환경변수 이름. 사용자 env 와 겹치면 실패시킨다 (_validate.tpl) */}}
{{- define "telos-app.reservedEnv" -}}
{{- toJson (list "TZ" "LOG_FORMAT" "TELOS_TENANT" "TELOS_APP" "TELOS_CLUSTER_ID" "K8S_POD_NAME" "K8S_NODE_NAME" "OTEL_SERVICE_NAME" "OTEL_EXPORTER_OTLP_ENDPOINT" "OTEL_EXPORTER_OTLP_PROTOCOL" "OTEL_RESOURCE_ATTRIBUTES" "OTEL_SDK_DISABLED") -}}
{{- end -}}
