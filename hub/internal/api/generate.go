// Package api содержит типы запросов и ответов и маршруты Gin, сгенерированные из contracts/openapi.yaml.
package api

//go:generate go run github.com/oapi-codegen/oapi-codegen/v2/cmd/oapi-codegen@v2.4.1 -config oapi-codegen.yaml ../../../contracts/openapi.yaml
