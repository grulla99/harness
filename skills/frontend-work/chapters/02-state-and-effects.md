# Chapter 02 — 상태 / 사이드이펙트

## 상태 결정 트리
1. 컴포넌트 내부에서만 쓰임 → `useState`/`ref`
2. 자식과 공유 → 상위로 lift
3. 페이지 전반 → Context 또는 Zustand
4. 서버 데이터 → React Query / SWR / next 캐시

**파생값은 절대 state 로 두지 마라.** `useMemo` 또는 즉시 계산.

## 사이드이펙트 함정

### useEffect 비동기
```ts
useEffect(() => {
  let cancelled = false;
  (async () => {
    const r = await fetch(...);
    if (cancelled) return;
    setData(r);
  })();
  return () => { cancelled = true; };
}, [deps]);
```

### 의존성 배열
- 모든 outer 변수는 deps에 포함하거나 `useCallback`/`useMemo` 로 안정화
- 의도적으로 빼야 한다면 `eslint-disable` 보다 ref로 우회

### 청소(Cleanup)
- 타이머, 이벤트 리스너, 구독 → `return () => cleanup()`

## Vue3 한정
- `watch` 의 cleanup 은 `onCleanup` 콜백으로
- `ref` vs `reactive` 결정: 객체 트리는 `reactive`, 단일 값은 `ref`
- Vuex 사용 중이면 `mapActions`/`mapState` 가 아닌 직접 import 권장

## 공통 디버그 팁
- "왜 두 번 렌더되지?" → React StrictMode(개발 환경) 정상. 프로덕션 1회.
- "왜 무한 루프?" → effect 안에서 deps 안 든 setState 호출 — 가드 추가
