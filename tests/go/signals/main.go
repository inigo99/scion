// Signal test for scion: nil-pointer panics (SIGSEGV -> recover)
// and asynchronous preemption (SIGURG): runtime.GC() with a goroutine in a tight loop.
package main

import (
	"fmt"
	"os"
	"runtime"
	"sync"
	"time"
)

type node struct{ v int }

func nilDeref() (msg string) {
	defer func() {
		if r := recover(); r != nil {
			msg = fmt.Sprint(r)
		}
	}()
	var p *node
	return fmt.Sprint(p.v)
}

func index(i int) (msg string) {
	defer func() {
		if r := recover(); r != nil {
			msg = fmt.Sprint(r)
		}
	}()
	a := []int{1, 2, 3}
	return fmt.Sprint(a[i])
}

// waiting goroutines, whose small stacks are next to those that fault: each finds its own as it left it
func neighbors() bool {
	good := true
	for round := 0; round < 20; round++ {
		var ready, faults, done sync.WaitGroup
		release := make(chan bool)
		var mu sync.Mutex
		for i := 0; i < 200; i++ {
			ready.Add(1)
			done.Add(1)
			go func(i int) {
				defer done.Done()
				var mine [40]int
				for j := range mine {
					mine[j] = i ^ j
				}
				ready.Done()
				<-release
				for j := range mine {
					if mine[j] != i^j {
						mu.Lock()
						good = false
						mu.Unlock()
					}
				}
			}(i)
			faults.Add(1)
			go func() { defer faults.Done(); nilDeref() }()
		}
		ready.Wait()
		faults.Wait()
		close(release)
		done.Wait()
	}
	return good
}

func main() {
	fmt.Println("nil:", nilDeref())
	fmt.Println("index:", index(len(os.Args)+5))
	if !neighbors() {
		fmt.Println("a fault wrote over the stack next to it")
		os.Exit(1)
	}
	runtime.GOMAXPROCS(2)
	var stop bool
	go func() {
		x := 0
		for !stop { // loop without calls: only asynchronous preemption can stop it
			x++
		}
	}()
	time.Sleep(20 * time.Millisecond)
	start := time.Now()
	runtime.GC()
	fmt.Println("GC with a tight loop: ok", time.Since(start) < 5*time.Second)
	var wg sync.WaitGroup
	sum := make([]int, 8)
	for i := 0; i < 8; i++ {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			for j := 0; j < 1000000; j++ {
				sum[i] += j % 7
			}
		}(i)
	}
	wg.Wait()
	fmt.Println("goroutines:", sum[0], sum[7])
	stop = true
}
