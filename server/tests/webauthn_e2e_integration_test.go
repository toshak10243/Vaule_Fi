//go:build integration

package tests

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"testing"
	"time"

	"github.com/fxamacker/cbor/v2"
	"github.com/jackc/pgx/v5/pgxpool"

	"valufi/server/internal/auth"
	"valufi/server/internal/config"
	"valufi/server/internal/email"
	"valufi/server/internal/middleware"
	"valufi/server/internal/otp"
	"valufi/server/internal/platform/logging"
	"valufi/server/internal/server"
	"valufi/server/internal/sessions"
	"valufi/server/internal/users"
	wa "valufi/server/internal/webauthn"
)

func buildE2ECOSEP256Key(t *testing.T, pub *ecdsa.PublicKey) []byte {
	t.Helper()
	x := make([]byte, 32)
	y := make([]byte, 32)
	pub.X.FillBytes(x)
	pub.Y.FillBytes(y)
	raw, err := cbor.Marshal(map[int]any{1: 2, 3: -7, -1: 1, -2: x, -3: y})
	if err != nil {
		t.Fatalf("marshal COSE key: %v", err)
	}
	return raw
}

func TestWebAuthnIntegration_FullHTTPAuthenticationLifecycle(t *testing.T) {
	dsn := os.Getenv("TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("TEST_DATABASE_URL not set")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	pool, err := pgxpool.New(ctx, dsn)
	if err != nil {
		t.Fatalf("connect test db: %v", err)
	}
	defer pool.Close()

	const rpID = "localhost"
	const origin = "http://localhost:8081"

	// Production wiring.
	otpGen, _ := otp.NewGenerator([]byte("0123456789abcdef0123456789abcdef"), 6)
	sender := email.NewFakeSender()
	usersRepo := users.NewPostgresRepository(pool)
	usersSvc := users.NewRegistrationService(usersRepo, nil, nil)
	authStore := auth.NewPostgresStore(pool)
	signupSvc := auth.NewSignupService(usersSvc, authStore, otpGen, sender, auth.DefaultPolicy(), nil, nil)
	signupSvc.SetEnrollmentIssuer(func(ctx context.Context, tx auth.Tx, userID string, now time.Time) (string, error) {
		rawTok, digestHex, err := wa.GenerateEnrollmentToken()
		if err != nil {
			return "", err
		}
		if err := tx.SaveEnrollmentAuthorization(ctx, userID, "initial_passkey_enrollment", digestHex, now.Add(wa.DefaultEnrollmentAuthTTL)); err != nil {
			return "", err
		}
		return rawTok, nil
	})
	authHandler := auth.NewHandler(signupSvc)

	tm, _ := sessions.NewTokenManager([]byte("fedcba9876543210fedcba9876543210"), sessions.DefaultIssuer, sessions.DefaultAudience, 15*time.Minute, nil)
	sessSvc := sessions.NewService(sessions.NewPostgresStore(pool), tm, sessions.DefaultPolicy(), nil, nil)
	sessHandler := sessions.NewHandler(sessSvc)

	waCfg := wa.Config{RPDisplayName: "ValuFi", RPID: rpID, RPOrigins: []string{origin}}
	waEngine, err := wa.NewEngine(waCfg)
	if err != nil {
		t.Fatalf("wa.NewEngine: %v", err)
	}
	waHandler := wa.NewHandler(wa.NewService(waEngine, wa.NewPostgresStore(pool), sessSvc, waCfg, nil))

	cfg := config.Config{AppEnv: "test", GinMode: "test", DBHealthTimeout: 2 * time.Second}
	router := server.NewRouterWithAllModulesAndWebAuthn(cfg, logging.New("test", "error"), pool, authHandler, sessHandler, nil, waHandler, middleware.RequireAuth(sessSvc))

	// 1. Signup via HTTP.
	testEmail := fmt.Sprintf("e2e-wa-%d@example.com", time.Now().UnixNano())
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/signup/start",
		bytes.NewBufferString(fmt.Sprintf(`{"name":"E2E User","email":%q}`, testEmail)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusAccepted && w.Code != http.StatusOK {
		t.Fatalf("signup/start failed: %d %s", w.Code, w.Body.String())
	}
	var startResp struct {
		Data struct {
			ChallengeID string `json:"challenge_id"`
		} `json:"data"`
	}
	_ = json.Unmarshal(w.Body.Bytes(), &startResp)
	msgs := sender.Messages()
	if len(msgs) != 1 {
		t.Fatalf("expected 1 OTP message")
	}

	// 2. Email OTP verify -> returns atomic enrollment_token.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/auth/email/verify",
		bytes.NewBufferString(fmt.Sprintf(`{"challenge_id":%q,"code":%q}`, startResp.Data.ChallengeID, msgs[0].Code)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("email/verify failed: %d %s", w.Code, w.Body.String())
	}
	var verifyResp struct {
		Data struct {
			UserID          string `json:"user_id"`
			EnrollmentToken string `json:"enrollment_token"`
		} `json:"data"`
	}
	_ = json.Unmarshal(w.Body.Bytes(), &verifyResp)
	if verifyResp.Data.EnrollmentToken == "" {
		t.Fatalf("missing enrollment_token from email/verify: %s", w.Body.String())
	}

	// 3. Passkey registration begin.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/register/begin",
		bytes.NewBufferString(fmt.Sprintf(`{"enrollment_token":%q}`, verifyResp.Data.EnrollmentToken)))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("register/begin failed: %d %s", w.Code, w.Body.String())
	}
	var regBegin struct {
		Data struct {
			PublicKey struct {
				Challenge string `json:"challenge"`
			} `json:"publicKey"`
		} `json:"data"`
	}
	_ = json.Unmarshal(w.Body.Bytes(), &regBegin)
	regChallenge := regBegin.Data.PublicKey.Challenge

	// 4. Genuine ECDSA P-256 signed registration finish.
	privKey, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	credID := []byte("e2e-cred-id-0001")
	coseKey := buildE2ECOSEP256Key(t, &privKey.PublicKey)
	rpHash := sha256.Sum256([]byte(rpID))
	var regAD bytes.Buffer
	regAD.Write(rpHash[:])
	regAD.WriteByte(0x45) // UP | UV | AT
	_ = binary.Write(&regAD, binary.BigEndian, uint32(1))
	regAD.Write(make([]byte, 16))
	_ = binary.Write(&regAD, binary.BigEndian, uint16(len(credID)))
	regAD.Write(credID)
	regAD.Write(coseKey)
	attObj, _ := cbor.Marshal(map[string]any{"fmt": "none", "attStmt": map[string]any{}, "authData": regAD.Bytes()})
	regCDJ, _ := json.Marshal(map[string]any{"type": "webauthn.create", "challenge": regChallenge, "origin": origin})
	regBody, _ := json.Marshal(map[string]any{
		"id":    base64.RawURLEncoding.EncodeToString(credID),
		"rawId": base64.RawURLEncoding.EncodeToString(credID),
		"type":  "public-key",
		"response": map[string]any{
			"clientDataJSON":    base64.RawURLEncoding.EncodeToString(regCDJ),
			"attestationObject": base64.RawURLEncoding.EncodeToString(attObj),
		},
	})
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/register/finish?challenge="+regChallenge, bytes.NewReader(regBody))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusCreated {
		t.Fatalf("register/finish failed: %d %s", w.Code, w.Body.String())
	}

	// 5. Discoverable login begin.
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/login/begin", nil)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("login/begin failed: %d %s", w.Code, w.Body.String())
	}
	var loginBegin struct {
		Data struct {
			PublicKey struct {
				Challenge string `json:"challenge"`
			} `json:"publicKey"`
		} `json:"data"`
	}
	_ = json.Unmarshal(w.Body.Bytes(), &loginBegin)
	loginChallenge := loginBegin.Data.PublicKey.Challenge

	// 6. Genuine ECDSA P-256 signed login finish -> issues access + refresh tokens!
	loginCDJ, _ := json.Marshal(map[string]any{"type": "webauthn.get", "challenge": loginChallenge, "origin": origin})
	cdjHash := sha256.Sum256(loginCDJ)
	var loginAD bytes.Buffer
	loginAD.Write(rpHash[:])
	loginAD.WriteByte(0x05) // UP | UV
	_ = binary.Write(&loginAD, binary.BigEndian, uint32(2))
	signed := append(loginAD.Bytes(), cdjHash[:]...)
	digest := sha256.Sum256(signed)
	sig, _ := ecdsa.SignASN1(rand.Reader, privKey, digest[:])
	loginBody, _ := json.Marshal(map[string]any{
		"id":    base64.RawURLEncoding.EncodeToString(credID),
		"rawId": base64.RawURLEncoding.EncodeToString(credID),
		"type":  "public-key",
		"response": map[string]any{
			"clientDataJSON":    base64.RawURLEncoding.EncodeToString(loginCDJ),
			"authenticatorData": base64.RawURLEncoding.EncodeToString(loginAD.Bytes()),
			"signature":         base64.RawURLEncoding.EncodeToString(sig),
			"userHandle":        base64.RawURLEncoding.EncodeToString([]byte(verifyResp.Data.UserID)),
		},
	})
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/login/finish?challenge="+loginChallenge, bytes.NewReader(loginBody))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("login/finish failed: %d %s", w.Code, w.Body.String())
	}
	var loginResp struct {
		Data struct {
			AccessToken  string `json:"access_token"`
			RefreshToken string `json:"refresh_token"`
		} `json:"data"`
	}
	_ = json.Unmarshal(w.Body.Bytes(), &loginResp)
	if loginResp.Data.AccessToken == "" || loginResp.Data.RefreshToken == "" {
		t.Fatalf("missing access or refresh token: %s", w.Body.String())
	}

	// 7. Replaying same login challenge -> 401!
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/login/finish?challenge="+loginChallenge, bytes.NewReader(loginBody))
	req.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 on replayed login challenge, got %d", w.Code)
	}

	// 8. Authenticated protected GET /api/v1/me/passkeys -> 200!
	w = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodGet, "/api/v1/me/passkeys", nil)
	req.Header.Set("Authorization", "Bearer "+loginResp.Data.AccessToken)
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 on protected GET /me/passkeys, got %d: %s", w.Code, w.Body.String())
	}
}
