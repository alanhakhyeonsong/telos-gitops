# CLAUDE.md: telos-gitops 작업 규칙

Argo CD 가 읽는 배포 정의 저장소다. 여기에 커밋하고 push 한 내용이 그대로 클러스터 상태가 된다. 설계 원본은 `telos-platform/docs/design.md` 이고, 이 저장소의 구조와 규칙은 그 §3.4, §3.5, §3.14~§3.16 과 ADR 0004·0007·0008·0009 를 따른다.

## 1. 바꾸기 전에 알아야 할 것

- **main 에 push 하면 바로 반영된다.** 루트 Application `root-mgmt` 와 하위 Application 대부분이 자동 동기화(selfHeal)다. 클러스터에서 직접 고친 내용은 되돌려진다.
- Argo CD 는 원격 main 을 읽는다. 로컬에서 고치고 push 하지 않으면 반영되지 않고, `telos-platform` 의 `make bootstrap` 은 이 저장소가 원격과 다르면 멈춘다.
- 롤백은 `git revert` 로 한다. 이력 재작성(force push)은 하지 않는다.
- 이 저장소는 비공개다. Argo CD 는 읽기 전용 deploy key 로 읽는다. 쓰기 권한 키를 등록하지 않는다.

## 2. 구조

```text
telos-gitops/
├── bootstrap/root-mgmt.yaml   # 루트 Application. 부트스트랩(Ansible)이 한 번 적용
├── projects/                  # AppProject. Application 보다 먼저 (sync-wave -2)
├── tenants/<tenant>.yaml      # 테넌트 원본. 파일 하나 = 테넌트 하나 (ADR 0008). deploy.targetClusters 로 배포 대상(mgmt 는 platform 만)
├── schemas/                   # 테넌트 파일 스키마와 검사기 check-tenants.py (ADR 0032). PR CI·telos-platform make lint·포털 등록이 같은 규칙
├── iam/                       # 포털 인가 정책 원본 (charts/telos-portal-policy 가 포털 ConfigMap 으로 넣는다)
├── charts/
│   ├── telos-app/             # 표준 앱 차트 (모든 사용자 앱 공유, OCI 게시, ADR 0014)
│   ├── telos-build-namespace/ # 테넌트 빌드 네임스페이스와 Jenkins cloud·폴더 조각 (ApplicationSet 이 사용)
│   ├── telos-gateway/         # GatewayClass, Gateway, 인증서, 운영 도구 라우트, ops 앞단 SSO
│   ├── telos-tenant/          # AppProject tenant-<id>, 앱 ApplicationSet
│   └── telos-portal-policy/   # iam/ → 포털 ConfigMap (policy 는 ../../iam 심볼릭 링크, Argo CD 가 받아들인다)
└── clusters/
    ├── mgmt/<도구>/application.yaml   # 루트가 이 패턴만 모은다 (한 단계 깊이)
    │            values.yaml
    ├── mgmt/portal/           # Telos 포털 실행 바탕 (5-5 P7): 앱 네임스페이스, 정책 ConfigMap, 서명 검증 telos-verify-portal
    └── <CLUSTER_ID>/platform/ # 대상 클러스터 애드온
```

사용자 앱 values 는 테넌트 저장소 `telos-gitops-<tenant>/apps/<app>/` 에 있다 (ADR 0012). 이 저장소에 앱 디렉토리를 만들지 않는다. 포털도 같다(`telos-gitops-platform`).

**Management 에 배포하는 플랫폼 테넌트 앱(포털) 주의** (5-5 P7)
- 프로비저너는 Management 에 테넌트 오브젝트(ClusterSecretStore `openbao-<t>`, ESO 역할, 검증 정책, 리스너)와 앱 네임스페이스를 만들지 않는다. 플랫폼 도구의 `openbao-platform`·`eso-platform` 과 이름이 겹치기 때문이다. 포털 네임스페이스·스토어(`openbao-portal`)·서명 검증은 이 저장소(`clusters/mgmt/portal`, `clusters/mgmt/external-secrets`)에 둔다.
- mgmt Kyverno 는 프로필 CA 를 values 로 갖는다(Harbor 서명 조회 TLS). 검증 정책을 더하면 서명된 이미지 대조군부터 dry-run 으로 확인한다(평가 오류도 `failurePolicy: Fail` 이면 거부다).
- 프로필별 공개 값(프로필 CA 인증서, cosign 공개키)이 values 에 들어 있다. CA·서명 키를 다시 만들면 같이 바꾼다.

## 3. 규칙

