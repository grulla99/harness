package mixedfail

import "testing"

func TestWFails(t *testing.T) {
	if W() != 2 {
		t.Fatal("boom — 실패 테스트. 형제 패키지 notests([no test files])와 공존해도 삼켜지면 안 됨")
	}
}
