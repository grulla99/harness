# Performance Optimization

## Model Selection Strategy

> 원칙: **싼 작업은 싸게, 어려운 검증만 비싸게** (frugality). Ouroboros 의 model-tier routing 과 정렬.
> 모델 라인업은 시점에 따라 바뀌므로 티어(경량/주력/최고심도)로 기억한다.

**경량 티어** (기계적, 저비용 — 예: Haiku):
- 최소 변경 빌드/타입 에러 수정 (build-resolver 류)
- 자주 호출되는 워커 에이전트
- 결정론적·기계적 변환 작업

**주력 티어** (일반 코딩·판단 — 예: Sonnet):
- 일반 개발 작업, 멀티 에이전트 오케스트레이션
- 코드 리뷰 (`my-code-reviewer`, 회사 리뷰어), 탐색 (`Explore`)

**최고 심도 티어** (예: Opus 급):
- 아키텍처 결정, 계획 수립 (계획 모드 + `plan-and-save`)
- 고위험 검증 (보안 리뷰, 적대 검증)
- 최대 추론이 필요한 분석

**티어 매핑 규칙**: 에이전트 정의의 `model:` 필드로 고정. 개인 에이전트는
`my-code-reviewer` 하나뿐이고, 나머지는 회사 플러그인 정의를 그대로 쓴다.

## Context Window Management

Avoid last 20% of context window for:
- Large-scale refactoring
- Feature implementation spanning multiple files
- Debugging complex interactions

Lower context sensitivity tasks:
- Single-file edits
- Independent utility creation
- Documentation updates
- Simple bug fixes

## Extended Thinking + Plan Mode

Extended thinking is enabled by default, reserving a budget for internal reasoning.

Control extended thinking via:
- **Toggle**: Option+T (macOS) / Alt+T (Windows/Linux)
- **Config**: Set `alwaysThinkingEnabled` in `~/.claude/settings.json`
- **Budget cap**: `export MAX_THINKING_TOKENS=10000`
- **Verbose mode**: Ctrl+O to see thinking output

For complex tasks requiring deep reasoning:
1. Ensure extended thinking is enabled (on by default)
2. Enable **Plan Mode** for structured approach
3. Use multiple critique rounds for thorough analysis
4. Use split role sub-agents for diverse perspectives

## Build Troubleshooting

If build fails:
1. 스택에 맞는 build-resolver 에이전트에 위임
2. Analyze error messages
3. Fix incrementally
4. Verify after each fix
