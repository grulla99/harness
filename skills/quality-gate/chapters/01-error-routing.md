# Chapter 01 — 에러 라우팅 매트릭스

quality-gate.sh 가 던진 stderr 를 종류별로 분류하고 대응한다.

## Go 계열

| 태그 | 의미 | 대응 |
|------|------|------|
| `[gofmt]` | 포맷 미적용 | `gofmt -w <file>` 실행 후 재검사 |
| `[go vet]` | 정적 분석 실패 | 메시지의 라인:컬럼 → 직접 수정 |

`go vet` 메시지 패턴:
- `composite literal uses unkeyed fields` → 구조체 필드 명시
- `unreachable code` → 죽은 코드 제거
- `Printf format` → 포맷 지정자 정정

## TypeScript 계열

| 태그 | 의미 | 대응 |
|------|------|------|
| `[tsc]` | 타입 검사 실패 | 첫 5개 에러부터 차례대로 수정 |

빈출 코드:
- `TS2304` 정의되지 않은 식별자 → import 누락 가능성
- `TS2322` 타입 불일치 → 단언(`as`) 대신 시그니처 수정
- `TS18047` null 가능성 → 옵셔널 체이닝 또는 가드 추가

## Python 계열

| 태그 | 의미 | 대응 |
|------|------|------|
| `[ruff]` | 린트 실패 | `ruff check --fix <file>` 자동수정 후 잔여건 처리 |
| `[py_compile]` | 구문 오류 | 라인 번호 추적해 수정 |

## 위임 기준 (5건 이상)
오류 그룹이 5건 이상이거나 한 에이전트로 끝낼 자신이 없을 때:
```
Agent(subagent_type="my-build-error-resolver",
      description="quality-gate 실패 일괄 수정",
      prompt="<stderr 원문 + 변경 파일 목록 + 작업 컨텍스트>")
```
