package server

import (
	"context"
	"fmt"
	"log/slog"
	"net/http"
	"regexp"
	"runtime/debug"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
)

const requestIDHeader = "X-Request-ID"

var requestIDPattern = regexp.MustCompile(`^[A-Za-z0-9._-]{1,64}$`)

type requestIDKey struct{}

// requestLogHandler связывает записи обработчиков с итоговой записью о запросе.
type requestLogHandler struct {
	slog.Handler
}

// Handle добавляет request_id из контекста и передаёт запись основному обработчику.
func (h requestLogHandler) Handle(ctx context.Context, record slog.Record) error {
	if id, ok := ctx.Value(requestIDKey{}).(string); ok {
		record.AddAttrs(slog.String("request_id", id))
	}
	return h.Handler.Handle(ctx, record)
}

// WithAttrs сохраняет поддержку request_id у логгеров с дополнительными атрибутами.
func (h requestLogHandler) WithAttrs(attrs []slog.Attr) slog.Handler {
	return requestLogHandler{h.Handler.WithAttrs(attrs)}
}

// WithGroup сохраняет поддержку request_id при создании группы атрибутов.
func (h requestLogHandler) WithGroup(name string) slog.Handler {
	return requestLogHandler{h.Handler.WithGroup(name)}
}

// logRequest публикует request_id в заголовке и контексте. Итог пишет после выполнения
// обработчиков, когда известны статус, длительность и пользователь.
func (s *Server) logRequest(c *gin.Context) {
	started := time.Now()
	id := c.GetHeader(requestIDHeader)
	if !requestIDPattern.MatchString(id) {
		id = uuid.NewString()
	}
	ctx := context.WithValue(c.Request.Context(), requestIDKey{}, id)
	c.Request = c.Request.WithContext(ctx)
	c.Header(requestIDHeader, id)

	c.Next()

	status := c.Writer.Status()
	level := slog.LevelInfo
	switch {
	case status >= http.StatusInternalServerError:
		level = slog.LevelError
	case status >= http.StatusBadRequest:
		level = slog.LevelWarn
	}

	// Шаблон маршрута не содержит токенов из параметров пути или строки запроса.
	attrs := []slog.Attr{
		slog.String("method", c.Request.Method),
		slog.String("route", c.FullPath()),
		slog.Int("status", status),
		slog.Int64("duration_ms", time.Since(started).Milliseconds()),
	}
	if session := sessionFrom(c); session != nil {
		attrs = append(attrs, slog.String("user_id", session.user.ID.String()))
	}
	s.log.LogAttrs(ctx, level, "request completed", attrs...)
}

func (s *Server) recoverRequest(c *gin.Context, recovered any) {
	// Значение паники может содержать данные запроса.
	s.log.ErrorContext(c, "panic while handling request", "panic_type", fmt.Sprintf("%T", recovered),
		"stack", string(debug.Stack()))
	c.AbortWithStatus(http.StatusInternalServerError)
}
