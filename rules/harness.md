# Personal Harness System — 사용 규약

> **Ouroboros + 개인 보강 add-on**. 본 레포(`grulla99/harness`)는 Ouroboros 가 안 다루는 영역을 책임진다.
> 회사 식별자(사내 플러그인명·트래커 ID 등)는 공개본에서 placeholder 로 일반화돼 있다 —
> 자기 환경에 맞게 치환해서 쓸 것.

## 책임 분담
| Ouroboros (외부) | 본 add-on |
|---|---|
| `ooo interview` — Wonder→Ontology | 자동 매뉴얼 추천 (UserPromptSubmit hook) |
| `ooo seed` — Ambiguity ≤ 0.2 검증 | 작업기억 3-doc (`.harness/<slug>/`) |
| `ooo evaluate` — 3-stage Multi-Model | 품질 게이트 (Stop hook, lint/typecheck) |
| `ooo evolve` — 30-gen 진화 수렴 | 셀프체크 리마인더 |
| PAL Router / EventStore / lineage | Claude Code subagents (my-*) |
| 9 페르소나 (`ooo unstuck`) | 한국어 규약, 회사 plugin 호환 |

## 1. 자동 매뉴얼 (Auto Manual)
- 훅: `~/.claude/hooks/manual-suggester.sh` (UserPromptSubmit)
- 키워드/의도/CWD/확장자 기반으로 관련 SKILL.md 추천
- 큰 작업 키워드 → `ouroboros-handoff` + `plan-and-save` + "ooo interview 사용" 안내
- 스킬·규약 위치: **`~/Code/harness/{skills,rules}/` 가 원본**, `~/.claude/` 로 symlink
  (install.sh 가 `skills/*/` 와 `rules/*.md` 를 순회해 자동 연결 — 목록 하드코딩 없음).
  ⚠️ `~/.claude/skills/` 나 `~/.claude/rules/` 에 **직접 파일을 만들면 버전관리 밖**이라 재설치 때 사라진다 —
  외부에서 받은 스킬도 레포에 넣고 링크할 것.
  2026-08-10 실측: `rules/` 9개 중 harness.md 만 링크였고 나머지 8개가 레포 밖에 방치돼 있었다
  (그중 5개는 쓰지도 않는 규약 잔해). 전부 레포로 회수하고 죽은 것은 삭제.

| 스킬 | 용도 |
|---|---|
| `plan-and-save` | 큰 작업 3-doc 작업기억 |
| `quality-gate` | Stop 훅 실패 대응 |
| `frontend-work` / `backend-work` | 스택별 개인 체크리스트 |
| `ouroboros-handoff` | ooo Seed → plan-and-save 핸드오프 |
| `pr-understand` | **PR 생성 후 이해 3단계** (설명서/퀴즈/놀이터) — §3-ter |
| `card` | 교훈·요청 즉시 박제 (`notes/` + 외부 보드 ①) · 이해 질문 Q&A 박제 (외부 보드 ②) — §3-quater |
| `work-journal` | `/일지` — 하루치 세션 → 업무일지 (외부 보드 ③) |
| `debug-helm` | **조타수 모드** — 버그를 사용자가 조타, AI 는 손만 (복구 훈련, 옵트인) |

## 2. 작업 기억 (Working Memory)
- 스킬: `plan-and-save`
- 큰 작업은 항상 3-step 절차:
  1. (모호하면 먼저 `ooo interview` → Seed 만들고 `ouroboros-handoff` 로 변환)
  2. 계획 수립 / 검토 / `.harness/<slug>/{plan,context,checklist}.md` 저장
  3. 새 대화에서 plan.md 부터 Read → step 1 부터
- 한 번에 1–2 step. 끝낼 때마다 `checklist.md` 갱신
- "알아서 해" 는 즉시 1단계로 (또는 `ooo interview` 로)

