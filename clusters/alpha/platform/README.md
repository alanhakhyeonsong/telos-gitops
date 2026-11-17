# 대상 클러스터 애드온 (alpha)

이 디렉토리의 values 는 Argo CD 가 아니라 `telos-platform` 의 `make configure` (Ansible `target_platform_addons`)가 `helm upgrade --install` 로 적용한다.
대상 클러스터에서 Argo CD 는 앱 네임스페이스 권한만 가진다 (design.md §3.3.2 1안). 루트 Application 은 `clusters/mgmt/*` 만 모으므로 여기 파일은 동기화되지 않는다.

| 애드온 | 차트 (버전 고정) | 네임스페이스 |
|---|---|---|
| cert-manager | jetstack/cert-manager v1.21.3 | telos-cert-manager |
| gateway-crds | oci://docker.io/envoyproxy/gateway-crds-helm v1.10.0 | telos-envoy-gateway |
| envoy-gateway | oci://docker.io/envoyproxy/gateway-helm v1.10.0 | telos-envoy-gateway |
| gateway | telos-gitops `charts/telos-gateway` | telos-gateway |
| external-secrets | external-secrets/external-secrets 2.14.0 | telos-external-secrets (테넌트별 ClusterSecretStore `openbao-<tenant>`) |
| kyverno | kyverno/kyverno 3.9.2 (Kyverno v1.19.2) | telos-kyverno (테넌트별 ImageValidatingPolicy `telos-verify-<tenant>`, 이미지 출처 ValidatingAdmissionPolicy `telos-tenant-image-source`) |

Argo CD 가 관리하지 않으므로 드리프트를 볼 수 없다(design.md §6.4 "범위 밖"). 버전을 바꾸면 `make configure` 를 다시 돌린다.
