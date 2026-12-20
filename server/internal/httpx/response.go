package httpx

import (
	"net/http"

	"github.com/gin-gonic/gin"
)

const RequestIDContextKey = "request_id"
const RequestIDHeader = "X-Request-ID"

// Stable API error codes matching docs/02_ARCHITECTURE_SECURITY.md [A-06].
const (
	CodeValidationError    = "VALIDATION_ERROR"
	CodeUnauthorized       = "UNAUTHORIZED"
	CodeForbidden          = "FORBIDDEN"
	CodeNotFound           = "NOT_FOUND"
	CodeMethodNotAllowed   = "METHOD_NOT_ALLOWED"
	CodeConflict           = "CONFLICT"
	CodePayloadTooLarge    = "PAYLOAD_TOO_LARGE"
	CodeUnprocessable      = "UNPROCESSABLE_ENTITY"
	CodeTooManyRequests    = "TOO_MANY_REQUESTS"
	CodeInternalError      = "INTERNAL_ERROR"
	CodeServiceUnavailable = "SERVICE_UNAVAILABLE"
)

// Meta carries non-sensitive metadata included in every API response.
type Meta struct {
	RequestID string `json:"request_id"`
}

// SuccessResponse is the standard JSON success envelope.
type SuccessResponse struct {
	Data any  `json:"data"`
	Meta Meta `json:"meta"`
}

// ErrorDetail describes a client-safe error without stack traces or secret echoes.
type ErrorDetail struct {
	Code    string            `json:"code"`
	Message string            `json:"message"`
	Fields  map[string]string `json:"fields,omitempty"`
}

// ErrorResponse is the standard JSON error envelope.
type ErrorResponse struct {
	Error ErrorDetail `json:"error"`
	Meta  Meta        `json:"meta"`
}

// AppError represents a structured HTTP error suitable for centralized rendering.
type AppError struct {
	Status  int
	Code    string
	Message string
	Fields  map[string]string
}

func (e *AppError) Error() string {
	return e.Code + ": " + e.Message
}

// NewAppError constructs a safe client-facing error.
func NewAppError(status int, code, message string) *AppError {
	return &AppError{
		Status:  status,
		Code:    code,
		Message: message,
	}
}

// RequestID retrieves the request ID stored by middleware, if present.
func RequestID(c *gin.Context) string {
	if c == nil {
		return ""
	}
	if v, ok := c.Get(RequestIDContextKey); ok {
		if id, ok := v.(string); ok {
			return id
		}
	}
	return ""
}

// OK writes a standard success response envelope.
func OK(c *gin.Context, status int, data any) {
	c.JSON(status, SuccessResponse{
		Data: data,
		Meta: Meta{RequestID: RequestID(c)},
	})
}

// Error writes a standard centralized error response envelope.
func Error(c *gin.Context, status int, code, message string) {
	c.JSON(status, ErrorResponse{
		Error: ErrorDetail{
			Code:    code,
			Message: message,
		},
		Meta: Meta{RequestID: RequestID(c)},
	})
}

// ValidationError writes a 400 validation error envelope with optional field details.
func ValidationError(c *gin.Context, message string, fields map[string]string) {
	if message == "" {
		message = "Check the highlighted fields."
	}
	c.JSON(http.StatusBadRequest, ErrorResponse{
		Error: ErrorDetail{
			Code:    CodeValidationError,
			Message: message,
			Fields:  fields,
		},
		Meta: Meta{RequestID: RequestID(c)},
	})
}

// WriteAppError renders an AppError using the centralized error format.
func WriteAppError(c *gin.Context, err *AppError) {
	if err == nil {
		Error(c, http.StatusInternalServerError, CodeInternalError, "An unexpected error occurred.")
		return
	}
	c.JSON(err.Status, ErrorResponse{
		Error: ErrorDetail{
			Code:    err.Code,
			Message: err.Message,
			Fields:  err.Fields,
		},
		Meta: Meta{RequestID: RequestID(c)},
	})
}
