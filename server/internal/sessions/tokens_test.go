package sessions

import (
	"encoding/base64"
	"encoding/json"
	"strings"
	"testing"
	"time"
)

func TestTokenManager_IssueVerifyAndRejectTampering(t *testing.T) {
	now := time.Date(2026, 12, 21, 10, 0, 0, 0, time.UTC)
	clock := func() time.Time { return now }

	secret := []byte("0123456789abcdef0123456789abcdef")
	tm, err := NewTokenManager(secret, "valufi-api", "valufi-mobile", 15*time.Minute, clock)
	if err != nil {
		t.Fatalf("NewTokenManager failed: %v", err)
	}

	tok, exp, err := tm.IssueAccessToken("user-1", "sess-1", "dev-1")
	if err != nil {
		t.Fatalf("IssueAccessToken failed: %v", err)
	}
	if !exp.Equal(now.Add(15 * time.Minute)) {
		t.Fatalf("unexpected expiry: %v", exp)
	}

	claims, err := tm.VerifyAccessToken(tok)
	if err != nil {
		t.Fatalf("VerifyAccessToken failed: %v", err)
	}
	if claims.Subject != "user-1" || claims.SessionID != "sess-1" || claims.DeviceID != "dev-1" {
		t.Fatalf("unexpected claims: %+v", claims)
	}

	// Tampered payload rejected.
	parts := strings.Split(tok, ".")
	tampered := parts[0] + "." + base64.RawURLEncoding.EncodeToString([]byte(`{"iss":"valufi-api","aud":"valufi-mobile","sub":"evil","sid":"s","did":"d","iat":1,"exp":9999999999}`)) + "." + parts[2]
	if _, err := tm.VerifyAccessToken(tampered); err == nil {
		t.Fatalf("expected tampered JWT to be rejected")
	}

	// alg:none rejected.
	noneHdr, _ := json.Marshal(map[string]string{"alg": "none", "typ": "JWT"})
	noneTok := base64.RawURLEncoding.EncodeToString(noneHdr) + "." + parts[1] + "." + parts[2]
	if _, err := tm.VerifyAccessToken(noneTok); err == nil {
		t.Fatalf("expected alg:none JWT to be rejected")
	}

	// Oversized token rejected.
	if _, err := tm.VerifyAccessToken(strings.Repeat("a", MaxAccessTokenBytes+1)); err == nil {
		t.Fatalf("expected oversized JWT to be rejected")
	}

	// Future-issued (iat beyond clock skew) token rejected.
	futureClock := func() time.Time { return now.Add(2 * time.Minute) }
	futureTM, _ := NewTokenManager(secret, "valufi-api", "valufi-mobile", 15*time.Minute, futureClock)
	futureTok, _, _ := futureTM.IssueAccessToken("user-1", "sess-1", "dev-1")
	if _, err := tm.VerifyAccessToken(futureTok); err == nil {
		t.Fatalf("expected future-issued JWT to be rejected")
	}

	// Expired token rejected.
	now = now.Add(16 * time.Minute)
	if _, err := tm.VerifyAccessToken(tok); err == nil {
		t.Fatalf("expected expired JWT to be rejected")
	}
}

func TestTokenManager_RejectsWeakKeyAndGeneratesUniqueOpaqueRefresh(t *testing.T) {
	if _, err := NewTokenManager([]byte("short"), "", "", 0, nil); err == nil {
		t.Fatalf("expected error for weak key")
	}

	r1, d1, err := GenerateOpaqueRefreshToken()
	if err != nil {
		t.Fatalf("generate refresh 1: %v", err)
	}
	r2, d2, err := GenerateOpaqueRefreshToken()
	if err != nil {
		t.Fatalf("generate refresh 2: %v", err)
	}
	if r1 == r2 || d1 == d2 || len(d1) != 64 || d1 == r1 {
		t.Fatalf("expected distinct opaque tokens and 64-char SHA-256 digests")
	}
}
