# telos-gitops

Argo CD가 읽는 배포 정의 저장소. 설계는 [`../telos-platform/docs/design.md` §3.4, §3.5](../telos-platform/docs/design.md) 참고.

## 구조

```text
telos-gitops/
├── bootstrap/                 # app-of-apps 루트 Application
├── projects/                  # AppProject (Application 보다 먼저 적용)
├── iam/                       # Telos 정책과 바인딩 (설계서 §3.13.4). 비밀값 없음
├── tenants/                   # 테넌트 원본 (ADR 0008). 파일 하나 = 테넌트 하나
├── charts/
│   ├── telos-app/             # Telos 표준 앱 차트 (사용자 앱 공용)
│   └── telos-build-namespace/ # 테넌트 빌드 네임스페이스 (ApplicationSet 이 사용)
└── clusters/
    ├── mgmt/                  # Management 플랫폼 앱 (Argo CD, Jenkins 등)
    │   └── <tool>/
    │       ├── application.yaml   # upstream 차트 + 고정 버전
    │       └── values.yaml
    └── alpha/
        ├── platform/          # Alpha 애드온 (AppProject platform-alpha)
        └── apps/
            └── <app>/
                ├── values.yaml        # 사람이 고치는 앱 설정
                └── values-image.yaml  # CI 봇이 고치는 유일한 파일
```

## 규칙

- `default` AppProject를 쓰지 않는다. 모든 Application은 `projects/` 의 프로젝트를 가리킨다.
- AppProject는 Application보다 먼저 적용되어야 한다.
- 배포 정의는 Helm 차트를 기본으로 한다 ([ADR 0004](../telos-platform/docs/adr/0004-helm-as-default-packaging.md)). 차트 버전은 정확한 값으로 고정한다.
- CI 봇은 `clusters/alpha/apps/*/values-image.yaml` 만 고친다. Beta·Prod 경로는 PR로만 바뀐다.
- `charts/` 변경은 모든 앱에 영향을 주므로 플랫폼 운영자 승인을 받는다.
- `iam/` 의 정책·바인딩은 PR로만 바꾼다. 포털의 구성원 관리 화면도 PR을 만든다 ([ADR 0005](../telos-platform/docs/adr/0005-single-credential-central-policy-iam.md)).
- Secret 값을 넣지 않는다. ExternalSecret 참조만 둔다.
- 롤백은 `git revert` 로 한다. 클러스터에 직접 적용한 변경은 selfHeal이 되돌린다.

## 상태

4단계 전까지 디렉토리 구조만 있다. 원격(GitHub) 연결은 4단계 직전에 한다.
