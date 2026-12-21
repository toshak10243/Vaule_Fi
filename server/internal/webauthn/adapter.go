package webauthn

import (
	"github.com/go-webauthn/webauthn/protocol"
	wa "github.com/go-webauthn/webauthn/webauthn"
)

// UserAdapter adapts a ValuFi identity and its active public passkey credentials
// to the github.com/go-webauthn/webauthn User interface.
// It never holds private keys, passwords, or biometric data.
type UserAdapter struct {
	ID          []byte
	Name        string
	DisplayName string
	Credentials []wa.Credential
}

func (u *UserAdapter) WebAuthnID() []byte {
	return u.ID
}

func (u *UserAdapter) WebAuthnName() string {
	return u.Name
}

func (u *UserAdapter) WebAuthnDisplayName() string {
	return u.DisplayName
}

func (u *UserAdapter) WebAuthnCredentials() []wa.Credential {
	return u.Credentials
}

// TransportsToStrings converts WebAuthn authenticator transports for DB storage.
func TransportsToStrings(t []protocol.AuthenticatorTransport) []string {
	out := make([]string, 0, len(t))
	for _, item := range t {
		out = append(out, string(item))
	}
	return out
}

// StringsToTransports converts stored transport strings back to WebAuthn types.
func StringsToTransports(in []string) []protocol.AuthenticatorTransport {
	out := make([]protocol.AuthenticatorTransport, 0, len(in))
	for _, item := range in {
		out = append(out, protocol.AuthenticatorTransport(item))
	}
	return out
}
