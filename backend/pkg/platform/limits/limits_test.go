package limits

import "testing"

func TestClampPageSize(t *testing.T) {
	tests := []struct {
		name string
		in   int32
		want int
	}{
		{"zero uses default", 0, DefaultPageSize},
		{"negative uses default", -5, DefaultPageSize},
		{"within range", 35, 35},
		{"exactly max", MaxPageSize, MaxPageSize},
		{"over max clamps", 500, MaxPageSize},
		{"exactly one", 1, 1},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := ClampPageSize(tt.in); got != tt.want {
				t.Errorf("ClampPageSize(%d) = %d, want %d", tt.in, got, tt.want)
			}
		})
	}
}

func TestClamp(t *testing.T) {
	for _, tt := range []struct{ in, want int }{{-1, 3}, {0, 3}, {1, 1}, {10, 10}, {11, 10}} {
		if got := Clamp(tt.in, 3, 10); got != tt.want {
			t.Errorf("Clamp(%d, 3, 10) = %d, want %d", tt.in, got, tt.want)
		}
	}
	if got := Clamp(int32(7), 3, 10); got != 7 {
		t.Errorf("Clamp(int32(7), 3, 10) = %d, want 7", got)
	}
}
