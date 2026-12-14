//go:build !localffmpeg

package main

func registerLocalVideoDecoder() bool {
	return false
}
