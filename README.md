# telos-gitops

Telos 의 **플랫폼 배포 정의** 저장소다. Management 클러스터의 Argo CD 가 이 저장소의 `main` 을 읽어 플랫폼 도구를 설치하고, 테넌트와 사용자 앱 배포 경로(AppProject, ApplicationSet)를 만든다.

> Telos 는 개인 기술 검증을 위한 멀티 클러스터 GitOps 배포 플랫폼이다. 설계 원본과 결정 기록은 [`telos-platform`](https://github.com/alanhakhyeonsong/telos-platform) 에 있다 ([설계서 §3.4, §3.5](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/design.md)).

사용자 앱의 배포 값은 이 저장소가 아니라 테넌트별 저장소 `telos-gitops-<tenant>` 에 둔다 ([ADR 0012](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/adr/0012-tenant-gitops-repositories-and-pipeline-standard.md)). 플랫폼 자신의 앱(Telos 포털)도 테넌트 `platform` 의 저장소 `telos-gitops-platform` 에 두고 같은 경로로 배포한다.

```mermaid
flowchart LR
    Root["bootstrap 루트 Application"] --> Mgmt["clusters/(mgmt 클러스터 ID)"]
    Mgmt --> Tools["플랫폼 도구 Application"]
    Mgmt --> TG["tenant-gitops"]
    Tenants["tenants/*.yaml"] --> TG
    TG -->|"charts/telos-tenant"| AS["테넌트 AppProject·ApplicationSet"]
    AS -->|"읽기"| TRepo["telos-gitops-(tenant)"]
    AS -->|"charts/telos-app"| Target["대상 클러스터 앱 네임스페이스"]
```

## 구조

```text
telos-gitops/
├── bootstrap/                  # 루트 Application (app-of-apps). Management 클러스터마다 하나
│   ├── root-mgmt-kr1.yaml      #   nhncloud 프로필 → clusters/mgmt-kr1
│   └── root-mgmt.yaml          #   로컬 프로필 → clusters/mgmt
├── projects/                   # 플랫폼 AppProject (Application 보다 먼저 적용)
├── iam/                        # Telos 정책과 바인딩 (설계서 §3.13.4). 비밀값 없음. 포털이 ConfigMap 으로 읽는다
├── tenants/                    # 테넌트 원본 (ADR 0008). 파일 하나 = 테넌트 하나. deploy.targetClusters 로 배포 대상을 고른다
├── schemas/                    # 테넌트 파일 스키마와 검사기 check-tenants.py (ADR 0032)
├── charts/
│   ├── telos-app/              # 표준 앱 차트. 모든 사용자 앱이 공유한다 (OCI 게시, ADR 0014)
│   ├── telos-tenant/           # 테넌트 AppProject tenant-<id> 와 앱 ApplicationSet
│   ├── telos-build-namespace/  # 테넌트 빌드 네임스페이스와 Jenkins cloud·폴더 조각
│   ├── telos-gateway/          # GatewayClass, Gateway, 인증서, 운영 도구 라우트와 ops 앞단 SSO
│   ├── telos-portal-policy/    # iam/ 을 포털 네임스페이스 ConfigMap 으로 만든다
│   └── telos-cert-manager-webhook-dnsplus/  # DNS Plus DNS-01 솔버 배포 (ADR 0025)
└── clusters/<CLUSTER_ID>/
    ├── <tool>/                 # Management: 도구 하나 = application.yaml(upstream 차트, 고정 버전) + values.yaml
    ├── portal/                 # Management: 포털 실행 바탕 (앱 네임스페이스, 정책 ConfigMap, 서명 검증)
    └── platform/               # 대상 클러스터: 애드온 values. Argo CD 가 아니라 telos-platform 의 make configure 가 적용한다
```

| 클러스터 ID | 프로필 | 역할 |
|---|---|---|
| `mgmt-kr1` | nhncloud (NHN Cloud NKS) | Management. 도구 외에 관측 스택(Prometheus, Loki, Tempo, Grafana, Alloy)과 DNS-01 솔버가 있다 |
| `alpha-kr1` | nhncloud | 대상 클러스터 애드온 ([`clusters/alpha-kr1/platform/README.md`](clusters/alpha-kr1/platform/README.md)) |
| `mgmt`, `alpha` | 로컬 (k3d) | 로컬 프로필. 2026-11-25 부터 진행하지 않는다 |

## 테넌트 저장소 구조

```text
telos-gitops-<tenant>/
└── apps/<app>/
    ├── app.yaml                # 표준 앱 차트 버전, autoDeploy, 소유자, 소스 저장소·Jenkinsfile 경로
    ├── values.yaml             # 앱 설정 (사람)
    └── envs/<CLUSTER_ID>/
        ├── values.yaml         # 환경별 설정 (사람)
        └── values-image.yaml   # 태그·digest·추적 정보 (CI 게시·승격 단계만)
```

## 규칙

- `default` AppProject 를 쓰지 않는다. 모든 Application 은 `projects/` 의 프로젝트를 가리키고, AppProject 가 먼저 적용되어야 한다.
- 배포 정의는 Helm 차트가 기본이고 차트 버전은 정확한 값으로 고정한다 ([ADR 0004](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/adr/0004-helm-as-default-packaging.md)).
- 이미지 태그와 digest 는 [ADR 0013](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/adr/0013-image-tag-policy.md), 표준 앱 차트 계약은 [ADR 0014](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/adr/0014-standard-app-chart-contract.md) 와 [`charts/telos-app/README.md`](charts/telos-app/README.md) 를 따른다.
- `charts/` 변경은 모든 앱에 영향을 주므로 플랫폼 운영자 승인을 받는다. `telos-app` 은 semver 로 게시하고, 앱이 버전을 올려 채택한다.
- `iam/` 의 정책·바인딩은 PR 로만 바꾼다. 포털의 구성원 관리 화면도 PR 을 만든다 ([ADR 0005](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/adr/0005-single-credential-central-policy-iam.md)).
- Secret 값을 넣지 않는다. ExternalSecret 참조만 둔다.
- 롤백은 `git revert` 로 한다. 클러스터에 직접 적용한 변경은 selfHeal 이 되돌린다.

## 상태

Management 플랫폼 도구, 사용자 앱 배포 경로(테넌트 저장소, ApplicationSet, 대상 클러스터 등록), 프로비저너가 만드는 팀·앱 단위 설정, Telos 포털(`clusters/<mgmt>/portal` + `telos-gitops-platform`)이 이 저장소로 운영된다. Argo CD 는 Management 자기 클러스터(in-cluster)를 클러스터 ID 이름(`mgmt-kr1`, 로컬 `mgmt`)으로도 등록해 플랫폼 테넌트 앱의 destination 으로 쓴다.

## 라이선스

[Apache License 2.0](LICENSE). Copyright 2026 HakHyeon Song.