## 3. 자동 품질 검사 (Auto Quality Gate)
- 훅: `change-recorder.sh` (PostToolUse: Edit/Write/MultiEdit) + `quality-gate.sh` (Stop)
- 동작:
  1. 편집 시 → `<cwd>/.harness/changed_files.log` 에 경로 누적
  2. Stop 시 → 변경 파일에 대해 gofmt+go vet / tsc / ruff 검사
  3. 오류 → exit 2 + stderr → AI가 즉시 수정해야 종료 가능
  4. 5건↑ → 빌드 수습 전문 에이전트(사내 플러그인의 build-resolver 류)에 위임
- 셀프체크 리마인더 (`completion-reminder.sh`): 오류처리/보안/테스트/체크리스트 4항 점검

## 3-bis. 파괴적 테스트 차단 (PreToolUse 가드)
- 훅: `dangerous-test-guard.sh` (PreToolUse: Bash) — **차단형**(exit 2)
- 배경: 2026-08-03, 와일드카드 테스트 실행(`go test ./services/<svc>/...`) 한 번으로 **공유 DEV DB 의
  핵심 테이블 206행이 하드 삭제**됐다. 테스트 패키지의 `TestMain` 이 테스트 실행 **전에** 무조건
  전체 정리 함수를 호출하고, 그 안에 WHERE 없는 DELETE 다수 + 접두사 삭제(`code LIKE 'X%'`)가
  있었다. 대상 DB 는 서비스 `.env` 의 `MODE` 가 결정 — 값 하나 차이로 로컬이 아니라 **공유 DB** 였다.
- 같은 구조가 다른 서비스의 tests 패키지에도 있고 **레포 쪽 가드가 없다**.
- 차단 대상: `go test` + 와일드카드 패키지(`./...` 류) 또는 파괴적 정리를 가진 tests 패키지 직접 지정
  (대상 패턴은 훅 상단 변수로 자기 레포에 맞게 설정)
- 통과: 패키지를 명시한 DB-free 테스트 (usecases, controllers, constants 등)
- 우회: 사용자 승인 + 사전 행수 스냅샷 후 `ALLOW_DESTRUCTIVE_TESTS=1` 을 명령에 붙인다
- ⚠️ 이 훅은 **AI 쪽 방어**다. 사람·CI 까지 막으려면 레포에 `TestMain` 가드
  (MODE 가 로컬 테스트가 아니거나 DB 호스트가 localhost 아니면 `log.Fatal`)를 넣어야 한다 — 미해결 과제.

## 3-ter. PR 이해 3단계 (인지 부채 방어)

**작업의 끝은 PR 생성이 아니라 사용자가 그 변경을 이해한 시점이다.**
AI 가 한 번에 수만 줄을 바꾸는 지금, 한 줄씩 읽는 방식은 성립하지 않는다.
그렇다고 안 읽으면 **인지 부채**(내 코드인데 내가 모름)가 쌓인다.
코드가 *맞는지* 확인하는 일은 AI 가 점점 잘하므로, 사용자가 챙길 것은 **이해**다 —
검수를 위해서가 아니라 **계속 내 손으로 만들기 위해서**. 구조를 알아야 다음 아이디어가 나온다.

- 훅: `pr-understand.sh` — PostToolUse(Bash) + Stop
- 발동: `gh pr create` 의 **응답에 PR URL 이 찍히면**(= 성공) 3단계를 주입.
  종료코드가 아니라 URL 로 판정한다 — gh 는 실패해도 0 을 반환하는 경로가 있다
- 스킬: `pr-understand` (챕터 3개) · 슬래시 명령: **`/이해`**, **`/놀이터`** (`commands/`)
- ⚠️ 설명을 대화창에 쏟고 퀴즈만 HTML 로 내지 마라 — **읽던 자리와 푸는 자리가 갈린다**
- **구조 섹션은 필수, 그리고 그림으로.** 다이어그램 최소 1개(보통 2개), ASCII 금지,
  그림마다 `👀 보실 곳:` 캡션. 계층·파일관계·강조는 **CSS**, 상태전이·시퀀스·ER 은 **mermaid**.
  mermaid 는 `bin/mmd2svg.sh` 로 **미리 SVG 를 구워 인라인**한다 — CDN 을 쓰면 오프라인에서
  그림만 사라지고, mermaid.js 인라인은 페이지마다 +3.5MB 다 (실측 대안: SVG 2장 ~28KB, JS 없음)

