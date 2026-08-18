# Agent Orchestration

## 어떤 에이전트가 실재하는가

**개인 에이전트는 `my-code-reviewer` 하나만 유지한다** (`~/.claude/agents/`).
나머지 역할은 회사 플러그인이 더 잘 채운다 — 중복 정의는 지웠다.
(아래 표의 플러그인명은 예시 — 자기 팀 플러그인으로 치환할 것.)

| 필요한 일 | 쓸 것 |
|---|---|
| 코드 리뷰 (스택별) | 회사 플러그인의 `code-reviewer-<stack>` |
| 보안 리뷰 | 회사 플러그인의 `security-reviewer` |
| 빌드·타입 오류 수습 | 회사 플러그인의 `*-build-resolver` |
| 완료 주장 검증 | 회사 플러그인의 `adversarial-verifier` |
| 복잡도 점검 | 회사 플러그인의 `simplify-reviewer` |
| 개인 규약 관점 리뷰 | `my-code-reviewer` (회사 가이드와 함께 적용) |
| 넓은 코드 탐색 | 내장 `Explore` |
| 구현 계획 | 계획 모드 + `plan-and-save` 스킬 |

**없는 이름을 쓰지 마라.** 예전 규약에 있던 `planner` `architect` `tdd-guide`
`code-reviewer` `e2e-runner` `refactor-cleaner` `doc-updater` 는 **실재하지 않는다**.
쓰기 전에 `~/.claude/agents/` 와 플러그인 목록에서 이름을 확인한다.

## 병렬 실행

서로 독립인 조사·리뷰는 한 메시지에서 동시에 띄운다. 의존 관계가 있으면 순차로.

## 위임 판단

- 파일 몇 개를 이미 아는 단일 수정 → 직접 한다 (위임이 더 비싸다)
- 여러 파일·여러 후보를 훑어야 함 → `Explore`
- 결과물의 정당성을 남에게 확인받아야 함 → 리뷰·검증 에이전트
