# harness

> **Ouroboros + 개인 보강 add-on.** 1인 개발자를 위한 Claude Code 하네스.
> Ouroboros 가 "무엇을 만들지" 를 책임지고, 본 add-on 이 "안 까먹고 어떻게 만들지",
> 그리고 **"쓰는 사람이 계속 성장하는지"** 를 책임진다.

> 이 레포는 실사용 하네스의 **공개본**이다. 회사 식별자(사내 플러그인명, 외부 보드 ID,
> 업무 도메인 카드)는 placeholder 로 일반화했다 — 자기 환경에 맞게 치환해서 쓸 것.

---

## TL;DR — 30초 요약

```
1. Ouroboros 설치 (Claude Code 안에서 한 번):
   /plugin marketplace add Q00/ouroboros
   /plugin install ouroboros@ouroboros
   ooo setup

2. 본 add-on 설치 (한 번):
   git clone git@github.com:grulla99/harness.git ~/Code/harness
   ~/Code/harness/install.sh

3. 끝. 새 Claude Code 세션부터 자동 발동.
```

큰 기획? `ooo interview "..."` 부터.
작은 수정? 그냥 평소처럼 — 매뉴얼 자동 추천 + lint 자동 검사가 옆에서 돌아감.

---

## 왜 만들었나

AI 코딩의 실패는 세 단계에서 발생한다.

| 실패 단계 | 증상 | 책임 시스템 |
|---|---|---|
| **입력** | 무엇을 만들지 모호한 채 시작 → 엉뚱한 결과 | Ouroboros (Wonder→Ontology→Seed) |
| **실행** | 매뉴얼 무시 / 30분 후 기억상실 / 자신감 있는 실수 | 자동 매뉴얼 / 작업기억 / 품질게이트 / 파괴적 명령 차단 |
| **사후** | AI 가 다 짰는데 **내가 내 코드를 모름** (인지 부채) | PR 이해 3단계 / 카드 박제 / 업무일지 / 조타수 모드 |

앞의 둘은 흔한 하네스가 다루지만, 셋째가 이 레포의 차별점이다:
**작업의 끝은 PR 생성이 아니라 사용자가 그 변경을 이해한 시점**이라는 규약을
훅으로 강제한다. 코드가 맞는지는 AI 가 점점 잘 확인하므로, 사람이 챙길 것은 이해다.

---

## 디렉토리 구조

```
harness/
├── hooks/                       # Claude Code hooks (bash)
│   ├── manual-suggester.sh      # UserPromptSubmit — 관련 스킬 자동 추천
│   ├── card-recall.sh(.py)      # UserPromptSubmit — 과거 교훈 카드 자동 환기
│   ├── change-recorder.sh       # PostToolUse — 변경 파일 로깅
│   ├── pr-understand.sh         # PostToolUse+Stop — PR 이해 3단계 주입·차단
│   ├── quality-gate.sh          # Stop — gofmt/vet, tsc, ruff 검사 + exit 2 차단
│   ├── completion-reminder.sh   # Stop — 4-항 셀프체크 배너
│   ├── notion-log-reminder.sh   # Stop — 작업 로그 넛지 (비차단)
│   ├── dangerous-test-guard.sh  # PreToolUse — 공유 DB 파괴 테스트 차단
│   └── hook-health.sh           # 훅 자체 상태 점검
├── agents/
│   └── my-code-reviewer.md      # 개인 규약 관점 독립 리뷰어 (유일한 개인 에이전트)
├── skills/                      # SKILL.md(목차) + chapters/ 패턴
│   ├── plan-and-save/           # 작업기억 3-doc 워크플로우
│   ├── pr-understand/           # PR 이해 3단계 (설명서/퀴즈/놀이터)
│   ├── card/                    # 교훈·질문 카드 박제 (/card)
│   ├── work-journal/            # 하루치 세션 → 업무일지 (/일지)
│   ├── debug-helm/              # 조타수 모드 — 디버깅 근육 훈련
│   ├── quality-gate/            # Stop 훅 실패 대응 가이드
│   ├── frontend-work/           # 프론트 공통 개인 체크리스트
│   ├── backend-work/            # 백엔드 공통 개인 체크리스트
│   └── ouroboros-handoff/       # Seed → 3-doc 매핑 가이드
├── commands/                    # /이해, /놀이터 슬래시 명령
├── bin/                         # pu-state.sh(상태 갱신), mmd2svg.sh 등 유틸
├── notes/                       # 개인 지식 카드 (공개본에는 구조·양식만)
├── rules/                       # 사용 규약 (harness.md 가 본체)
├── tests/                       # 훅 동작 테스트
├── install.sh                   # idempotent 설치 (symlink + settings.json)
└── uninstall.sh                 # 정리 + (옵션) 백업 복원
```

---

## 핵심 시스템

### 1. 자동 매뉴얼 (manual-suggester)
UserPromptSubmit 훅이 키워드/의도/CWD/확장자 4-조건으로 관련 SKILL.md 를 추천.
스킬 이름을 기억할 필요가 없다 — 필요한 순간에 훅이 먼저 꺼내 준다.

