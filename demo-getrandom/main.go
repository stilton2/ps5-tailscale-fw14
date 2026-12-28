// Demo of the bug class fixed by ps5-tailscale PR #16, on plain Linux Go.
// A Go function receives a stack buffer's address as uintptr, grows the
// stack (which moves it), then writes through the stale uintptr.
package main

import (
	"fmt"
	"unsafe"
)

//go:noinline
func grow(n int) byte {
	var pad [512]byte
	pad[n%512] = byte(n)
	if n == 0 {
		return pad[0]
	}
	return grow(n-1) + pad[n%512]
}

// Like the original ps5Emulate: plain Go, takes uintptr.
//
//go:noinline
func emulateOld(p, n uintptr) {
	grow(64) // stack grows -> goroutine stack is copied elsewhere
	buf := unsafe.Slice((*byte)(unsafe.Pointer(p)), int(n))
	for i := range buf {
		buf[i] = 0xAA
	}
}

// Like PR #16: nosplit entry only converts back to a pointer, work happens
// in a normal function whose argument is a real pointer.
//
//go:nosplit
func emulateNew(p, n uintptr) {
	work((*byte)(unsafe.Pointer(p)), n)
}

//go:noinline
func work(p *byte, n uintptr) {
	grow(64)
	buf := unsafe.Slice(p, int(n))
	for i := range buf {
		buf[i] = 0xAA
	}
}

func run(name string, f func(p, n uintptr)) {
	bad := 0
	const tries = 2000
	for i := 0; i < tries; i++ {
		done := make(chan bool)
		go func() { // fresh goroutine = small stack, so grow() must move it
			var b [32]byte
			f(uintptr(unsafe.Pointer(&b[0])), uintptr(len(b)))
			done <- b[0] == 0xAA && b[31] == 0xAA
		}()
		if !<-done {
			bad++
		}
	}
	fmt.Printf("%s: buffer left untouched (all zero) in %d of %d calls\n", name, bad, tries)
}

func main() {
	run("before PR #16 (uintptr through Go code)", emulateOld)
	run("after  PR #16 (nosplit + real pointer) ", emulateNew)
}
