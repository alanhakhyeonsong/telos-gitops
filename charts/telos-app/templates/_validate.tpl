{{/*
values 검증. 모든 템플릿 맨 위에서 부른다. 스키마(values.schema.json)로 표현하기 어렵거나
플랫폼이 나중에 넣는 값(global.*)은 여기서 한국어 메시지로 실패시킨다.
*/}}
{{- define "telos-app.validate" -}}
{{- $v := .Values -}}
{{- $g := $v.global -}}
{{- $rfc1123 := "^[a-z0-9]([-a-z0-9]*[a-z0-9])?$" -}}

{{- /* 플랫폼 주입 값 (ApplicationSet helm.parameters, ADR 0008) */ -}}
{{- if not $g.tenant -}}{{- fail "global.tenant 가 비어 있습니다. 플랫폼 ApplicationSet 이 넣는 값입니다" -}}{{- end -}}
{{- if not (and (regexMatch $rfc1123 $g.tenant) (le (len $g.tenant) 42)) -}}{{- fail (printf "global.tenant 가 RFC 1123 라벨(42자 이하)이 아닙니다: %q" $g.tenant) -}}{{- end -}}
{{- if not $g.app -}}{{- fail "global.app 이 비어 있습니다. 플랫폼 ApplicationSet 이 넣는 값입니다" -}}{{- end -}}
{{- if not (and (regexMatch $rfc1123 $g.app) (le (len $g.app) 40)) -}}{{- fail (printf "global.app 이 RFC 1123 라벨(40자 이하)이 아닙니다: %q" $g.app) -}}{{- end -}}
{{- if not $g.clusterId -}}{{- fail "global.clusterId 가 비어 있습니다. 플랫폼 ApplicationSet 이 넣는 값입니다" -}}{{- end -}}
{{- if not (regexMatch $rfc1123 $g.clusterId) -}}{{- fail (printf "global.clusterId 가 RFC 1123 라벨이 아닙니다: %q" $g.clusterId) -}}{{- end -}}

{{- /* 이미지: digest 필수, 태그는 불변 태그만 (design.md §3.8, §4.4.1, ADR 0013) */ -}}
{{- if not $v.image.repository -}}{{- fail "image.repository 가 비어 있습니다. envs/<CLUSTER_ID>/values-image.yaml 을 확인하세요" -}}{{- end -}}
{{- if not $v.image.digest -}}{{- fail "image.digest 가 비어 있습니다. 배포 기준은 index digest 입니다 (design.md §3.8)" -}}{{- end -}}
{{- if not (regexMatch "^sha256:[a-f0-9]{64}$" $v.image.digest) -}}{{- fail (printf "image.digest 형식이 틀렸습니다 (sha256:<64자 16진수>): %q" $v.image.digest) -}}{{- end -}}
{{- with $v.image.tag -}}
{{- if not (regexMatch "^[a-z0-9][a-z0-9._-]{0,127}$" .) -}}{{- fail (printf "image.tag 형식이 틀렸습니다 (소문자, 숫자, . _ -, 128자 이하): %q" .) -}}{{- end -}}
{{- if has . (list "latest" "alpha" "beta" "prod" $g.clusterId) -}}{{- fail (printf "image.tag 에 이동 태그 %q 를 쓸 수 없습니다. 배포 태그(<env>-<branch>-<시각>)를 쓰세요 (ADR 0013)" .) -}}{{- end -}}
{{- end -}}

{{- /* 워크로드 */ -}}
{{- if not (has $v.workload.type (list "service" "worker" "cronjob")) -}}{{- fail (printf "workload.type 은 service, worker, cronjob 중 하나입니다: %q" $v.workload.type) -}}{{- end -}}
{{- if and (eq $v.workload.type "cronjob") (not $v.workload.cronjob.schedule) -}}{{- fail "workload.type 이 cronjob 이면 workload.cronjob.schedule 이 필요합니다" -}}{{- end -}}
{{- /* 점진 배포 (0.5.0, ADR 0035) */ -}}
{{- if and (has $v.workload.strategy (list "BlueGreen" "Canary")) (ne $v.workload.type "service") -}}{{- fail (printf "workload.strategy %s 는 workload.type 이 service 일 때만 쓸 수 있습니다 (현재 %s)" $v.workload.strategy $v.workload.type) -}}{{- end -}}
{{- if and $v.workload.progressive.detach (not (has $v.workload.strategy (list "BlueGreen" "Canary"))) -}}{{- fail "workload.progressive.detach 는 workload.strategy 가 BlueGreen·Canary 일 때만 씁니다 (점진 → 롤링 전환 1단계)" -}}{{- end -}}
{{- if and (eq $v.workload.strategy "BlueGreen") $v.route.enabled (not $g.appsDomain) -}}{{- fail "BlueGreen 미리보기 주소(<app>-preview.<tenant>.<appsDomain>)에 global.appsDomain 이 필요합니다" -}}{{- end -}}
{{- if and $v.route.enabled (ne $v.workload.type "service") -}}{{- fail (printf "route.enabled 는 workload.type 이 service 일 때만 쓸 수 있습니다 (현재 %s)" $v.workload.type) -}}{{- end -}}
{{- if and $v.route.enabled (not $v.route.hostnames) (not $g.appsDomain) -}}{{- fail "route.enabled 인데 route.hostnames 와 global.appsDomain 이 모두 비어 있습니다" -}}{{- end -}}
{{- if $v.autoscaling.enabled -}}
{{- if eq $v.workload.type "cronjob" -}}{{- fail "autoscaling 은 cronjob 에 쓸 수 없습니다" -}}{{- end -}}
{{- if gt (int $v.autoscaling.minReplicas) (int $v.autoscaling.maxReplicas) -}}{{- fail "autoscaling.minReplicas 가 maxReplicas 보다 큽니다" -}}{{- end -}}
{{- if not $v.resources.requests.cpu -}}{{- fail "autoscaling 을 켜면 resources.requests.cpu 가 필요합니다 (CPU 사용률 기준)" -}}{{- end -}}
{{- end -}}