### 2. 작업 기억 (plan-and-save)
큰 작업은 계획 → 검토 → `.harness/<slug>/{plan,context,checklist}.md` 저장 →
새 대화에서 plan.md 부터 이어가기. 30분 후 기억상실을 문서로 막는다.

### 3. 자동 품질 게이트 (quality-gate)
편집된 파일을 Stop 시점에 gofmt/vet·tsc·ruff 로 검사, 실패하면 exit 2 로
턴 종료를 차단해 AI 가 즉시 고치게 강제한다.

### 4. 파괴적 명령 차단 (dangerous-test-guard)
와일드카드 `go test ./...` 가 공유 DB 를 지운 실사고(206행 하드 삭제)에서 나온
PreToolUse 차단 훅. 메모리·카드는 "읽고 판단"이 필요해서 못 막는다 —
**판단이 필요 없는 차단**만이 사고를 막는다. 패턴은 훅 상단 변수로 각자 설정.

### 5. PR 이해 3단계 (pr-understand) — 인지 부채 방어
`gh pr create` 성공을 훅이 감지해 ①설명서 ②퀴즈 ③놀이터를 주입한다.
- ①+② 는 한 HTML 페이지 (구조 그림 먼저, 코드는 맨 마지막, 퀴즈는 그 아래)
- 퀴즈 3문항 이상엔 **결함 찾기 1문항** — "이 입력이면 깨진다"를 가려내는 판별력 훈련
- 오답 2개 이상이면 ③ 만져보는 놀이터 HTML 필수
- diff 가 작으면 경량 트랙(그림 1장 + 결함 1문항) — **무거운 0% 보다 가벼운 100%**
- 상태 파일(6필드: stage/pr/opened/blocks/track/score)로 완주율·점수를 남겨 성장을 측정

### 6. 카드 박제 (card + card-recall)
교훈·이해 질문을 1카드 1교훈으로 박제하면, 다음에 같은 영역을 건드릴 때
card-recall 훅이 `triggers:` 매칭으로 자동 환기한다. 이해 질문에 답한 턴에는
AI 가 카드 초고까지 만들어 붙인다 — 박제를 막는 건 의지가 아니라 재타이핑 비용이었다.

### 7. 조타수 모드 (debug-helm)
버그가 났을 때 "조타" 라고 하면 가설·다음 증거를 **사용자가** 정하고 AI 는
실행·날것 보고만 한다. AI 시대에 가장 빨리 녹스는 디버깅 근육의 옵트인 훈련.
탈출구("그냥 고쳐")와 타임박스 필수.

---

## 작업 크기별 사용 가이드

```
요청 받음
  ├─ 한두 줄 수정?           → 그냥 진행 (셀프체크 배너만)
  ├─ 한 모듈 작업?
  │   ├─ 명세 명확?          → plan-and-save (인터뷰 생략)
  │   └─ 명세 모호?          → AI 가 3 질문, 그래도 모호하면 ooo interview
  ├─ 새 시스템 / 제품?        → 무조건 ooo interview 부터
  └─ 막혔다?                 → ooo unstuck (페르소나 사고 전환)
```

---

## 설치

### 1. Ouroboros (선택이지만 권장, 머신당 1회)
```
/plugin marketplace add Q00/ouroboros
/plugin install ouroboros@ouroboros
ooo setup
```

### 2. 본 add-on (머신당 1회)
```bash
git clone git@github.com:grulla99/harness.git ~/Code/harness
cd ~/Code/harness && ./install.sh
```

`install.sh` 가 하는 일 (idempotent — 다시 돌려도 안전):
1. 기존 `~/.claude/{hooks,agents,skills,rules}` 를 tar 백업 (`~/.claude-backup-*.tgz`)
2. `skills/*/` 와 `rules/*.md` 를 순회해 `~/.claude/` 로 symlink (목록 하드코딩 없음)
3. `~/.claude/settings.json` 에 hooks 등록
4. 글로벌 `~/.gitignore` 에 `.harness/` 추가

### 3. Claude Code 재시작

원본은 `~/Code/harness` 에 두고 `~/.claude/` 는 symlink 만 —
`~/.claude/` 에 직접 만든 파일은 버전관리 밖이라 재설치 때 사라진다.

---

## 정리/롤백

```bash
~/Code/harness/uninstall.sh            # symlink 만 끊기 (hook 등록도 제거)
~/Code/harness/uninstall.sh --restore  # 가장 최근 백업으로 복원
```

백업 위치: `~/.claude-backup-YYYYMMDD-HHMMSS.tgz` (install.sh 가 매번 자동 생성).

---

## 라이선스
MIT.

## 참고
- [Ouroboros (Q00/ouroboros)](https://github.com/Q00/ouroboros) — 명세 우선 워크플로우 엔진.
- [Claude Code](https://claude.com/claude-code) — Anthropic 공식 CLI.
