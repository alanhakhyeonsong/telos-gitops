#!/usr/bin/env python3
"""테넌트 원본 검사 (ADR 0008, ADR 0032). 클러스터·네트워크에 접속하지 않는다.

검사 항목
  1. tenants/*.yaml 이 schemas/tenant.schema.json 을 만족한다
  2. id 가 파일 이름과 같다
  3. gitopsRepo 가 있으면 저장소 이름이 telos-gitops-<id> 다
  4. 어떤 테넌트 ID 도 다른 테넌트 ID + '-' 로 시작하지 않는다 (ADR 0008 갱신 2026-11-27, app-<tenant>-<app> 네임스페이스 겹침)
  5. 스키마 자체 시험: schemas/tests/valid/*.yaml 은 통과, schemas/tests/invalid/*.yaml 은 실패해야 한다

쓰는 곳: 이 저장소 CI(.github/workflows/tenants.yml), telos-platform `make lint`. 포털 팀 등록도 같은 규칙을 쓴다.
의존: PyYAML, jsonschema. 결과는 'PASS n, FAIL m' 으로 끝나고 실패가 있으면 1 로 끝난다.
"""
import glob
import json
import os
import re
import sys

import yaml
from jsonschema import Draft202012Validator

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SCHEMA = os.path.join(ROOT, "schemas", "tenant.schema.json")
REPO_NAME = re.compile(r"/([^/]+)\.git$")

passed, failed = 0, 0


def check(ok, msg):
    global passed, failed
    if ok:
        passed += 1
        print(f"PASS {msg}")
    else:
        failed += 1
        print(f"FAIL {msg}")


def load(path):
    with open(path, encoding="utf-8") as fh:
        return yaml.safe_load(fh)


def schema_errors(validator, doc):
    return sorted(f"{'/'.join(str(p) for p in e.absolute_path) or '(루트)'}: {e.message}" for e in validator.iter_errors(doc))


def file_errors(path, doc):
    """스키마로 표현할 수 없는 파일 단위 규칙"""
    errs = []
    if not isinstance(doc, dict):
        return errs
    tid = doc.get("id")
    stem = os.path.basename(path)[: -len(".yaml")]
    if tid != stem:
        errs.append(f"id '{tid}' 가 파일 이름 '{stem}' 과 다르다")
    repo = doc.get("gitopsRepo")
    if isinstance(repo, str) and isinstance(tid, str):
        m = REPO_NAME.search(repo)
        if not m or m.group(1) != f"telos-gitops-{tid}":
            errs.append(f"gitopsRepo 저장소 이름이 telos-gitops-{tid} 가 아니다")
    return errs


def prefix_conflicts(ids):
    """(앞, 뒤) 쌍: 뒤 ID 가 앞 ID + '-' 로 시작한다"""
    return [(a, b) for a in ids for b in ids if a != b and b.startswith(a + "-")]


def self_test(validator):
    check(prefix_conflicts(["team", "team-sample"]) == [("team", "team-sample")], "자체 시험: team 과 team-sample 은 접두 충돌이다")
    check(prefix_conflicts(["team-sample", "team-prove", "platform"]) == [], "자체 시험: team-sample, team-prove, platform 은 충돌이 없다")
    check(prefix_conflicts(["teamsample", "team"]) == [], "자체 시험: '-' 없이 이어지는 이름은 충돌이 아니다")
    valid = sorted(glob.glob(os.path.join(ROOT, "schemas", "tests", "valid", "*.yaml")))
    invalid = sorted(glob.glob(os.path.join(ROOT, "schemas", "tests", "invalid", "*.yaml")))
    check(bool(valid) and bool(invalid), f"스키마 픽스처가 있다 (통과 {len(valid)}, 실패 {len(invalid)})")
    for f in valid:
        errs = schema_errors(validator, load(f)) + file_errors(f, load(f))
        check(not errs, f"픽스처 통과: {os.path.relpath(f, ROOT)}" + (f" ({errs})" if errs else ""))
    for f in invalid:
        errs = schema_errors(validator, load(f)) + file_errors(f, load(f))
        check(bool(errs), f"픽스처 거부: {os.path.relpath(f, ROOT)}" + (f" ({errs[0]})" if errs else " (통과해 버렸다)"))


def main():
    with open(SCHEMA, encoding="utf-8") as fh:
        schema = json.load(fh)
    Draft202012Validator.check_schema(schema)
    validator = Draft202012Validator(schema)
    self_test(validator)

    files = sorted(glob.glob(os.path.join(ROOT, "tenants", "*.yaml")))
    check(bool(files), f"테넌트 파일이 있다 ({len(files)}개)")
    ids = []
    for f in files:
        doc = load(f)
        name = os.path.relpath(f, ROOT)
        errs = schema_errors(validator, doc) + file_errors(f, doc)
        check(not errs, f"{name}" + (": " + "; ".join(errs) if errs else ": 스키마·파일 규칙 통과"))
        if isinstance(doc, dict) and isinstance(doc.get("id"), str):
            ids.append(doc["id"])
    found = prefix_conflicts(ids)
    for a, b in found:
        check(False, f"테넌트 {b} 는 테넌트 {a} + '-' 로 시작한다 (app-{a}-... 네임스페이스가 겹친다)")
    if not found:
        check(True, "테넌트 ID 가 서로 다른 ID + '-' 로 시작하지 않는다")
    print(f"PASS {passed}, FAIL {failed}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
