package server

import (
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
)

type eventAttrs struct {
	event       string
	actor       uuid.UUID
	cable, test *uuid.UUID
	subject     *uuid.UUID
	details     string
	createdAt   time.Time
}

// addEvent создаёт запись журнала в БД с заданным временем.
func (e *testEnv) addEvent(teamID uuid.UUID, attrs eventAttrs) {
	e.t.Helper()
	if attrs.details == "" {
		attrs.details = "{}"
	}
	e.exec(`INSERT INTO audit_events (team_id, actor_id, event, cable_id, test_id, subject_user_id, details, created_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
		teamID, attrs.actor, attrs.event, attrs.cable, attrs.test, attrs.subject, attrs.details, attrs.createdAt)
}

func eventNames(t *testing.T, r response) []string {
	t.Helper()
	names := []string{}
	for _, item := range items(t, r) {
		names = append(names, item["event"].(string))
	}
	return names
}

func wantEvents(t *testing.T, r response, total int, want ...string) {
	t.Helper()
	if got := eventNames(t, r); strings.Join(got, ",") != strings.Join(want, ",") {
		t.Errorf("события = %v, ожидались %v", got, want)
	}
	if got := r.json(t)["total"]; got != float64(total) {
		t.Errorf("total = %v, ожидался %d", got, total)
	}
}

func TestEventRoutesRequireSession(t *testing.T) {
	e := newEnv(t)
	e.do(http.MethodGet, teamPath(uuid.New(), "/events"), nil).wantProblem(t, http.StatusUnauthorized, "unauthorized")
}

func TestListEventsAccess(t *testing.T) {
	e := newEnv(t)
	owner, token := e.register("owner")
	member, memberToken := e.register("member")
	_, stranger := e.register("stranger")
	teamID := e.addTeam(token)
	e.addMember(teamID, member)
	e.addEvent(teamID, eventAttrs{event: "member.joined", actor: member, subject: &member, createdAt: time.Now()})

	e.do(http.MethodGet, teamPath(teamID, "/events"), nil, bearer(stranger)).wantProblem(t, http.StatusForbidden, "no_team_access")
	e.do(http.MethodGet, teamPath(uuid.New(), "/events"), nil, bearer(token)).wantProblem(t, http.StatusForbidden, "no_team_access")

	// Журнал доступен любому участнику, не только владельцу.
	wantEvents(t, e.do(http.MethodGet, teamPath(teamID, "/events"), nil, bearer(memberToken)), 1, "member.joined")
	wantEvents(t, e.do(http.MethodGet, teamPath(e.personalTeam(owner), "/events"), nil, bearer(token)), 0)

	e.do(http.MethodDelete, teamPath(teamID), nil, bearer(token)).wantStatus(t, http.StatusNoContent)
	e.do(http.MethodGet, teamPath(teamID, "/events"), nil, bearer(token)).wantProblem(t, http.StatusForbidden, "no_team_access")
}

func TestListEvents(t *testing.T) {
	e := newEnv(t)
	owner, token := e.register("owner")
	member, memberToken := e.register("member")
	gone, _ := e.register("gone")
	teamID := e.addTeam(token)
	e.addMember(teamID, member)
	cableID := e.addCable(teamID, owner, cableAttrs{})

	// Запись, сделанная обработчиком, видна в журнале.
	e.do(http.MethodPost, cablePath(cableID, "/archive"), nil, bearer(memberToken)).wantStatus(t, http.StatusOK)
	r := e.do(http.MethodGet, teamPath(teamID, "/events"), nil, bearer(token))
	got := items(t, r)
	if len(got) != 1 {
		t.Fatalf("items = %v", got)
	}
	v := got[0]
	actor := v["actor"].(map[string]any)
	details := v["details"].(map[string]any)
	createdAt, _ := v["created_at"].(string)
	if v["event"] != "cable.archived" || actor["id"] != member.String() || actor["nickname"] != "member" ||
		v["cable_id"] != cableID.String() || details["name"] != "XLR 5 м" || !strings.HasSuffix(createdAt, "Z") {
		t.Errorf("запись = %s", r.body)
	}
	for _, field := range []string{"test_id", "subject_user"} {
		if value, present := v[field]; !present || value != nil {
			t.Errorf("%s должен присутствовать и быть null: %s", field, r.body)
		}
	}
	if _, ok := v["id"].(float64); !ok {
		t.Errorf("id = %v", v["id"])
	}

	// У обезличенных пользователей ник скрыт; пустые details — объект.
	e.addEvent(teamID, eventAttrs{event: "member.removed", actor: gone, subject: &gone, createdAt: time.Now().Add(time.Hour)})
	e.exec("UPDATE users SET deleted_at = now() WHERE id = $1", gone)
	v = items(t, e.do(http.MethodGet, teamPath(teamID, "/events"), nil, bearer(token)))[0]
	for _, field := range []string{"actor", "subject_user"} {
		ref := v[field].(map[string]any)
		if nickname, present := ref["nickname"]; !present || nickname != nil || ref["id"] != gone.String() {
			t.Errorf("%s = %v", field, ref)
		}
	}
	if details, ok := v["details"].(map[string]any); !ok || len(details) != 0 {
		t.Errorf("details = %v", v["details"])
	}
}

func TestListEventsFiltersAndPages(t *testing.T) {
	e := newEnv(t)
	owner, token := e.register("owner")
	member, _ := e.register("member")
	teamID := e.addTeam(token)
	e.addMember(teamID, member)
	cableID, otherCable := uuid.New(), uuid.New()
	base := time.Date(2026, 10, 19, 9, 0, 0, 0, time.UTC)

	e.addEvent(teamID, eventAttrs{event: "member.joined", actor: member, subject: &member, createdAt: base})
	e.addEvent(teamID, eventAttrs{event: "cable.created", actor: owner, cable: &cableID, createdAt: base.Add(time.Minute)})
	e.addEvent(teamID, eventAttrs{event: "cable.updated", actor: member, cable: &cableID, createdAt: base.Add(2 * time.Minute)})
	e.addEvent(teamID, eventAttrs{event: "cable.created", actor: member, cable: &otherCable, createdAt: base.Add(3 * time.Minute)})
	// Записи одной транзакции имеют одно время — порядок между ними по ID.
	e.addEvent(teamID, eventAttrs{event: "cable.deleted", actor: owner, cable: &cableID, createdAt: base.Add(4 * time.Minute)})
	e.addEvent(teamID, eventAttrs{event: "team.updated", actor: owner, createdAt: base.Add(4 * time.Minute)})
	// Журнал другой команды не попадает в выдачу.
	e.addEvent(e.personalTeam(owner), eventAttrs{event: "cable.created", actor: owner, cable: &cableID, createdAt: base})

	list := func(query string) response {
		return e.do(http.MethodGet, teamPath(teamID, "/events"+query), nil, bearer(token))
	}
	wantEvents(t, list(""), 6, "team.updated", "cable.deleted", "cable.created", "cable.updated", "cable.created", "member.joined")
	wantEvents(t, list("?event=cable.created"), 2, "cable.created", "cable.created")
	wantEvents(t, list("?actor_id="+member.String()), 3, "cable.created", "cable.updated", "member.joined")
	wantEvents(t, list("?cable_id="+cableID.String()), 3, "cable.deleted", "cable.updated", "cable.created")
	wantEvents(t, list("?cable_id="+cableID.String()+"&actor_id="+owner.String()), 2, "cable.deleted", "cable.created")
	wantEvents(t, list("?event=team.deleted"), 0)

	wantEvents(t, list("?limit=2&offset=1"), 6, "cable.deleted", "cable.created")
	wantEvents(t, list("?offset=10"), 6)
}

func TestListEventsValidation(t *testing.T) {
	e := newEnv(t)
	_, token := e.register("owner")
	teamID := e.addTeam(token)

	tests := []struct{ name, query, field string }{
		{"длинный тип события", "event=" + strings.Repeat("a", eventFilterMaxLen+1), "event"},
		{"нулевой байт в типе события", "event=a%00b", "event"},
		{"limit 0", "limit=0", "limit"},
		{"limit больше 100", "limit=101", "limit"},
		{"отрицательный offset", "offset=-1", "offset"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			r := e.do(http.MethodGet, teamPath(teamID, "/events?"+tt.query), nil, bearer(token))
			r.wantProblem(t, http.StatusBadRequest, "validation_error")
			if errs := r.json(t)["errors"].([]any); errs[0].(map[string]any)["field"] != tt.field {
				t.Errorf("errors = %v, ожидалось поле %q", errs, tt.field)
			}
		})
	}
	for _, query := range []string{"actor_id=vlad", "cable_id=vlad", "limit=x"} {
		e.do(http.MethodGet, teamPath(teamID, "/events?"+query), nil, bearer(token)).
			wantProblem(t, http.StatusBadRequest, "validation_error")
	}
}