| 단계 | 규칙 |
|---|---|
| ①+② (`/이해`) | **한 HTML 페이지.** 전제 용어 → 구조 → 한 줄 요약 → 핵심 직관 → **코드(맨 마지막, 실행 순서)** → 그 아래 퀴즈(객관식+주관식). 다 맞히기 전엔 정답 비공개 |
| ③ 놀이터 (`/놀이터`) | 오답 **2개 이상이면 필수**. 별도 HTML 한 파일, 레포 밖, 서비스 코드 불변. 단독 호출 가능 |

**산출물은 `~/Documents/이해/` 에 남긴다** (`YYYY-MM-DD-<slug>-이해.html` / `-놀이터.html`).
`/tmp` 는 재부팅이면 사라지는데, 간격 반복으로 3일 뒤 다시 열어야 하는 물건이다 —
같은 사람이 남에게 보내는 회신 문서는 `~/Documents` 에 수십 개 영구 보관하고 있었으니 취급이 어긋나 있었다.

### 트랙 — 무거운 0% 보다 가벼운 100% (2026-08-18)

⚠️ 실측: **회사 PR 4건이 전부 `quiz`/`scored` 에서 멈췄고 `done` 은 개인 레포 2건뿐이었다.**
멈춘 지점이 `explainer` 가 아니라는 게 진단이다 — **차단은 작동했고, 분량이 완주를 막았다.**

> **200줄 미만 AND 5파일 미만 AND 위험영역 아님 → `light`**, 그 외 `full`.
> 위험영역 = 인증/권한 · 데이터 이관 · 과금 · 외부연동 (작아도 `full`).

- `light` = **예측 관문 + 구조 그림 1장 + 결함 찾기 1문항.** 전제용어·요약·직관·§코드는 생략
- **예측 관문은 경량에서도 빼지 않는다** — 두 줄 타이핑이고, *읽기 전 실력*을 남기는 유일한 축이다
- **경량이라고 차단이 느슨해지지 않는다.** 가볍게 만든 이유가 *끝내기* 위해서다
- 트랙은 훅이 아니라 **`/이해` 를 도는 AI 가 diff 를 재서** 정한다.
  훅에서 `gh` 를 부르면 느려지고 오프라인·인증 실패 경로가 생긴다

### 상태 파일은 6필드 — `printf` 로 직접 쓰지 마라

`<stage>\t<pr_url>\t<opened_at>\t<blocks>\t<track>\t<score>` (`score` = 맞은수/전체).
갱신은 **`bin/pu-state.sh` 하나로만** 한다. 옛 3필드 템플릿을 따라 쓰면 track·score 가
잘려 나가고, 모니터링 쪽 성장 지표가 조용히 빈다. 구버전(3·4필드) 파일은 빈 필드를
`full`/`-` 로 흡수해 그대로 읽힌다.

- ①→② 는 한 턴에 이어서. ② 낸 뒤에는 **턴을 끝내고 사용자 답변을 기다린다**
- **③ 은 단독 호출 가능** — ①② 를 거칠 필요도, 대상이 PR 일 필요도 없다.
  "이해가 안 돼 / 모르겠어 / 헷갈려" 를 `manual-suggester.sh` (5)번 규칙이 잡아
  `놀이터 만들어줘` 를 안내한다. 이해가 막히는 순간은 PR 직후가 아니라 아무 때나 오고,
  그때 스킬 이름을 기억하고 있을 리 없으므로 훅이 먼저 꺼내 준다