{{- /* 기존 ConfigMap 마운트 (0.2.0): 쓰기 경로·다른 마운트와 겹치지 않게, 상위 경로 이동 없이 */ -}}
{{- range $v.config.existing -}}
{{- $p := trimSuffix "/" .mountPath -}}
{{- if or (contains ".." $p) (eq $p "") (eq $p "/") -}}{{- fail (printf "config.existing mountPath 가 올바르지 않습니다: %q" .mountPath) -}}{{- end -}}
{{- range $taken := list "/tmp" (trimSuffix "/" $v.config.mountPath) (trimSuffix "/" $v.secrets.mountPath) -}}
{{- if or (eq $p $taken) (hasPrefix (printf "%s/" $taken) $p) (hasPrefix (printf "%s/" $p) $taken) -}}{{- fail (printf "config.existing mountPath %q 가 %q 와 겹칩니다" $p $taken) -}}{{- end -}}
{{- end -}}
{{- end -}}

{{- /* projected 서비스 계정 토큰 (0.4.0): 다른 마운트·기본 서비스 계정 토큰 경로와 겹치지 않게, 상위 경로 이동 없이 */ -}}
{{- $tokenPaths := list -}}
{{- range $v.serviceAccount.projectedTokens -}}
{{- if not .audience -}}{{- fail "serviceAccount.projectedTokens 항목에는 audience 가 필요합니다" -}}{{- end -}}
{{- $p := trimSuffix "/" (.mountPath | default "") -}}
{{- if or (contains ".." $p) (eq $p "") (eq $p "/") -}}{{- fail (printf "serviceAccount.projectedTokens mountPath 가 올바르지 않습니다: %q" .mountPath) -}}{{- end -}}
{{- $taken := concat (list "/tmp" (trimSuffix "/" $v.config.mountPath) (trimSuffix "/" $v.secrets.mountPath) "/var/run/secrets/kubernetes.io") $tokenPaths -}}
{{- range $v.config.existing }}{{ $taken = append $taken (trimSuffix "/" .mountPath) }}{{ end -}}
{{- range $t := $taken -}}
{{- if or (eq $p $t) (hasPrefix (printf "%s/" $t) $p) (hasPrefix (printf "%s/" $p) $t) -}}{{- fail (printf "serviceAccount.projectedTokens mountPath %q 가 %q 와 겹칩니다" $p $t) -}}{{- end -}}
{{- end -}}
{{- $tokenPaths = append $tokenPaths $p -}}
{{- end -}}

{{- /* 포트: 비루트 컨테이너는 1024 미만 포트를 열 수 없다 */ -}}
{{- if lt (int $v.containerPort) 1024 -}}{{- fail (printf "containerPort 는 1024 이상이어야 합니다 (비루트 실행): %v" $v.containerPort) -}}{{- end -}}
{{- if eq (int $v.observability.metrics.port) (int $v.containerPort) -}}{{- fail "observability.metrics.port 가 containerPort 와 같습니다. 메트릭 포트를 분리하세요" -}}{{- end -}}

{{- /* 종료: preStop 대기가 유예 시간 안에 끝나야 SIGTERM 처리 시간이 남는다 */ -}}
{{- if ge (int $v.shutdown.preStopSleepSeconds) (int $v.shutdown.terminationGracePeriodSeconds) -}}{{- fail "shutdown.preStopSleepSeconds 는 terminationGracePeriodSeconds 보다 작아야 합니다" -}}{{- end -}}

{{- /* 예약 라벨과 환경변수 */ -}}
{{- range $k, $_ := $v.podLabels -}}
{{- if or (hasPrefix "telos.io/" $k) (hasPrefix "app.kubernetes.io/" $k) -}}{{- fail (printf "podLabels 에 플랫폼 예약 접두사(telos.io/, app.kubernetes.io/) 라벨 %q 를 쓸 수 없습니다" $k) -}}{{- end -}}
{{- end -}}
{{- $reserved := include "telos-app.reservedEnv" . | fromJsonArray -}}
{{- range $k, $_ := $v.env -}}
{{- if has $k $reserved -}}{{- fail (printf "env 의 %q 는 차트가 넣는 환경변수라 덮어쓸 수 없습니다" $k) -}}{{- end -}}
{{- end -}}

{{- /* 비밀값 참조 */ -}}
{{- range (concat $v.secrets.env $v.secrets.files) -}}
{{- if not (and .name .key) -}}{{- fail (printf "secrets.env, secrets.files 항목에는 name 과 key 가 필요합니다: %v" .) -}}{{- end -}}
{{- end -}}
{{- if eq $v.config.mountPath $v.secrets.mountPath -}}{{- fail "config.mountPath 와 secrets.mountPath 가 같습니다" -}}{{- end -}}
{{- if has "/tmp" (list $v.config.mountPath $v.secrets.mountPath) -}}{{- fail "/tmp 는 차트가 쓰는 경로라 config, secrets 의 mountPath 로 쓸 수 없습니다" -}}{{- end -}}
{{- end -}}
