package adminauth

import "testing"

func TestValidatePagination(t *testing.T) {
	limit, offset, err := ValidatePagination("", "")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if limit != defaultListLimit || offset != 0 {
		t.Fatalf("expected default %d/0, got %d/%d", defaultListLimit, limit, offset)
	}

	limit, offset, err = ValidatePagination("25", "10")
	if err != nil || limit != 25 || offset != 10 {
		t.Fatalf("expected 25/10 nil, got %d/%d %v", limit, offset, err)
	}

	for _, bad := range []struct{ limit, offset string }{
		{"0", "0"},
		{"101", "0"},
		{"abc", "0"},
		{"10", "-1"},
		{"10", "xyz"},
	} {
		if _, _, err := ValidatePagination(bad.limit, bad.offset); err == nil {
			t.Errorf("expected error for limit=%q offset=%q", bad.limit, bad.offset)
		}
	}
}

func TestParseAuditLogFilter(t *testing.T) {
	f, err := ParseAuditLogFilter("admin_logout", "SUCCESS", "abc-123", "10", "0")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if f.Action != "admin_logout" || f.Outcome != "success" || f.AdminUserID != "abc-123" || f.Limit != 10 {
		t.Fatalf("unexpected filter: %+v", f)
	}

	if _, err := ParseAuditLogFilter("", "invalid", "", "", ""); err == nil {
		t.Fatal("expected error for invalid outcome")
	}
}

func TestParseConsumerUserFilter(t *testing.T) {
	f, err := ParseConsumerUserFilter("ACTIVE", "20", "5")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if f.Status != "active" || f.Limit != 20 || f.Offset != 5 {
		t.Fatalf("unexpected filter: %+v", f)
	}

	if _, err := ParseConsumerUserFilter("unknown_status", "", ""); err == nil {
		t.Fatal("expected error for invalid consumer status")
	}
}
