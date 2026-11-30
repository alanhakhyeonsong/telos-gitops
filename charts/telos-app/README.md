# telos-app: Telos 표준 앱 차트

## 목적

모든 사용자 앱이 같은 차트 하나로 배포되게 한다. 앱 개발자는 values 만 쓰고, 보안 기본값(restricted PSS), 이미지 참조 방식(digest), 추적 정보, 관측성 환경변수, 무중단 종료는 차트가 고정한다. 근거는 `telos-platform/docs/design.md` §3.5, §3.8, §4.4, §4.4.1 과 ADR 0004, 0008, 0010, 0011, 0012, 0013 이다.

## 워크로드 종류 (`workload.type`)

| 값 | 만드는 리소스 | 비고 |
|---|---|---|
| `service` (기본) | Deployment(점진 배포면 Rollout), Service, ServiceAccount, (선택) HTTPRoute·`<app>-canary` Service, HPA, PDB, PodMonitor | HTTP 요청을 받는 앱 |
| `worker` | Deployment, ServiceAccount, (선택) HPA, PDB, PodMonitor | Service 없음. 큐 소비자 등. 프로브는 기본으로 켜져 있고 항목별로 끈다 |
| `cronjob` | CronJob, ServiceAccount | `workload.cronjob.schedule` 필수. `concurrencyPolicy: Forbid` 기본. 프로브, preStop, HPA, PDB 없음 |

일회성 Job, Helm 훅(마이그레이션 등)은 이 차트 범위 밖이다.

## 배포 전략 (`workload.strategy`, 0.5.0)

| 값 | 만드는 리소스 | 비고 |
|---|---|---|
| `RollingUpdate` (기본) | Deployment (maxSurge 25%, maxUnavailable 0) | |
| `Recreate` | Deployment | 이전 Pod 를 모두 내린 뒤 새로 띄운다 |
| `Canary` | Rollout, Service `<app>`(stable)·`<app>-canary` | `service` 만. `route.enabled` 면 Gateway API 플러그인이 HTTPRoute weight 로 나누고, 아니면 Pod 수로 나눈다 |
| `BlueGreen` | Rollout, Service `<app>`(active)·`<app>-preview`, 미리보기 HTTPRoute `<app>-preview.<tenant>.<appsDomain>` | `service` 만. 전환 동안 Pod 가 두 배다 |

`route.enabled` 인 `service` 는 전략과 무관하게 (detach 포함) `<app>-canary` Service 와 운영 HTTPRoute 를 늘 같은 모양으로 만든다 (0.6.0). HTTPRoute backendRef 는 `<app>` weight 100, `<app>-canary` weight 0 두 개다. 카나리에서만 Rollouts 가 weight 를 바꾸고, 그 밖에는 `<app>-canary` 가 트래픽을 받지 않는다.

- 이유: 0.5.0 은 롤링 → 카나리 전환 때 HTTPRoute 에 canary backendRef 를 더했다. Argo CD 가 이전 리비전의 차트 렌더링 캐시로 비교한 결과를 재사용하면 `ApplyOutOfSyncOnly` 동기화가 HTTPRoute 를 건너뛰고, Rollout 은 backendRef 를 찾지 못해 Healthy 가 되지 못해 동기화가 멈췄다 (telos-platform ADR 0035 실측 14·16). 0.6.0 은 전환 때 HTTPRoute 가 바뀌지 않아 이 의존이 없다.
- `<app>-canary` selector 는 `<app>` 과 같은 stable selector 다. 카나리일 때만 Rollouts 가 `rollouts-pod-template-hash` 를 더한다. 카나리 → 롤링 뒤 그 해시가 남으면(Argo CD 클라이언트측 apply 는 Git·last-applied 에 없는 키를 지우지 않는다) 엔드포인트가 없지만 weight 0 이라 영향이 없다.
- 0.5.0 → 0.6.0 으로 올리면 롤링·블루그린 앱은 `<app>-canary` Service 가 생기고 HTTPRoute 에 backendRef 가 하나 늘며 `<app>` weight 가 1 → 100 이 된다 (비율은 같다). 카나리 앱은 바뀌는 것이 없다.

