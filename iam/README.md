# iam: 포털 인가 정책 원본

포털 평가기가 읽는 역할·제한 정책·바인딩이다 (design.md §3.13.4·§3.13.5, 5-5). 바꾸는 방법은 PR 하나뿐이다. Argo CD 가 이 디렉토리를 포털 네임스페이스 ConfigMap `telos-portal-policy` 로 넣는다(`charts/telos-portal-policy`, Application `portal`). 키는 하위 디렉토리를 접두사로 붙인 평평한 이름(`roles__viewer.yaml`)이고, 포털은 kind 로 나눠 읽는다. 파일을 더해도 차트를 고치지 않는다. 포털의 구성원 화면은 바인딩을 읽어 보여 준다(변경 PR 기능은 아직 없다). 포털은 30초마다 다시 읽고, 규칙에 어긋나면 이전 정책을 유지한다.

| 디렉토리 | kind | 규칙 |
|---|---|---|
| `roles/` | `Role` | 계층 역할 `viewer` ⊂ `developer` ⊂ `release-manager` ⊂ `team-admin` (`inherits`), `platform-operator` 는 계층 밖. **Deny 를 두지 않는다** (상위 역할로 물려 올라가 상위 권한을 막는다) |
| `policies/` | `Policy` | 팀이 바인딩에 따로 거는 제한 정책. Deny 를 쓸 수 있다 |
| `bindings/` | `PolicyBinding` | 파일 하나가 팀 하나(`tenant`). 그 팀 리소스에만 적용되고, 사용자가 Keycloak 팀 그룹 `tenant-<팀>` 에 속해야 적용된다. `tenant` 가 없는 `platform.yaml` 은 운영자 바인딩이다 |

- 리소스 이름 TRN: `trn:telos:<논리 환경>:<팀>:<종류>/<이름>`. 논리 환경은 `mgmt`, `alpha`, `beta`, `prod` 와 `*` 만 쓴다. 클러스터 ID(`alpha-kr1` 등)를 쓰지 않는다 (ADR 0031). 종류는 `app`, `iam`, `console`, `platform`(팀 자리는 `*`).
- 액션 `제품:동사`. `*:Read` 는 동사가 `Read` 인 것만 맞는다(`runtime:ReadLogs` 는 아니다).
- 조건 `condition` 은 CEL 이다. 변수 `principal.{username, teams, groups}`, `resource.{cluster, team, type, name}`, `action.{product, verb}`, 결과는 bool.
- 판정: 다른 팀 리소스는 404, 일치하는 Deny 가 있으면 403, Allow 가 있으면 허용, 둘 다 없으면 403. 조건 평가 오류는 Allow 는 무시하고 Deny 는 적용한다.
- 지금 바인딩의 사용자(`prove-*`, `sample-dev`)는 로컬 프로필 시험 사용자다 (telos-platform `profiles/local/test-users.yaml`).
