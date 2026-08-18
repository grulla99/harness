---
name: quality-gate
description: 자동 품질 검사(Stop hook)에서 실패가 발생했을 때 어떻게 대응할지, 셀프 체크 리마인더에 어떻게 응답할지 안내
---

# Quality Gate — 자동 품질 검사 운영 (목차)

> Stop 훅의 quality-gate.sh 가 stderr로 오류를 던지면, AI는 즉시 이 매뉴얼을 따라 수정한다.

## 어떻게 작동하나
1. 편집할 때마다 `change-recorder.sh` 가 `<cwd>/.harness/changed_files.log` 에 파일 경로 누적
2. AI가 종료 시도(Stop) 시 `quality-gate.sh` 발동
3. 변경된 파일에 대해 언어별 검사 (gofmt/go vet, tsc --noEmit, ruff/py_compile)
4. 오류 1개 이상 → `exit 2` + stderr 로 에러 목록 → AI가 본 매뉴얼 따라 수정

## 즉시 따라야 할 절차
1. stderr 의 에러를 **모두** 읽는다 (절대 첫 줄만 보고 끝내지 않는다)
2. 챕터 `chapters/01-error-routing.md` 를 Read 해서 어느 에이전트/접근을 쓸지 결정
3. 수정 후 다시 Stop. 자동 재검사 통과해야 진짜 종료
4. 5건 이상이면 → `my-build-error-resolver` 에이전트 위임

## 셀프 체크 리마인더 응답
Stop 시 출력되는 4-항 셀프체크 (오류처리/보안/테스트/체크리스트)는 **반드시 mental check**:
- 챕터 `chapters/02-self-check.md` 의 항목별 가이드 참조
- 누락이 있다면 사용자에게 보고 후 수정

## 챕터 인덱스
| 챕터 | 언제 | 내용 |
|------|------|------|
| `chapters/01-error-routing.md` | quality-gate 실패 시 | 에러 종류별 대응 매트릭스 |
| `chapters/02-self-check.md` | 셀프체크 리마인더 응답 시 | 4-항목 점검 가이드 |

## 절대 규칙
- Stop 훅이 막은 종료는 **회피하지 마라**. `--no-verify` 같은 우회 금지.
- 검사가 false positive 라고 의심되면 사용자에게 보고하고 의사결정 받기.