- 세부 값은 `workload.progressive` 다. `preset`(카나리 단계: `standard` 20%·50%, `fast` 50%), `manualGate`(true 면 정지마다 포털 진행·전환을 기다린다, false 면 카나리 2분 뒤 자동·블루그린 자동 전환), `detach`(점진 → 롤링 전환 1단계, 포털이 쓴다).
- 보통 사람이 아니라 Telos 포털이 테넌트 저장소 `apps/<app>/values-strategy.yaml` 에 쓴다. 진행·전환·중단도 포털에서 한다 (telos-platform ADR 0035, design.md §4.5).
- 롤링 → 점진은 값 하나로 바꾼다. 점진 → 롤링은 `detach: true` 를 먼저 거쳐야 한다(한 번에 바꾸면 Rollouts 가 Service selector 에 넣은 해시가 남아 약 2초 끊긴다).
- HTTPRoute 는 API 서버 기본값(`parentRefs` group·kind, `backendRefs` group·kind·weight)을 모두 적는다. 테넌트 ApplicationSet 은 이 차트 0.5.0 이상 앱에만 HTTPRoute weight 를 비교에서 빼고 OutOfSync 리소스만 적용한다. 점진 배포를 쓰는 앱은 0.6.0 이상을 쓴다.

ConfigMap 과 ExternalSecret 은 `config.*`, `secrets.*` 에 값이 있을 때만 만든다. `config.existing`(0.2.0)은 같은 네임스페이스에 이미 있는 ConfigMap 을 읽기 전용으로 붙인다(차트 밖에서 만든 설정, 예: 포털 인가 정책). 마운트 경로는 `/tmp`·`config.mountPath`·`secrets.mountPath` 와 겹칠 수 없다. `serviceAccount.projectedTokens`(0.4.0)는 audience 를 정한 서비스 계정 토큰을 `<mountPath>/token` 에 넣는다(kubelet 이 회전, 기본 600초). API 서버 토큰(`serviceAccount.automountToken`)과 따로 켜며, 클러스터 워크로드의 OpenBao JWT 로그인(audience `openbao`, design.md §2.3)이나 서비스 사이 호출 인증에 쓴다. 마운트 경로는 위 경로들, `config.existing`, 기본 서비스 계정 경로(`/var/run/secrets/kubernetes.io`), 다른 항목과 겹칠 수 없다. PDB 는 유효 복제 수(HPA 를 쓰면 `minReplicas`)가 2 이상일 때만 만든다.

## values 계층

뒤에 오는 것이 앞의 값을 덮어쓴다.

| 순서 | 위치 | 쓰는 주체 | 담는 값 |
|---|---|---|---|
| 1 | 차트 기본값 (`values.yaml`) | 플랫폼 운영자 (차트 게시) | 모든 키의 기본값 |
| 2 | 테넌트 저장소 `apps/<app>/values.yaml` | 앱 개발자 (PR) | 환경 공통 앱 설정 |
| 3 | `apps/<app>/envs/<CLUSTER_ID>/values.yaml` | 앱 개발자 (PR) | 환경별 차이 (복제 수, 자원, 호스트 등) |
| 4 | `apps/<app>/envs/<CLUSTER_ID>/values-image.yaml` | 게시·승격 단계 (CI 봇) 만 | `image.*`, `trace.*` |
| 5 | `global.*` | 플랫폼 ApplicationSet `helm.parameters` | `tenant`, `app`, `clusterId`, `appsDomain`, `otlpEndpoint` |

```mermaid
flowchart LR
    D["차트 기본값"] --> A["apps/app/values.yaml"]
    A --> E["envs/CLUSTER_ID/values.yaml"]
    E --> I["envs/CLUSTER_ID/values-image.yaml"]
    I --> G["global.* (ApplicationSet)"]
    G --> R["렌더링 결과"]
```

- `global.*` 은 플랫폼이 넣는 값이다. 테넌트 values 에 써도 ApplicationSet 값이 이긴다.
- `values-image.yaml` 은 CI 봇이 고치는 유일한 파일이다 (design.md §3.5). 사람이 이 파일에 다른 키를 넣지 않는다.

### CI 가 바꿀 수 있는 값

| 키 | 설명 |
|---|---|
| `image.repository` | 레지스트리 저장소 |
| `image.tag` | 배포 태그 `<env>-<branch>-<YYYYMMDDHHmmss>` (권장). 빌드 태그 `<branch>-<YYYYMMDDHHmmss>-<sha7>` 도 허용 |
| `image.digest` | index digest `sha256:<64자>` (필수) |
| `trace.sourceSha`, `trace.buildTag`, `trace.buildId` | 추적 정보 |

렌더링되는 이미지 참조는 태그가 있으면 `<repository>:<tag>@<digest>`, 없으면 `<repository>@<digest>` 다. 컨테이너 런타임은 digest 를 따른다. `latest` 와 환경 이름만 있는 이동 태그(`alpha`, `beta`, `prod`)는 거부한다 (ADR 0013).