**배포 정의**
- Helm 차트를 기본으로 한다(ADR 0004). 플랫폼 도구는 upstream 차트를 multi-source(차트 + `$values`)로 참조한다.
- 차트 버전은 정확한 값으로 고정한다. 범위 표기(`^`, `~`, `*`)를 쓰지 않는다.
- Bitnami 차트·이미지는 쓰지 않는다. 하위 차트로 끌려오지 않는지 `helm template` 결과의 이미지 목록으로 확인한다.
- Argo CD 자기 Application 과 AppProject Application 은 `prune: false` 다. 바꾸지 않는다.
- 큰 CRD 를 가진 차트는 `ServerSideApply=true` 를 쓴다.

**경계**
- `default` AppProject 를 쓰지 않는다. 모든 Application 은 `projects/` 의 프로젝트를 가리킨다.
- AppProject 의 `sourceRepos`, `destinations`, `clusterResourceWhitelist` 는 필요한 만큼만 연다. 새 도구를 넣으면 목적지 네임스페이스를 명시적으로 추가한다.
- 네임스페이스 규칙(ADR 0008): 플랫폼 도구 `telos-<도구>`, 테넌트 영역 `telos-<역할>-<tenant>`, 사용자 앱 `app-<tenant>-<app>`. 네임스페이스에 `telos.io/tenant`, `telos.io/purpose` 라벨을 단다.
- 테넌트 추가는 `tenants/<id>.yaml` 파일 하나로 시작한다. 테넌트 ID 는 RFC 1123 라벨이고 바꾸지 않는다. Jenkins cloud·폴더는 `telos-build-namespace` 차트가 JCasC 조각(`jenkins-casc-<id>`)으로 만들고, 레지스트리·저장소 키·대상 클러스터 테넌트 오브젝트·앱 Job 은 프로비저너(`telos-platform` 의 `make provision`)가 만든다. Jenkins values 에 테넌트 cloud·앱 Job 을 손으로 넣지 않는다.
- 도구 이름이 아니라 역할(capability)로 연결한다(ADR 0009). 빌드 네임스페이스에서 역할 서비스로 가는 경로는 `telos.io/capability` 라벨로 연다.
- `charts/telos-app` 을 고치면 `Chart.yaml` 버전을 올린다(semver, values 호환이 깨지면 major). `ci/` 픽스처 전부 `helm lint`·`helm template` 이 통과하고 `ci/invalid/` 는 모두 실패해야 한다.

**비밀값**
- Secret 값을 넣지 않는다. ExternalSecret 참조만 둔다. 초기 비밀값은 `telos-platform` 부트스트랩이 클러스터에 직접 만든다.
- 도구 내부 설정(Harbor 프로젝트, robot, Keycloak client 등)은 여기서 하지 않는다(ADR 0007). Ansible 기반 설정과 Telos 프로비저너가 맡는다.

## 4. Jenkins JCasC·Job DSL 을 고칠 때

- JCasC 는 설정 안의 `${...}` 를 변수 치환한다. Job 스크립트에 `${` 를 쓰지 않는다 (문자열 연결, `cut` 등으로 대신).
- Groovy `'''` 문자열 안에서 셸 명령을 `'...'` 로 감쌀 때, 닫는 `'` 와 `'''` 사이에 공백을 둔다. `''''` 는 문자열을 일찍 닫아 컴파일 오류가 난다.
- 플러그인은 `이름:버전` 으로 고정한다.

## 5. push 전 확인

```bash
cd ../telos-platform && source profiles/local/env.sh
# 바꾼 차트를 values 와 함께 렌더링해 본다
helm template <릴리스> <차트> --version <버전> -n <네임스페이스> -f ../telos-gitops/<경로>/values.yaml > /dev/null
helm template t ../telos-gitops/charts/telos-build-namespace --set tenant=<id> > /dev/null
# push 뒤 동기화 상태와 단계 검증
kubectl --context telos-local-mgmt -n telos-argocd get applications
make verify-stage2
```

- 동기화를 바로 보고 싶으면 `kubectl --context telos-local-mgmt -n telos-argocd annotate application <이름> argocd.argoproj.io/refresh=hard --overwrite` 를 쓴다.

## 6. 문서와 Git

- 한국어로 쓴다. YAML 주석에 이 파일을 왜 이렇게 두었는지(설계서 절, ADR 번호)를 남긴다.
- 본문과 주석에 em-dash 를 쓰지 않는다.
- 커밋과 push 는 사용자가 요청할 때만 한다. 커밋 전에 `git config --show-origin user.email` 로 작성자를 확인하고, 회사 메일이면 커밋하지 않는다.
- 커밋 메시지는 한국어, `<type>(<범위>): <요약>` 형식이다 (예: `feat(mgmt): ...`, `fix(jenkins): ...`).
