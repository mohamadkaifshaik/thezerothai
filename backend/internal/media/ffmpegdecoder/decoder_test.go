package ffmpegdecoder

import "testing"

func TestLimitedBufferEnforcesCap(t *testing.T) {
	b := &limitedBuffer{limit: 8}
	if _, err := b.Write([]byte("12345678")); err != nil {
		t.Fatalf("exact limit write failed: %v", err)
	}
	if b.exceeded {
		t.Fatal("exceeded should be false at exact limit")
	}
	if _, err := b.Write([]byte("9")); err == nil || !b.exceeded {
		t.Fatalf("over-limit write: err=%v exceeded=%v, want error and exceeded=true", err, b.exceeded)
	}
}

func TestLoadCompiledIsShared(t *testing.T) {
	first, err := loadCompiled()
	if err != nil {
		t.Fatalf("first loadCompiled: %v", err)
	}
	second, err := loadCompiled()
	if err != nil {
		t.Fatalf("second loadCompiled: %v", err)
	}
	if first == nil || first != second {
		t.Fatal("loadCompiled must reuse the single compiled module")
	}
}
