---
name: frontend-work
description: 프론트엔드 (TS/JS, React/Next.js, Vue) 작업 시 개인 공통 체크리스트. 회사 플러그인의 stack-specific 가이드와 함께 동작
---

# Frontend Work — 개인 공통 매뉴얼 (목차)

> 회사 stack 별 가이드(사내 플러그인의 nextjs/vue3 guidelines 류)는 **함께** 사용한다.
> 본 스킬은 그것에 더해 개인적으로 챙기는 항목.

## 개인 원칙 (요약)
1. **타입 우선**: `any` 금지. 시그니처가 어색하면 코드를 고쳐라, 타입을 약하게 하지 마라.
2. **상태 최소화**: 파생값은 `useMemo` / `computed` 로. 중복 상태 금지.
3. **접근성 기본**: `<button>` 에 `type` 명시, 대체 텍스트, 키보드 포커스
4. **국제화**: 하드코딩 문자열 금지. 프로젝트 i18n 시스템(`useTranslations` 등) 이용
5. **렌더 비용**: 큰 리스트 가상화, 이미지 lazy

## 챕터 인덱스
| 챕터 | 언제 | 내용 |
|------|------|------|
| `chapters/01-component-checklist.md` | 컴포넌트 작성/수정 | 타입/접근성/i18n 점검 |
| `chapters/02-state-and-effects.md` | 상태/사이드이펙트 작업 | 흔한 함정 |

## 회사 가이드 호출 규칙
- Next.js 코드면 사내 플러그인의 nextjs guidelines 를 우선
- Vue3 코드면 사내 플러그인의 vue3 guidelines 를 우선
- 그 외(개인 사이드프로젝트 등)는 본 스킬만 사용

## 자주 빠지는 함정
- `useEffect` 안에서 비동기 호출 시 cancellation 미처리
- 불변성 깨고 직접 mutate (배열 push, 객체 속성 직접 변경)
- `key` 누락된 list rendering
- 클라이언트에 시크릿 노출 (Next.js 의 `NEXT_PUBLIC_*` 오용)