추적 정보는 Pod annotation `telos.io/source-sha`, `telos.io/build-tag`, `telos.io/build-id`, `telos.io/image-digest` 로 남고, OTel `service.version` 은 `trace.sourceSha` (없으면 태그) 다.

## 차트가 고정하는 것

- Pod 보안: `runAsNonRoot`, `seccompProfile: RuntimeDefault`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`. 앱이 고를 수 있는 것은 `security.readOnlyRootFilesystem` 하나다. `/tmp` 는 크기 제한이 있는 emptyDir 이다.
- `imagePullSecrets` 는 플랫폼이 배포하는 `telos-registry-pull` 하나다 (ADR 0011).
- 종료: `lifecycle.preStop.sleep` (쿠버네티스 네이티브, 1.32 GA) 후 SIGTERM. 이미지에 `sleep` 바이너리가 없어도 된다.
- 환경변수: `TZ`, `LOG_FORMAT`, `TELOS_TENANT`, `TELOS_APP`, `TELOS_CLUSTER_ID`, `K8S_POD_NAME`, `K8S_NODE_NAME`, `OTEL_*`. 사용자 `env` 로 덮어쓸 수 없다.
- 라벨: `app.kubernetes.io/*`, `telos.io/tenant`, `telos.io/app`. 셀렉터는 `app.kubernetes.io/name`, `app.kubernetes.io/instance` 두 개로 고정한다. `podLabels` 에 `telos.io/`, `app.kubernetes.io/` 접두사를 쓸 수 없다.

## 차트에 일부러 넣지 않은 것

| 항목 | 맡는 곳 |
|---|---|
| Namespace, ResourceQuota, LimitRange, NetworkPolicy, RoleBinding | 플랫폼 (테넌트 AppProject 가 금지, design.md §3.5) |
| imagePullSecret, SecretStore | 플랫폼 프로비저너, ESO (ADR 0011) |
| Gateway, 인증서 | 플랫폼 `telos-gateway` 차트 (ADR 0010) |
| PVC, StorageClass | 상태 저장 앱은 표준 차트 대상이 아니다 |
| 임의 사이드카, initContainers, extraObjects | 보안 기본값과 리뷰 범위를 지키기 위해 받지 않는다 |
| 평문 Secret | Git 에 비밀값을 두지 않는다. `secrets.*` 로 ExternalSecret 참조만 쓴다 |

## 버전 정책

- SemVer 를 따른다. values 키를 지우거나 의미를 바꾸면 major, 키 추가는 minor, 수정은 patch 다.
- 차트는 OCI `oci://<registry>/telos-charts/telos-app` 에 게시한다 (design.md §3.5).
- 앱은 `app.yaml` 에 정확한 버전을 고정한다. 범위 표기(`^`, `~`, `*`)를 쓰지 않는다. 차트를 바꿔도 앱이 버전을 올리기 전까지 영향이 없다.

## 테넌트 저장소 예시

```text
telos-gitops-<tenant>/
└── apps/<app>/
    ├── app.yaml
    ├── values.yaml
    └── envs/<CLUSTER_ID>/
        ├── values.yaml
        └── values-image.yaml
```

`app.yaml` (형식은 [제안], 포털·ApplicationSet 구현 때 확정):

```yaml
chart:
  name: telos-app
  version: 0.1.0        # 정확한 버전
autoDeploy: true        # true 면 CI 게시 단계가 alpha 에 바로 커밋 (design.md §4.4)
owners:
  - team-sample/developers
```

`apps/sample-app/values.yaml`:

```yaml
workload:
  type: service
env:
  SPRING_PROFILES_ACTIVE: default
route:
  enabled: true
secrets:
  env:
    - { name: DB_PASSWORD, key: team-sample/sample-app/db, property: password }
```

`apps/sample-app/envs/alpha/values-image.yaml` (게시·승격 단계만 쓴다, ADR 0013):

```yaml
image:
  repository: harbor.telos.internal/team-sample/sample-app
  tag: alpha-main-20261116143547
  digest: sha256:<index digest>
trace:
  sourceSha: <40자 SHA>
  buildTag: main-20261116143012-4ddd7f4
  buildId: <CI 빌드 ID>
```

## 검증

```bash
cd ../telos-platform && source profiles/local/env.sh && cd ../telos-gitops
for f in charts/telos-app/ci/*.yaml; do
  helm lint charts/telos-app -f "$f"
  helm template t charts/telos-app -n app-team-sample-sample-app -f "$f" > /dev/null
done
# 아래는 모두 실패해야 한다
for f in charts/telos-app/ci/invalid/*.yaml; do
  helm template t charts/telos-app -f "$f" > /dev/null 2>&1 && echo "통과하면 안 됨: $f"
done
```
