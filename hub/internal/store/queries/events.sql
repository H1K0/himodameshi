-- name: ListEvents :many
-- Журнал команды от новых записей к старым. Фильтры те же, что в CountEvents.
-- Кабели и тесты могут быть удалены. Их ID берутся из записи события.
SELECT sqlc.embed(e),
       actor.nickname AS actor_nickname, actor.deleted_at AS actor_deleted_at,
       subject.nickname AS subject_nickname, subject.deleted_at AS subject_deleted_at
FROM audit_events e
JOIN users actor ON actor.id = e.actor_id
LEFT JOIN users subject ON subject.id = e.subject_user_id
WHERE e.team_id = @team_id
  AND (sqlc.narg('event')::text IS NULL OR e.event = sqlc.narg('event')::text)
  AND (sqlc.narg('actor_id')::uuid IS NULL OR e.actor_id = sqlc.narg('actor_id')::uuid)
  AND (sqlc.narg('cable_id')::uuid IS NULL OR e.cable_id = sqlc.narg('cable_id')::uuid)
ORDER BY e.created_at DESC, e.id DESC
LIMIT @page_limit::bigint OFFSET @page_offset::bigint;

-- name: CountEvents :one
-- Те же фильтры, что в ListEvents.
SELECT count(*)
FROM audit_events e
WHERE e.team_id = @team_id
  AND (sqlc.narg('event')::text IS NULL OR e.event = sqlc.narg('event')::text)
  AND (sqlc.narg('actor_id')::uuid IS NULL OR e.actor_id = sqlc.narg('actor_id')::uuid)
  AND (sqlc.narg('cable_id')::uuid IS NULL OR e.cable_id = sqlc.narg('cable_id')::uuid);
