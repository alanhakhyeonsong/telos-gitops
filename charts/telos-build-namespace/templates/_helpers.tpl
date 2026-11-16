{{- define "build.namespace" -}}
{{- if not (regexMatch "^[a-z0-9]([-a-z0-9]{0,40}[a-z0-9])?$" .Values.tenant) -}}
{{- fail (printf "tenant 값이 RFC 1123 라벨이 아닙니다: %q" .Values.tenant) -}}
{{- end -}}
telos-build-{{ .Values.tenant }}
{{- end -}}

{{- define "build.labels" -}}
telos.io/tenant: {{ .Values.tenant }}
telos.io/purpose: build
app.kubernetes.io/managed-by: telos
{{- end -}}
