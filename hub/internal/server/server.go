// Package server реализует контракт HTTP API Himo Hub и при заданном STATIC_DIR раздаёт веб.
package server

import (
	"context"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"

	"git.hakoniwa.ru/tech/himodameshi/hub/internal/api"
	"git.hakoniwa.ru/tech/himodameshi/hub/internal/config"
	"git.hakoniwa.ru/tech/himodameshi/hub/internal/store"
)

const defaultPingTimeout = 2 * time.Second

// Pinger проверяет соединение с БД.
type Pinger interface {
	// Ping проверяет доступность БД с ограничением времени из контекста.
	Ping(ctx context.Context) error
}

// DB — операции пула, нужные Hub для запросов sqlc, транзакций и проверки доступности БД.
type DB interface {
	Pinger
	store.DBTX
	// Begin открывает транзакцию с настройками по умолчанию для операций записи.
	Begin(ctx context.Context) (pgx.Tx, error)
	// BeginTx позволяет pull читать данные и курсор из одного снимка БД.
	BeginTx(ctx context.Context, txOptions pgx.TxOptions) (pgx.Tx, error)
}

// Server связывает обработчики из контракта OpenAPI с запросами sqlc и настройками Hub.
type Server struct {
	db          DB
	q           *store.Queries
	cfg         config.Config
	publicURL   string
	log         *slog.Logger
	pingTimeout time.Duration
	limiter     *rateLimiter
	now         func() time.Time // Позволяет тестам управлять временем истечения.
}

// New создаёт сервер с логированием по request_id и ограничителем попыток входа.
func New(db DB, cfg config.Config, log *slog.Logger) *Server {
	return &Server{
		db:          db,
		q:           store.New(db),
		cfg:         cfg,
		publicURL:   strings.TrimRight(cfg.PublicURL, "/"),
		log:         slog.New(requestLogHandler{log.Handler()}),
		pingTimeout: defaultPingTimeout,
		limiter:     newRateLimiter(authAttemptsLimit, authAttemptsPeriod),
		now:         time.Now,
	}
}

// Handler собирает цепочку middleware и регистрирует маршруты из контракта OpenAPI.
// При заданном STATIC_DIR подключает также веб и страницу документации API.
func (s *Server) Handler() (http.Handler, error) {
	r := gin.New()
	// Обработчики получают *gin.Context как context.Context; без этого он не отменяется с запросом.
	r.ContextWithFallback = true
	if err := r.SetTrustedProxies(s.cfg.TrustedProxies); err != nil {
		return nil, err
	}
	// Логирование охватывает весь запрос, включая ошибки версии и авторизации.
	r.Use(s.logRequest, gin.CustomRecoveryWithWriter(nil, s.recoverRequest), s.handleErrors, s.checkAppVersion)

	// Строгий обработчик передаёт методам Server типизированные запросы и записывает их ответы.
	strict := api.NewStrictHandler(s, []api.StrictMiddlewareFunc{s.limitAuthAttempts})
	api.RegisterHandlersWithOptions(r, strict, api.GinServerOptions{
		Middlewares: []api.MiddlewareFunc{s.authenticate},
		// Параметры адреса разбирает сгенерированный код; без этого ошибка уйдёт не в формате RFC 9457.
		ErrorHandler: func(c *gin.Context, _ error, _ int) {
			abortWithProblem(c, validationError(api.FieldError{Field: "params", Message: "некорректное значение параметра"}))
		},
	})
	if s.cfg.StaticDir != "" {
		r.Match([]string{http.MethodGet, http.MethodHead}, "/docs", s.serveDocs)
		r.NoRoute(s.serveStatic)
	}
	return r, nil
}

// Health отвечает 200, если БД доступна, и 503, если нет.
func (s *Server) Health(ctx context.Context, _ api.HealthRequestObject) (api.HealthResponseObject, error) {
	ctx, cancel := context.WithTimeout(ctx, s.pingTimeout)
	defer cancel()

	if err := s.db.Ping(ctx); err != nil {
		s.log.ErrorContext(ctx, "database is unavailable", "error", err)
		return api.Health503JSONResponse{Status: api.Unavailable}, nil
	}
	return api.Health200JSONResponse{Status: api.Ok}, nil
}
