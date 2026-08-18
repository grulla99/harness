package failpkg

import "testing"

func TestVFails(t *testing.T) {
	if V() != 2 {
		t.Fatal("boom — 실패 테스트 픽스처 (opt-in 동작검증이 잡아야 함)")
	}
}
