// Package store связывает SQL из internal/store/queries с PostgreSQL через sqlc.
// Один набор Queries работает с пулом или привязывается к транзакции через WithTx.
package store

//go:generate go run github.com/sqlc-dev/sqlc/cmd/sqlc@v1.27.0 generate -f ../../sqlc.yaml
