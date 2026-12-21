//go:build pe_verify

package main

import (
	"debug/pe"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"testing"
)

// TestReleaseBinaryHasNoMinGWImports verifies that the CGO_ENABLED=0 Windows PE
// binary supplied via NETPULSE_RELEASE_EXE:
//  1. Exposes a non-empty import table containing expected system DLLs (kernel32.dll)
//     so an empty parse cannot silently pass.
//  2. Imports NO MinGW runtime DLLs (libgcc*, libwinpthread*, libstdc++*, msvcrt-mingw*).
func TestReleaseBinaryHasNoMinGWImports(t *testing.T) {
	exePath := strings.TrimSpace(os.Getenv("NETPULSE_RELEASE_EXE"))
	if exePath == "" {
		t.Fatal("NETPULSE_RELEASE_EXE must be set when running -tags=pe_verify")
	}
	f, err := pe.Open(filepath.Clean(exePath))
	if err != nil {
		t.Fatalf("failed to open PE file %s: %v", exePath, err)
	}
	defer func() { _ = f.Close() }()

	dllSet := make(map[string]struct{})
	if libs, err := f.ImportedLibraries(); err == nil {
		for _, lib := range libs {
			dllSet[strings.ToLower(strings.TrimSpace(lib))] = struct{}{}
		}
	}
	syms, err := f.ImportedSymbols()
	if err != nil {
		t.Fatalf("failed to read PE imported symbols: %v", err)
	}
	for _, sym := range syms {
		// Go debug/pe formats entries as "<SymbolName>:<DLLName>".
		if idx := strings.LastIndexByte(sym, ':'); idx >= 0 && idx+1 < len(sym) {
			dllSet[strings.ToLower(strings.TrimSpace(sym[idx+1:]))] = struct{}{}
		}
	}

	if len(dllSet) == 0 || len(syms) == 0 {
		t.Fatalf("PE import table check produced empty result (dlls=%d syms=%d) — refusing false-green pass", len(dllSet), len(syms))
	}
	if _, ok := dllSet["kernel32.dll"]; !ok {
		t.Fatalf("expected positive-control system DLL kernel32.dll in PE imports, got %v", dllSet)
	}
	if f.Section(".rsrc") == nil {
		t.Fatalf("expected embedded Windows version resource (.rsrc section) in release PE %s", exePath)
	}

	dlls := make([]string, 0, len(dllSet))
	for dll := range dllSet {
		dlls = append(dlls, dll)
	}
	sort.Strings(dlls)

	bannedPrefixes := []string{"libgcc", "libwinpthread", "libstdc++", "msvcrt-mingw"}
	for _, dll := range dlls {
		for _, prefix := range bannedPrefixes {
			if strings.HasPrefix(dll, prefix) {
				t.Fatalf("release binary %s must not import MinGW DLL %q", exePath, dll)
			}
		}
	}
	t.Logf("verified %s: %d imported symbols across %d DLLs: %v", exePath, len(syms), len(dlls), dlls)
}
