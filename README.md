# telos-gitops

Argo CD가 읽는 배포 정의 저장소. 설계는 [`../telos-platform/docs/design.md` §3.4, §3.5](../telos-platform/docs/design.md) 참고.

## 구조

```text
telos-gitops/
├── bootstrap/                 # app-of-apps 루트 Application
├── projects/                  # AppProject (Application 보다 먼저 적용)
└── clusters/
    ├── mgmt/                  # Management 플랫폼 앱 (Argo CD, Jenkins 등)
    └── alpha/
        ├── platform/          # Alpha 애드온 (AppProject platform-alpha)
        └── apps/
            └── <app>/
                ├── kustomization.yaml
                └── image.yaml # CI 봇이 고치는 유일한 파일
```

## 규칙

- `default` AppProject를 쓰지 않는다. 모든 Application은 `projects/` 의 프로젝트를 가리킨다.
- AppProject는 Application보다 먼저 적용되어야 한다.
- CI 봇은 `clusters/alpha/apps/*/image.yaml` 만 고친다. Beta·Prod 경로는 PR로만 바뀐다.
- Secret 값을 넣지 않는다. ExternalSecret 참조만 둔다.
- 롤백은 `git revert` 로 한다. 클러스터에 직접 적용한 변경은 selfHeal이 되돌린다.

## 상태

4단계 전까지 디렉토리 구조만 있다. 원격(GitHub) 연결은 4단계 직전에 한다.