- **차단 기준은 "막힌 것을 AI 가 혼자 풀 수 있는가"** 다. 단계마다 다르게 다룬다:
  - `explainer` → 설명서·퀴즈 생성은 **사용자 입력이 필요 없다** → Stop 에서 **1회 차단(exit 2)**
  - `quiz` → 사용자가 답해야 한다. 차단하면 "턴이 끝나야 답을 받는데 답을 못 받아
    턴을 못 끝내는" **영구 교착** → 넛지만(exit 0)
  - `scored` → 넛지만
- 차단은 **PR 당 1회뿐**(상태 4번째 필드에 누적). AI 가 끝내 수행 못 해도 세션이 잠기면 안 된다
- **퀴즈 3문항 이상에는 결함 찾기 1문항** — 실코드 vs 동작이 달라지는 변형을 가려낸다.
  "왜 이렇게 했나"(판단의 소비)만으로는 판별력이 안 자란다. 결함은 검증 가능해야 하고
  (출제 시점에 "이 입력이면 깨진다" 명시), 정오답이 기록돼 효과 측정 축이 된다
- 복구 능력 훈련은 `debug-helm`(조타수 모드) — 버그 시 사용자가 "조타" 라고 하면
  가설·다음 증거를 사용자가 정하고 AI 는 실행·날것 보고만. 탈출구("그냥 고쳐")·타임박스 필수
- ⚠️ 2026-08-11 실측: **주입만으로는 안 지켜졌다.** 다른 세션이 PR 2건을 만들고
  훅 주입을 받고도 **링크만 보고한 채 턴을 끝냈다**(상태 파일이 `explainer` 로 방치됨).
  주입은 권고여서 무시 가능했다 — 그래서 무시하면 안 되는 단계만 골라 차단으로 올렸다
- 상태: `<cwd>/.harness/pr-understand.state` — 형식은 위 "상태 파일은 6필드" 절 참조
  (`explainer`→`quiz`→`scored`→`done`)

## 3-quater. 이해 질문은 그 자리에서 박제한다

**답하고 끝내면 그 이해는 그 턴에서 휘발된다.** §3-ter 가 PR 단위의 인지 부채를 막는다면
이 절은 **질문 단위**를 막는다 — 이해는 PR 직후가 아니라 아무 때나 필요해지기 때문이다.

⚠️ 2026-08-18 실측: `notes/` 최신 카드가 **8/12 에서 멈춰 있었다.** 질문이 없어서가 아니라,
답을 듣고 난 뒤 `/card <내용>` 을 **다시 타이핑하는 비용**이 박제를 막았다. 규약이 있어도
비용이 남아 있으면 안 한다 — 그래서 **비용을 내가 먼저 치른다.**

- 이해 질문에 답한 턴에는 **답변 끝에 카드 초고까지 만들어 붙이고** "이대로 저장할까요?"
  **한 번만** 묻는다. 사용자가 `/card` 를 다시 칠 필요가 없어야 한다
- **승인 없이 저장하지 않는다** — `card` 스킬의 검토 단계(D3)를 대체하는 게 아니라,
  검토에 올릴 초고를 미리 채워 두는 것이다. 게이트(D2.5) 미달 초고를 내밀지 마라
- 분류: 이해 질문 → **Q&A형**(외부 보드 ②) / 교훈·재발방지 → **FE·PR형**(로컬 notes + 외부 보드 ①)
- 발동 신호는 `manual-suggester.sh` (5-ter) 가 잡는다. 새 훅을 만들지 않았다 —
  훅이 늘수록 어느 훅이 무엇을 하는지 추적이 안 된다

## 4. 전문 에이전트 (Claude Code subagents)
- 위치: `~/.claude/agents/` (= 본 레포 `agents/`)
- **`my-code-reviewer` 하나만 둔다.** 개인 규약(변수명·soft delete·커밋 형식 등) 관점의
  리뷰가 회사 가이드에 없어서 남긴다. 표준 보고서 형식 강제: 발견 / 수정(권고) / 근거 / 후속.
