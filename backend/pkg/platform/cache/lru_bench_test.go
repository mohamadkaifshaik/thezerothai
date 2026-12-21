package cache

import (
	"strconv"
	"testing"
	"time"
)

// Home looks up every followee's author-recent entry on each request (up to 2,000 at the
// CACHE_AUTHOR_RECENT_ENTRIES cap), with many requests in flight per instance.
func homeKeys() (*LRU[string, int], []string) {
	c := New[string, int](2_000, time.Minute)
	keys := make([]string, 2_000)
	for i := range keys {
		keys[i] = "u" + strconv.Itoa(i)
		c.Set(keys[i], i)
	}
	return c, keys
}

func BenchmarkLRUHomeLookups2kGet(b *testing.B) {
	c, keys := homeKeys()
	b.ReportAllocs()
	b.SetParallelism(4)
	b.RunParallel(func(pb *testing.PB) {
		for pb.Next() {
			for _, k := range keys {
				c.Get(k)
			}
		}
	})
}

func BenchmarkLRUHomeLookups2kGetMany(b *testing.B) {
	c, keys := homeKeys()
	b.ReportAllocs()
	b.SetParallelism(4)
	b.RunParallel(func(pb *testing.PB) {
		vals, oks := make([]int, len(keys)), make([]bool, len(keys))
		for pb.Next() {
			c.GetMany(keys, vals, oks)
		}
	})
}
