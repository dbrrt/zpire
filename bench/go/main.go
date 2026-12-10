// Check bench/authority.der with crypto/x509: parse, issuer name, validity, signature.
package main

import (
	"bytes"
	"crypto/x509"
	"fmt"
	"os"
	"runtime"
	"sort"
	"strings"
	"time"
)

const (
	iters   = 5000
	warmup  = 1000
	samples = 5
	nowUnix = 1_700_000_001
)

func check(der []byte, now time.Time) int {
	cert, err := x509.ParseCertificate(der)
	if err != nil {
		panic(err)
	}
	if !bytes.Equal(cert.RawIssuer, cert.RawSubject) {
		panic("issuer")
	}
	if now.Before(cert.NotBefore) || now.After(cert.NotAfter) {
		panic("validity")
	}
	if err := cert.CheckSignature(cert.SignatureAlgorithm, cert.RawTBSCertificate, cert.Signature); err != nil {
		panic(err)
	}
	return len(cert.Raw)
}

func median(values []int64) int64 {
	sort.Slice(values, func(i, j int) bool { return values[i] < values[j] })
	return values[len(values)/2]
}

func main() {
	der, err := os.ReadFile("../authority.der")
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	now := time.Unix(nowUnix, 0)
	sink := check(der, now)
	if sink == 0 {
		os.Exit(1)
	}

	for i := 0; i < warmup; i++ {
		sink += check(der, now)
	}
	timings := make([]int64, samples)
	for s := 0; s < samples; s++ {
		start := time.Now()
		for i := 0; i < iters; i++ {
			sink += check(der, now)
		}
		timings[s] = time.Since(start).Nanoseconds() / iters
	}
	if sink == 0 {
		os.Exit(1)
	}
	version := strings.TrimPrefix(runtime.Version(), "go")
	fmt.Printf("crypto/x509,%s,%d\n", version, median(timings))
}
