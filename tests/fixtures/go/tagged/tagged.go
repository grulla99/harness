//go:build integration

package tagged

// 빌드태그 전용 패키지 픽스처: 태그 없이 vet 하면 "no packages to vet"
// 거짓양성이 났었다(2026-06-26 회귀). quality-gate 는 //go:build 태그를
// 추출해 넘기고, 그래도 안 잡히면 해당 경고를 무시해야 한다 → exit 0.

func Tagged() {}
