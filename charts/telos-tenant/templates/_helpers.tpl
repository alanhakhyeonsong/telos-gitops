{{- /*
이 프로필이 아는 배포 대상 클러스터 (N6 계약 D1). tenants/<t>.yaml 의 targetClusters 에는 두 프로필 id 가 함께 있다
(예: [alpha, alpha-kr1]). knownClusters 에 있는 것만 남기고, 남은 것이 없으면 오류다. 결과는 JSON 목록이다
*/}}
{{- define "telos-tenant.targetClusters" -}}
{{- $out := list }}
{{- range .Values.targetClusters }}
{{- if has . $.Values.knownClusters }}
{{- $out = append $out . }}
{{- end }}
{{- end }}
{{- if not $out }}
{{- fail (printf "테넌트 %s: targetClusters %v 중 이 프로필이 아는 클러스터(knownClusters %v)가 없습니다" .Values.tenant .Values.targetClusters .Values.knownClusters) }}
{{- end }}
{{- toJson $out }}
{{- end }}

{{- /*
CI 배포 환경: 이 프로필이 아는 배포 대상의 첫 항목 (프로비저너 telos-build-sources DEPLOY_ENV 와 같은 규칙).
앱 Application 라벨 telos.io/deploy-env 로 포털에 알린다(포털은 카탈로그를 직접 읽지 않는다, 계획 portal-observe-mgmt-delivery A1)
*/}}
{{- define "telos-tenant.ciCluster" -}}
{{- include "telos-tenant.targetClusters" . | fromJsonArray | first }}
{{- end }}
