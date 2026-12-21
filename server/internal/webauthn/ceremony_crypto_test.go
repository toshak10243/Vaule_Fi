package webauthn

import (
	"bytes"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/fxamacker/cbor/v2"
	"github.com/go-webauthn/webauthn/protocol"
	wa "github.com/go-webauthn/webauthn/webauthn"
)

func buildCOSEP256Key(t *testing.T, pub *ecdsa.PublicKey) []byte {
	t.Helper()
	// COSE Key Map for EC2 (kty=2), ES256 (alg=-7), P-256 (crv=1).
	x := make([]byte, 32)
	y := make([]byte, 32)
	pub.X.FillBytes(x)
	pub.Y.FillBytes(y)
	m := map[int]any{
		1:  2,  // kty: EC2
		3:  -7, // alg: ES256
		-1: 1,  // crv: P-256
		-2: x,
		-3: y,
	}
	raw, err := cbor.Marshal(m)
	if err != nil {
		t.Fatalf("marshal COSE key: %v", err)
	}
	return raw
}

func TestVirtualAuthenticator_RealRegisterAndLoginAndRejectTampering(t *testing.T) {
	const rpID = "localhost"
	const origin = "http://localhost:8081"

	engine, err := NewEngine(Config{
		RPDisplayName: "ValuFi",
		RPID:          rpID,
		RPOrigins:     []string{origin},
	})
	if err != nil {
		t.Fatalf("NewEngine: %v", err)
	}

	user := &UserAdapter{
		ID:          []byte("user-crypto-1"),
		Name:        "user-crypto-1",
		DisplayName: "ValuFi Crypto User",
	}

	// 1. Begin real registration.
	_, regSess, err := engine.BeginRegistration(user)
	if err != nil {
		t.Fatalf("BeginRegistration: %v", err)
	}

	// Generate real ECDSA P-256 keypair inside our virtual authenticator.
	privKey, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatalf("GenerateKey: %v", err)
	}
	credID := []byte("0123456789abcdef") // 16-byte synthetic credential ID
	coseKey := buildCOSEP256Key(t, &privKey.PublicKey)

	// Build authenticatorData for registration (UP=1 | UV=1 | AT=1 -> 0x45).
	rpIDHash := sha256.Sum256([]byte(rpID))
	var authData bytes.Buffer
	authData.Write(rpIDHash[:])
	authData.WriteByte(0x45) // UP | UV | AT
	_ = binary.Write(&authData, binary.BigEndian, uint32(1))
	authData.Write(make([]byte, 16)) // zero AAGUID
	_ = binary.Write(&authData, binary.BigEndian, uint16(len(credID)))
	authData.Write(credID)
	authData.Write(coseKey)

	attObj, err := cbor.Marshal(map[string]any{
		"fmt":      "none",
		"attStmt":  map[string]any{},
		"authData": authData.Bytes(),
	})
	if err != nil {
		t.Fatalf("marshal attestationObject: %v", err)
	}

	makeRegReq := func(challenge, reqOrigin string) *http.Request {
		cdj, _ := json.Marshal(map[string]any{
			"type":      "webauthn.create",
			"challenge": challenge,
			"origin":    reqOrigin,
		})
		body, _ := json.Marshal(map[string]any{
			"id":    base64.RawURLEncoding.EncodeToString(credID),
			"rawId": base64.RawURLEncoding.EncodeToString(credID),
			"type":  "public-key",
			"response": map[string]any{
				"clientDataJSON":    base64.RawURLEncoding.EncodeToString(cdj),
				"attestationObject": base64.RawURLEncoding.EncodeToString(attObj),
			},
		})
		return httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/register/finish", bytes.NewReader(body))
	}

	// Valid registration succeeds.
	cred, err := engine.FinishRegistration(user, *regSess, makeRegReq(regSess.Challenge, origin))
	if err != nil {
		t.Fatalf("FinishRegistration failed: %v", err)
	}
	user.Credentials = []wa.Credential{*cred}

	// Wrong origin rejected.
	if _, err := engine.FinishRegistration(user, *regSess, makeRegReq(regSess.Challenge, "https://evil.example")); err == nil {
		t.Fatalf("expected wrong origin registration to fail")
	}

	// 2. Begin real login.
	_, loginSess, err := engine.BeginLogin(user)
	if err != nil {
		t.Fatalf("BeginLogin: %v", err)
	}

	makeAssertReq := func(challenge, reqOrigin, useRP string, flags byte, tamperSig bool) *http.Request {
		cdj, _ := json.Marshal(map[string]any{
			"type":      "webauthn.get",
			"challenge": challenge,
			"origin":    reqOrigin,
		})
		cdjHash := sha256.Sum256(cdj)
		rHash := sha256.Sum256([]byte(useRP))
		var ad bytes.Buffer
		ad.Write(rHash[:])
		ad.WriteByte(flags)
		_ = binary.Write(&ad, binary.BigEndian, uint32(2))

		signed := append(ad.Bytes(), cdjHash[:]...)
		digest := sha256.Sum256(signed)
		sig, err := ecdsa.SignASN1(rand.Reader, privKey, digest[:])
		if err != nil {
			t.Fatalf("SignASN1: %v", err)
		}
		if tamperSig {
			sig[len(sig)-1] ^= 0xff
		}

		body, _ := json.Marshal(map[string]any{
			"id":    base64.RawURLEncoding.EncodeToString(credID),
			"rawId": base64.RawURLEncoding.EncodeToString(credID),
			"type":  "public-key",
			"response": map[string]any{
				"clientDataJSON":    base64.RawURLEncoding.EncodeToString(cdj),
				"authenticatorData": base64.RawURLEncoding.EncodeToString(ad.Bytes()),
				"signature":         base64.RawURLEncoding.EncodeToString(sig),
				"userHandle":        base64.RawURLEncoding.EncodeToString(user.ID),
			},
		})
		return httptest.NewRequest(http.MethodPost, "/api/v1/auth/passkeys/login/finish", bytes.NewReader(body))
	}

	// Valid assertion succeeds (UP=1 | UV=1 -> 0x05).
	if _, err := engine.FinishLogin(user, *loginSess, makeAssertReq(loginSess.Challenge, origin, rpID, 0x05, false)); err != nil {
		t.Fatalf("FinishLogin failed: %v", err)
	}
	// Tampered signature rejected.
	if _, err := engine.FinishLogin(user, *loginSess, makeAssertReq(loginSess.Challenge, origin, rpID, 0x05, true)); err == nil {
		t.Fatalf("expected tampered signature to be rejected")
	}
	// Wrong RP ID rejected.
	if _, err := engine.FinishLogin(user, *loginSess, makeAssertReq(loginSess.Challenge, origin, "evil.example", 0x05, false)); err == nil {
		t.Fatalf("expected wrong RP ID to be rejected")
	}
	// Wrong origin rejected.
	if _, err := engine.FinishLogin(user, *loginSess, makeAssertReq(loginSess.Challenge, "https://evil.example", rpID, 0x05, false)); err == nil {
		t.Fatalf("expected wrong origin to be rejected")
	}
	// Wrong challenge rejected.
	if _, err := engine.FinishLogin(user, *loginSess, makeAssertReq("wrong-challenge", origin, rpID, 0x05, false)); err == nil {
		t.Fatalf("expected wrong challenge to be rejected")
	}
	// Missing UV flag (UP=1, UV=0 -> 0x01) rejected when UV required.
	loginSess.UserVerification = protocol.VerificationRequired
	if _, err := engine.FinishLogin(user, *loginSess, makeAssertReq(loginSess.Challenge, origin, rpID, 0x01, false)); err == nil {
		t.Fatalf("expected missing user verification flag to be rejected")
	}
}
