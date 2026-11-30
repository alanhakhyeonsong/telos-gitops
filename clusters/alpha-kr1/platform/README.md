# 대상 클러스터 애드온 (alpha-kr1, nhncloud 프로필)

이 디렉토리의 values 는 Argo CD 가 아니라 `telos-platform` 의 `make configure` (Ansible `target_platform_addons`)가 `helm upgrade --install` 로 적용한다.
대상 클러스터에서 Argo CD 는 앱 네임스페이스 권한만 가진다 (design.md §3.3.2 1안). 루트 Application 은 Management 디렉토리만 모으므로 여기 파일은 동기화되지 않는다.
로컬 `clusters/alpha/platform` 과 차트·버전이 같고, 프로필 값(도메인, NHN LB, 발급자)만 다르다.

| 애드온 | 차트 (버전 고정) | 네임스페이스 |
|---|---|---|
| cert-manager | jetstack/cert-manager v1.21.3 | telos-cert-manager (발급자 없음, N6 D5 로 설치만 유지) |
| gateway-crds | oci://docker.io/envoyproxy/gateway-crds-helm v1.10.0 | telos-envoy-gateway |
| envoy-gateway | oci://docker.io/envoyproxy/gateway-helm v1.10.0 | telos-envoy-gateway |
| gateway | telos-gitops `charts/telos-gateway` (0.4.0 이상) | telos-gateway (GatewayClass, EnvoyProxy `gatewayclass`, ClientTrafficPolicy `public-proxy-protocol`) |
| external-secrets | external-secrets/external-secrets 2.14.0 | telos-external-secrets (테넌트별 ClusterSecretStore `openbao-<tenant>`, 인증서용 `openbao-gateway`) |
| kyverno | kyverno/kyverno 3.9.2 (Kyverno v1.19.2) | telos-kyverno (테넌트별 ImageValidatingPolicy `telos-verify-<tenant>`, 이미지 출처 ValidatingAdmissionPolicy `telos-tenant-image-source`) |
| argo-rollouts | argo/argo-rollouts 2.43.12 (Argo Rollouts v1.10.2) + Gateway API 플러그인 v0.18.0 (sha256 고정) | telos-argo-rollouts (역할 `progressive-delivery`, ADR 0035. 클러스터 범위, 대시보드 끔) |

- Gateway `public` 과 테넌트 리스너는 프로비저너가 만든다. 리스너 인증서 Secret `public-<tenant>-tls` 는 프로비저너가 만든 ExternalSecret 이 OpenBao `kv/clusters/alpha-kr1/tls/public-<tenant>` 에서 가져온다. 원본은 mgmt-kr1 의 Certificate·PushSecret(telos-tenant 차트 `tenantTls`)이다 (N6 계약 D2).
- NHN LB 설정(FIP, LB 이름, PROXY 프로토콜)은 GatewayClass `parametersRef` 의 EnvoyProxy `gatewayclass` 에 있다 (D4).
- 노드 1대(2 vCPU, 4 GB)다. 요청량은 작게 두었고 nodeSelector 를 두지 않는다.

Argo CD 가 관리하지 않으므로 드리프트를 볼 수 없다(design.md §6.4 "범위 밖"). 버전을 바꾸면 `make configure` 를 다시 돌린다.
