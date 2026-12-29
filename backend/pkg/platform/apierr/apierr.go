// Package apierr is the single place domain/service errors get shaped into Connect codes plus a
// dzeroth.common.v1.ErrorDetail ("map errors to Connect codes at the handler boundary only").
// Services return *apierr.Error (or a plain wrapped error for truly unexpected
// failures); the error-mapping interceptor (see pkg/platform/mw) converts it to a *connect.Error
// exactly once, right at the handler boundary.
package apierr

import (
	"errors"
	"strings"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/durationpb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

// Error is a service-layer error carrying everything needed to answer the client safely.
type Error struct {
	Code       connect.Code
	Reason     commonv1.ErrorReason
	Message    string // safe to show to the end user
	Metadata   map[string]string
	RetryAfter time.Duration
	cause      error // wrapped for logs only; never sent to the client
}

func New(code connect.Code, reason commonv1.ErrorReason, message string) *Error {
	return &Error{Code: code, Reason: reason, Message: message}
}

func (e *Error) Error() string { return e.Message }

func (e *Error) Unwrap() error { return e.cause }

// WithCause attaches the underlying error for logs (never exposed to the client).
func (e *Error) WithCause(err error) *Error {
	e.cause = err
	return e
}

// WithMeta sets a single metadata key (field name for validation errors, quota name, etc.).
func (e *Error) WithMeta(key, value string) *Error {
	if e.Metadata == nil {
		e.Metadata = make(map[string]string, 1)
	}
	e.Metadata[key] = value
	return e
}

func (e *Error) WithRetryAfter(d time.Duration) *Error {
	e.RetryAfter = d
	return e
}

// Validation is a convenience constructor for the most common error shape.
func Validation(field, message string) *Error {
	return New(connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, message).WithMeta("field", field)
}

// SubscriptionRequired is the PERMISSION_DENIED answer for an action that needs an active Plus subscription the caller
// does not have (or that cannot be verified because billing is not configured). feature names the action ("articles",
// "scheduled_posts").
func SubscriptionRequired(feature string) *Error {
	return New(connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_SUBSCRIPTION_REQUIRED, "this needs a Plus subscription").WithMeta("feature", feature)
}

// ToConnect converts err into a *connect.Error with an attached ErrorDetail. Unknown errors (not built
// with this package) become CodeInternal with a generic message — internals are never leaked to clients.
func ToConnect(err error) *connect.Error {
	if err == nil {
		return nil
	}
	var existing *connect.Error
	if errors.As(err, &existing) {
		return existing
	}
	var ae *Error
	if errors.As(err, &ae) {
		detail := &commonv1.ErrorDetail{
			Reason:   ae.Reason,
			Message:  ae.Message,
			Metadata: ae.Metadata,
		}
		if ae.RetryAfter > 0 {
			detail.RetryAfter = durationpb.New(ae.RetryAfter)
		}
		cerr := connect.NewError(ae.Code, errors.New(ae.Message))
		if d, derr := connect.NewErrorDetail(detail); derr == nil {
			cerr.AddDetail(d)
		}
		return cerr
	}
	return connect.NewError(connect.CodeInternal, errors.New("internal error"))
}

// ReasonOf is the ErrorReason an error from ToConnect carries, without its ERROR_REASON_ prefix; "" for nil or an error
// without one.
func ReasonOf(err *connect.Error) string {
	if err == nil {
		return ""
	}
	for _, d := range err.Details() {
		v, derr := d.Value()
		if derr != nil {
			continue
		}
		if detail, ok := v.(*commonv1.ErrorDetail); ok && detail.GetReason() != commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED {
			return strings.TrimPrefix(detail.GetReason().String(), "ERROR_REASON_")
		}
	}
	return ""
}
