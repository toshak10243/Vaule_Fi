package profiles

import (
	"context"
	"errors"
	"strings"
	"time"
)

const maxReferralCodeRetries = 5

type Service struct {
	repo    Repository
	clock   func() time.Time
	codeGen func() (string, error)
}

func NewService(repo Repository, clock func() time.Time, codeGen func() (string, error)) *Service {
	if clock == nil {
		clock = func() time.Time { return time.Now().UTC() }
	}
	if codeGen == nil {
		codeGen = func() (string, error) { return GenerateReferralCode(ReferralCodeLength) }
	}
	return &Service{repo: repo, clock: clock, codeGen: codeGen}
}

func (s *Service) GetProfile(ctx context.Context, userID string) (Profile, error) {
	return s.repo.GetProfile(ctx, userID)
}

func (s *Service) UpdateProfile(ctx context.Context, userID, displayName string) (Profile, error) {
	clean, err := ValidateDisplayName(displayName)
	if err != nil {
		return Profile{}, err
	}
	return s.repo.UpsertProfile(ctx, userID, clean, s.clock().UTC())
}

func (s *Service) GetPreferences(ctx context.Context, userID string) (Preferences, error) {
	return s.repo.GetPreferences(ctx, userID)
}

func (s *Service) UpdatePreferences(ctx context.Context, userID, lang, currency, tz string) (Preferences, error) {
	cleanLang, cleanCurrency, cleanTZ, err := ValidatePreferences(lang, currency, tz)
	if err != nil {
		return Preferences{}, err
	}
	return s.repo.UpsertPreferences(ctx, userID, cleanLang, cleanCurrency, cleanTZ, s.clock().UTC())
}

func (s *Service) EnsureReferralCode(ctx context.Context, userID string) (ReferralSummary, error) {
	code, err := s.repo.GetReferralCodeByUser(ctx, userID)
	if err != nil {
		if !errors.Is(err, ErrNotFound) {
			return ReferralSummary{}, err
		}
		var lastErr error
		for i := 0; i < maxReferralCodeRetries; i++ {
			candidate, genErr := s.codeGen()
			if genErr != nil {
				return ReferralSummary{}, genErr
			}
			created, createErr := s.repo.CreateReferralCode(ctx, userID, candidate)
			if createErr == nil {
				code = created
				lastErr = nil
				break
			}
			// Retry on unique collision only.
			if strings.Contains(createErr.Error(), "23505") || strings.Contains(createErr.Error(), "duplicate") {
				lastErr = createErr
				continue
			}
			return ReferralSummary{}, createErr
		}
		if lastErr != nil {
			return ReferralSummary{}, ErrReferralCollision
		}
	}

	count, err := s.repo.CountReferrals(ctx, userID)
	if err != nil {
		return ReferralSummary{}, err
	}
	return ReferralSummary{Code: code, ReferralCount: count}, nil
}

func (s *Service) AttributeReferral(ctx context.Context, referredUserID, rawCode string) error {
	normalized, err := NormalizeReferralCode(rawCode)
	if err != nil {
		return err
	}
	return s.repo.AttributeReferralTx(ctx, referredUserID, normalized, s.clock().UTC())
}
