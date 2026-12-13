// Package config загружает конфигурацию сервера из переменных окружения.
package config

import (
	"encoding/json"
	"fmt"
	"regexp"

	"github.com/caarlos0/env/v11"
)

var versionRe = regexp.MustCompile(`^\d+(\.\d+){0,2}$`)

// Config задаёт параметры запуска и работы HTTP-сервера Hub.
type Config struct {
	// DatabaseURL — строка подключения к PostgreSQL для запросов и миграций.
	DatabaseURL string `env:"DATABASE_URL,required,notEmpty"`
	// Addr — локальный адрес прослушивания HTTP.
	Addr string `env:"HUB_ADDR" envDefault:":8080"`
	// PublicURL — внешний адрес Hub для проверки Origin веб-запросов (ADR-022).
	PublicURL string `env:"PUBLIC_URL,required,notEmpty"`
	// TelegramBotToken — токен бота для проверки подписи Telegram Login Widget.
	TelegramBotToken string `env:"TELEGRAM_BOT_TOKEN"`
	// MinAppVersion задаёт нижнюю границу для X-App-Version. Пустая строка отключает проверку.
	MinAppVersion string `env:"MIN_APP_VERSION"`
	// TrustedProxies — адреса и подсети прокси, от которых принимается X-Forwarded-For (ADR-017).
	TrustedProxies []string `env:"TRUSTED_PROXIES" envSeparator:","`
	// Plans — лимиты тарифов по ключу из teams.plan (HUB-3).
	Plans Plans `env:"PLANS" envDefault:"{\"free\":{\"max_members\":5}}"`
	// StaticDir — каталог собранного веба (ADR-015). Пустое значение отключает раздачу файлов.
	StaticDir string `env:"STATIC_DIR"`
}

// FreePlan — тариф по умолчанию. Его лимиты применяются и к неизвестному ключу.
const FreePlan = "free"

// Plan хранит лимиты команды на одном тарифе (HUB-3).
type Plan struct {
	// MaxMembers ограничивает размер команды с учётом владельца.
	MaxMembers int `json:"max_members"`
}

// Plans сопоставляет ключ тарифа из teams.plan с его лимитами.
type Plans map[string]Plan

// UnmarshalText читает JSON-объект тарифов из переменной PLANS.
func (p *Plans) UnmarshalText(text []byte) error {
	// Декодируем в обычную карту, чтобы json.Unmarshal принял объект.
	var plans map[string]Plan
	if err := json.Unmarshal(text, &plans); err != nil {
		return err
	}
	*p = plans
	return nil
}

// Load загружает настройки из окружения и проверяет наличие тарифа free и формат MIN_APP_VERSION.
func Load() (Config, error) {
	cfg, err := env.ParseAs[Config]()
	if err != nil {
		return Config{}, err
	}
	if _, ok := cfg.Plans[FreePlan]; !ok {
		return Config{}, fmt.Errorf("PLANS: no %q plan", FreePlan)
	}
	if cfg.MinAppVersion != "" && !versionRe.MatchString(cfg.MinAppVersion) {
		return Config{}, fmt.Errorf("MIN_APP_VERSION: invalid version %q", cfg.MinAppVersion)
	}
	return cfg, nil
}
