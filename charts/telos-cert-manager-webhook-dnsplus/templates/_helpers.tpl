{{- define "dnsplus.fullname" -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "dnsplus.selectorLabels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "dnsplus.labels" -}}
{{ include "dnsplus.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{- end -}}

{{- define "dnsplus.servingCertName" -}}
{{ include "dnsplus.fullname" . }}-webhook-tls
{{- end -}}

{{- define "dnsplus.caName" -}}
{{ include "dnsplus.fullname" . }}-ca
{{- end -}}

{{- /* 이미지는 digest 로만 참조한다 */ -}}
{{- define "dnsplus.image" -}}
{{- $d := required "image.digest 가 필요합니다 (sha256:<64자리 hex>)" .Values.image.digest -}}
{{- if not (regexMatch "^sha256:[a-f0-9]{64}$" $d) -}}
{{- fail (printf "image.digest 형식이 올바르지 않습니다: %s" $d) -}}
{{- end -}}
{{ .Values.image.repository }}@{{ $d }}
{{- end -}}

{{- define "dnsplus.groupName" -}}
{{- if ne .Values.groupName "acme.telos.io" -}}
{{- fail "groupName 은 acme.telos.io 여야 합니다 (솔버 코드가 이 값만 받는다)" -}}
{{- end -}}
{{ .Values.groupName }}
{{- end -}}