- 나머지 역할은 **회사 플러그인이 채운다** — 계획·보안·빌드수습·적대검증·단순화 모두
  사내 플러그인에 더 잘 관리되는 정의가 있다.
  2026-08 정리: `my-{planner,security-reviewer,build-error-resolver,adversarial-verifier,
  contrarian,simplifier,researcher}` 삭제 — **30일간 호출 0회**였고 회사 것과 중복이었다.
- 중복 정의를 남겨두면 어느 쪽을 써야 할지 매번 고르게 되고, 회사 가이드 갱신이
  개인 사본에 반영되지 않아 옛 기준으로 리뷰하게 된다.
- Ouroboros 의 9 에이전트와는 직교 (Ouroboros 는 자체 ooo 명령 안에서, my-* 는 Task tool subagent로)

## 5. Ouroboros 통합 포인트
- 모호 큰 작업: `ooo interview` → `ooo seed` → `ouroboros-handoff` 스킬 → 본 add-on 의 plan-and-save
- 진화 루프: 작업 도중 결정 변경 시 `ooo evolve` 로 재수렴 → context.md 결정 변경 로그 갱신
- 세션 재시작: Ouroboros lineage id 를 context.md References 에 기록
- Ouroboros 미설치 시 add-on 만으로도 동작 (수동 plan 작성 모드)

## 6. 외부 작업 로그 (Notion 등)
- 외부 워크스페이스의 3개 보드에 카드(=DB row)로 누적. **보드 ID 는 레포가 아니라
  비공개 메모(auto-memory)에 둔다** — 레포 공개 시 유출 경로가 되기 때문.
  - **① FE·PR 카드보드** — 요청 / PR 리뷰 지적 / 수정·개선. 본문 `상황 / 원인 / 해결(개선) / 실제 코드·예시`.
  - **② 코드이해 Q&A** — line-by-line 이해 질문+답변. 본문 `질문 / 상황(맥락) / 답변 / 실제 코드·예시`.
  - **③ 업무일지** — 하루 1장. 본문은 작업별 `작업명 / Situation / Goal·Gap / Issue / Next Step`.
    목적은 결과 나열이 아니라 **왜 그렇게 판단했는지**를 남겨 이력서·면접(STAR) 재료로 쓰는 것.
- **트리거**:
  - ① 은 **`/card` 와 병행** — 로컬(`~/Code/harness/notes/`)에 카드 저장할 때 **① 보드에도 같이** row 생성.
  - ② 는 **제안형** (2026-08-18 변경, 구 규약은 "명령형·자동기록 ❌") — 이해 질문에 답한 턴에는
    AI 가 답변 끝에 Q&A 카드 **초고까지 만들어 붙이고** "이대로 저장할까요?" 를 **한 번만** 묻는다.
    **승인해야 기록한다 — 승인 없는 자동 기록은 여전히 ❌.** 바꾼 이유는 §3-quater.
  - ③ 은 **명령형 `/일지`** — 하루 마무리 때. 스킬 `work-journal` 이 재료 추출 → 초안 → **사용자 검토** → 기록.
    검토 없이 올리지 않는다(초안 품질이 그대로 박제되므로).
- 카드 본문은 **가독성 최우선** (toggle/heading/code block), 한 카드 = 한 이슈/한 질문.
- 보강: `notion-log-reminder.sh` (Stop hook) 가 매 턴 끝 넛지만 함 (비차단).

## 7. 이슈 트래커 PR 연동 (Linear 등)
- **정책**: PR open → 자동 `In Review`. **merge 돼도 자동 Done 금지** (Done 은 사용자가 QA/배포 후
  수동). → **closing magic word(`Closes`/`Fixes`/`Resolves`) 사용 여부는 팀 정책으로 확정하고 따른다.**
