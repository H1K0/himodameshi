package server

import (
	"bytes"
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"

	"git.hakoniwa.ru/tech/himodameshi/hub/internal/config"
)

type requestLog struct {
	Time       time.Time `json:"time"`
	Level      string    `json:"level"`
	Message    string    `json:"msg"`
	RequestID  string    `json:"request_id"`
	Method     string    `json:"method"`
	Route      string    `json:"route"`
	Status     int       `json:"status"`
	DurationMS *int64    `json:"duration_ms"`
	UserID     string    `json:"user_id"`
}

func TestRequestLogging(t *testing.T) {
	gin.SetMode(gin.TestMode)
	tests := []struct {
		name      string
		id        string
		ping      pingerFunc
		status    int
		reuseID   bool
		detailLog string
	}{
		{
			name:   "запрос без ID",
			ping:   func(context.Context) error { return nil },
			status: http.StatusOK,
		},
		{
			name: "таймаут БД с переданным ID",
			id:   "probe-01",
			ping: func(ctx context.Context) error {
				<-ctx.Done()
				return ctx.Err()
			},
			status:    http.StatusServiceUnavailable,
			reuseID:   true,
			detailLog: "database is unavailable",
		},
		{
			name:      "паника с недопустимым ID",
			id:        "invalid/request",
			ping:      func(context.Context) error { panic("private panic value") },
			status:    http.StatusInternalServerError,
			detailLog: "panic while handling request",
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var logs bytes.Buffer
			s := New(pingOnlyDB{pingerFunc: tt.ping}, config.Config{}, slog.New(slog.NewJSONHandler(&logs, nil)))
			s.pingTimeout = 10 * time.Millisecond
			handler, err := s.Handler()
			if err != nil {
				t.Fatal(err)
			}
			rec := httptest.NewRecorder()
			req := httptest.NewRequest(http.MethodGet, "/health", nil)
			req.Header.Set(requestIDHeader, tt.id)
			handler.ServeHTTP(rec, req)

			id := rec.Header().Get(requestIDHeader)
			if tt.reuseID {
				if id != tt.id {
					t.Fatalf("ID ответа = %q, ожидался %q", id, tt.id)
				}
			} else if _, err := uuid.Parse(id); err != nil {
				t.Fatalf("сервер не выдал UUID: %q", id)
			}
			if rec.Code != tt.status {
				t.Fatalf("HTTP-статус = %d, ожидался %d", rec.Code, tt.status)
			}

			if strings.Contains(logs.String(), "private panic value") {
				t.Error("лог содержит значение паники")
			}
			decoder := json.NewDecoder(&logs)
			if tt.detailLog != "" {
				detail := readRequestLog(t, decoder)
				if detail.Message != tt.detailLog || detail.RequestID != id || detail.Level != "ERROR" {
					t.Errorf("лог ошибки = %+v, ожидался request_id %q", detail, id)
				}
			}
			entry := readRequestLog(t, decoder)
			wantLevel := "INFO"
			if tt.status >= http.StatusInternalServerError {
				wantLevel = "ERROR"
			}
			if entry.RequestID != id || entry.Status != tt.status || entry.Level != wantLevel ||
				entry.Message != "request completed" || entry.Method != http.MethodGet || entry.Route != "/health" ||
				entry.Time.IsZero() || entry.DurationMS == nil || entry.UserID != "" {
				t.Errorf("лог запроса = %+v, ожидался request_id %q", entry, id)
			}
		})
	}
}

func TestAuthenticatedRequestLogging(t *testing.T) {
	e := newEnv(t)
	userID, token := e.register("LoggingUser")
	var logs bytes.Buffer
	s := New(e.db, e.server.cfg, slog.New(slog.NewJSONHandler(&logs, nil)))
	var err error
	e.handler, err = s.Handler()
	if err != nil {
		t.Fatal(err)
	}

	missingCableID := uuid.NewString()
	path := "/api/v1/cables/" + missingCableID + "?token=query-marker"
	r := e.do(http.MethodGet, path, nil, bearer(token))
	r.wantStatus(t, http.StatusNotFound)
	for _, value := range []string{token, missingCableID, "query-marker"} {
		if strings.Contains(logs.String(), value) {
			t.Fatal("лог запроса содержит параметры запроса или токен")
		}
	}
	entry := readRequestLog(t, json.NewDecoder(&logs))
	if entry.Status != http.StatusNotFound || entry.Level != "WARN" ||
		entry.UserID != userID.String() || entry.Route != "/api/v1/cables/:cableId" ||
		entry.RequestID != r.header.Get(requestIDHeader) || entry.RequestID == "" {
		t.Errorf("лог запроса = %+v, ожидался user_id %s", entry, userID)
	}
}

func readRequestLog(t *testing.T, decoder *json.Decoder) requestLog {
	t.Helper()
	var entry requestLog
	if err := decoder.Decode(&entry); err != nil {
		t.Fatal(err)
	}
	return entry
}
