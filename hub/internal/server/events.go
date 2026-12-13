package server

import (
	"context"
	"encoding/json"
	"strings"
	"unicode/utf8"

	"git.hakoniwa.ru/tech/himodameshi/hub/internal/api"
	"git.hakoniwa.ru/tech/himodameshi/hub/internal/store"
)

const eventFilterMaxLen = 100

// ListEvents отдаёт участнику страницу журнала команды. Сначала идут новые события,
// при равном времени порядок определяется по убыванию ID.
func (s *Server) ListEvents(ctx context.Context, request api.ListEventsRequestObject) (api.ListEventsResponseObject, error) {
	params := request.Params
	_, limit, offset, fields := pageParams(nil, params.Limit, params.Offset)
	if params.Event != nil && (utf8.RuneCountInString(*params.Event) > eventFilterMaxLen || strings.ContainsRune(*params.Event, 0)) {
		fields = append(fields, api.FieldError{Field: "event", Message: "не длиннее 100 символов"})
	}
	if len(fields) > 0 {
		return nil, validationError(fields...)
	}
	if _, err := s.memberTeam(ctx, s.q, request.TeamId, sessionFrom(ctx).user.ID); err != nil {
		return nil, err
	}

	filter := store.CountEventsParams{
		TeamID:  request.TeamId,
		Event:   params.Event,
		ActorID: params.ActorId,
		CableID: params.CableId,
	}
	total, err := s.q.CountEvents(ctx, filter)
	if err != nil {
		return nil, err
	}
	rows, err := s.q.ListEvents(ctx, store.ListEventsParams{
		TeamID:     filter.TeamID,
		Event:      filter.Event,
		ActorID:    filter.ActorID,
		CableID:    filter.CableID,
		PageLimit:  limit,
		PageOffset: offset,
	})
	if err != nil {
		return nil, err
	}

	items := make([]api.AuditEvent, 0, len(rows))
	for _, row := range rows {
		event, err := toAPIEvent(row)
		if err != nil {
			return nil, err
		}
		items = append(items, event)
	}
	return api.ListEvents200JSONResponse{Items: items, Total: int(total)}, nil
}

// toAPIEvent декодирует детали события из JSON и скрывает ник обезличенного пользователя.
func toAPIEvent(row store.ListEventsRow) (api.AuditEvent, error) {
	e := row.AuditEvent
	result := api.AuditEvent{
		Id:        e.ID,
		Event:     e.Event,
		Actor:     api.UserRef{Id: e.ActorID},
		CableId:   e.CableID,
		TestId:    e.TestID,
		CreatedAt: e.CreatedAt.UTC(),
	}
	if err := json.Unmarshal(e.Details, &result.Details); err != nil {
		return api.AuditEvent{}, err
	}
	if row.ActorDeletedAt == nil {
		result.Actor.Nickname = &row.ActorNickname
	}
	if e.SubjectUserID != nil {
		result.SubjectUser = &api.UserRef{Id: *e.SubjectUserID}
		if row.SubjectDeletedAt == nil {
			result.SubjectUser.Nickname = row.SubjectNickname
		}
	}
	return result, nil
}