- PR 만들 때:
  1. 브랜치명에 이슈 ID 포함 — 트래커가 주는 `gitBranchName` 사용 권장 (자동 매칭 1차 수단).
  2. PR 본문·제목에 이슈 ID 를 가시적으로 표기.
- 어떤 이슈인지 불확실하면 추측 금지 — 후보를 제시하고 사용자 확인.
- 팀/보드 ID 등 식별자는 비공개 메모에 둔다.

## 8. Whiskers — 하네스 가시화 모니터
- 레포: `grulla99/whiskers` (`~/whiskers`). kitty 분할 패널에 뜨는 읽기 전용 TUI. `cmd+m` 토글.
- **이 하네스가 실제로 도는지 눈으로 확인하는 창**이다:
  적용 중인 규약 파일 · 메모리 인덱스 · `.harness/<slug>/checklist.md` 진행률 ·
  서브에이전트(모델·토큰·시간) · **훅 차단 내역** · 세션 목록 · 컨텍스트 사용률 게이지.
- 세션↔탭 연결은 훅 `whiskers/hooks/session-tag.sh` 가 `kitty @ set-user-vars` 로 창에 session_id 를 심어 처리.
  이 훅은 **stdout 에 아무것도 쓰지 않고 무조건 exit 0** — UserPromptSubmit stdout 은 컨텍스트로 주입되고,
  훅 실패가 도구 사용을 막으면 안 되기 때문.
- 데이터 출처는 Claude Code 의 **비공식** transcript JSONL (`~/.claude/projects/`). 버전업으로 깨질 수 있다.
  같은 파싱이 필요한 기능(예: `/일지` 재료 추출 `whiskers/journal.py`)은 **whiskers 레포에 모아** 한 곳만 고치게 한다.
- 체크리스트 패널이 비면 대개 세션 cwd 밑에 `.harness/` 가 없는 것 — 작업 디렉토리를 추정해 함께 훑는다.

## 9. 개인 레포도 브랜치 + PR
- **혼자 쓰는 레포라도 main 직행 금지**.
  `git checkout -b <type>/<slug>` → 작업 → push -u → `gh pr create` 순서를 지킨다.
- 사용자가 "그냥 main 에 올려"라고 명시할 때만 예외.
- PR 본문은 리뷰어(=미래의 나)가 diff 없이 검수 범위를 판단할 수 있게 **착안점 중심**으로 쓴다.
- ⚠️ 2026-08-03 실제로 어긴 사례가 있다 — 커밋 7개를 main 에 직행시켜 규칙이 흐려져 있었다.
  이미 올라간 것은 force-push 회피를 위해 되돌리지 않고 이후부터 적용하기로 결정.

## 회사 플러그인과의 관계
- 회사 stack 코드 작업 시 사내 플러그인의 stack 가이드와 **함께** 동작 (충돌 시 회사 가이드 우선)
- 개인 사이드프로젝트는 본 하네스만 사용

## 회피 금지
- quality-gate 의 exit 2 를 우회하지 마라 (`--no-verify` 등 금지)
- 큰 작업 시 인터뷰/계획 없이 바로 코드 작성 금지
- 에이전트 보고서 형식 무시 금지
- Ouroboros lineage 분실 금지 (context.md 에 항상 기록)

## 디버깅
- 훅이 안 뜨는 것 같으면: `tail -f ~/.claude/sessions/*/transcript*` 또는 `claude --debug`
- 검사 false positive: 사용자에게 보고 후 의사결정. 자체 우회 금지
- 백업: `~/.claude-backup-*.tgz` (install.sh 가 매번 생성)
- 완전 롤백: `~/Code/harness/uninstall.sh --restore`

## 추가/수정 시
- 새 매뉴얼은 `skills/<name>/SKILL.md` + `chapters/` 패턴 유지
- SKILL.md 는 80줄 이하 (목차 역할)
- 챕터는 자기 완결적으로 작성
- 레포에 commit (`~/Code/harness`) — symlink 이므로 ~/.claude/ 도 자동 반영
