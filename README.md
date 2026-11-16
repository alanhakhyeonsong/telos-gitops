# telos-gitops

Argo CD 가 읽는 **플랫폼** 배포 정의 저장소. 사용자 앱의 배포 값은 테넌트 저장소 `telos-gitops-<tenant>` 에 있다 ([ADR 0012](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/adr/0012-tenant-gitops-repositories-and-pipeline-standard.md)). 설계는 [`telos-platform` docs/design.md §3.4, §3.5](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/design.md) 참고.

## 구조

```text
telos-gitops/
├── bootstrap/                 # app-of-apps 루트 Application
├── projects/                  # AppProject (Application 보다 먼저 적용)
├── iam/                       # Telos 정책과 바인딩 (설계서 §3.13.4). 비밀값 없음
├── tenants/                   # 테넌트 원본 (ADR 0008). 파일 하나 = 테넌트 하나
├── charts/
│   ├── telos-app/             # 표준 앱 차트. 모든 사용자 앱이 공유 (OCI 로 게시, ADR 0014)
│   ├── telos-build-namespace/ # 테넌트 빌드 네임스페이스 (ApplicationSet 이 사용)
│   └── telos-gateway/         # GatewayClass, Gateway, 인증서, 운영 도구 라우트
└── clusters/
    ├── mgmt/<tool>/           # Management 플랫폼 앱 (Argo CD, Jenkins, Harbor 등)
    │   ├── application.yaml   # upstream 차트 + 고정 버전
    │   └── values.yaml
    └── <CLUSTER_ID>/platform/ # 대상 클러스터 애드온 (4단계부터)
```

사용자 앱은 이 저장소가 아니라 테넌트 저장소에 둔다.

```text
telos-gitops-<tenant>/
└── apps/<app>/
    ├── app.yaml                       # 표준 앱 차트 버전, autoDeploy, 소유자
    ├── values.yaml                    # 앱 설정 (사람)
    └── envs/<CLUSTER_ID>/
        ├── values.yaml                # 환경별 설정 (사람)
        └── values-image.yaml          # 태그·digest·추적 정보 (게시·승격 단계만)
```

## 규칙

- `default` AppProject 를 쓰지 않는다. 모든 Application 은 `projects/` 의 프로젝트를 가리킨다.
- AppProject 는 Application 보다 먼저 적용되어야 한다.
- 배포 정의는 Helm 차트를 기본으로 한다 ([ADR 0004](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/adr/0004-helm-as-default-packaging.md)). 차트 버전은 정확한 값으로 고정한다.
- 이미지 태그와 digest 규칙은 [ADR 0013](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/adr/0013-image-tag-policy.md), 표준 앱 차트 계약은 [ADR 0014](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/adr/0014-standard-app-chart-contract.md) 와 [`charts/telos-app/README.md`](charts/telos-app/README.md).
- `charts/` 변경은 모든 앱에 영향을 주므로 플랫폼 운영자 승인을 받는다. `telos-app` 은 semver 로 게시하고, 앱이 버전을 올려 채택한다.
- `iam/` 의 정책·바인딩은 PR 로만 바꾼다. 포털의 구성원 관리 화면도 PR 을 만든다 ([ADR 0005](https://github.com/alanhakhyeonsong/telos-platform/blob/main/docs/adr/0005-single-credential-central-policy-iam.md)).
- Secret 값을 넣지 않는다. ExternalSecret 참조만 둔다.
- 롤백은 `git revert` 로 한다. 클러스터에 직접 적용한 변경은 selfHeal 이 되돌린다.

## 상태

Management 플랫폼 도구(1~3단계)가 이 저장소로 운영된다. 사용자 앱 배포(테넌트 저장소, ApplicationSet, 대상 클러스터 등록)는 4단계에서 추가한다.
