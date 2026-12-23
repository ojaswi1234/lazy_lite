package main

import (
	"context"
	"strings"
	"testing"
	"time"
)

func TestResolveYtdlpRunner(t *testing.T) {
	cachedRunner = nil
	r := resolveYtdlpRunner()
	if r.exe == "" {
		t.Fatal("resolveYtdlpRunner returned empty exe")
	}
	t.Logf("Resolved runner: exe=%s baseArgs=%v", r.exe, r.baseArgs)

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	cmd := ytdlp(ctx, "--version")
	out, err := cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("ytdlp --version failed (exe=%s): %v | out=%s", r.exe, err, string(out))
	}
	ver := strings.TrimSpace(string(out))
	if ver == "" {
		t.Fatal("ytdlp --version returned empty output")
	}
	t.Logf("yt-dlp version verified: %s", ver)
}
