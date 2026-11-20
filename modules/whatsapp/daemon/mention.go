package main

import (
	"context"
	"regexp"
	"slices"
	"strings"
	"unicode"
	"unicode/utf8"

	"go.mau.fi/whatsmeow/types"
)

type member struct {
	Name   string `json:"name"`
	Number string `json:"number"`
	jid    types.JID
}

var numberRe = regexp.MustCompile(`^\+?(\d{7,15})`)

func (a *App) loadMembers(ctx context.Context, chat types.JID) []member {
	members := []member{}
	if chat.Server != types.GroupServer {
		number := ""
		if chat.Server == types.DefaultUserServer {
			number = chat.User
		}
		members = append(members, member{Name: a.nameOf(ctx, chat), Number: number, jid: chat})
	} else {
		info, err := a.cli.GetGroupInfo(ctx, chat)
		if err != nil {
			return nil
		}
		for _, p := range info.Participants {
			if a.self(p.JID) || (!p.PhoneNumber.IsEmpty() && a.self(p.PhoneNumber)) {
				continue
			}
			pn := p.PhoneNumber
			if pn.IsEmpty() && p.JID.Server == types.DefaultUserServer {
				pn = p.JID
			}
			members = append(members, member{Name: a.nameOf(ctx, a.normalize(ctx, p.JID)), Number: pn.User, jid: p.JID.ToNonAD()})
		}
		slices.SortFunc(members, func(x, y member) int {
			return strings.Compare(strings.ToLower(x.Name), strings.ToLower(y.Name))
		})
	}
	a.mu.Lock()
	a.members[chat.String()] = members
	a.mu.Unlock()
	a.touch(chat.String())
	return members
}

func (a *App) membersOf(ctx context.Context, chat types.JID) []member {
	a.mu.Lock()
	members, ok := a.members[chat.String()]
	a.mu.Unlock()
	if ok {
		return members
	}
	return a.loadMembers(ctx, chat)
}

func (a *App) mentions(ctx context.Context, chat types.JID, text string) (string, []string) {
	if !strings.Contains(text, "@") {
		return text, nil
	}
	members := slices.Clone(a.membersOf(ctx, chat))
	slices.SortStableFunc(members, func(x, y member) int { return len(y.Name) - len(x.Name) })
	var out strings.Builder
	var jids []string
	i := 0
	for {
		j := strings.IndexByte(text[i:], '@')
		if j < 0 {
			break
		}
		j += i
		out.WriteString(text[i:j])
		prev, _ := utf8.DecodeLastRuneInString(text[:j])
		jid, n := types.EmptyJID, 0
		if j == 0 || unicode.IsSpace(prev) || unicode.IsPunct(prev) {
			jid, n = match(members, text[j+1:])
		}
		if n == 0 {
			out.WriteByte('@')
			i = j + 1
			continue
		}
		out.WriteString("@" + jid.User)
		if !slices.Contains(jids, jid.String()) {
			jids = append(jids, jid.String())
		}
		i = j + 1 + n
	}
	out.WriteString(text[i:])
	return out.String(), jids
}

func match(members []member, rest string) (types.JID, int) {
	for _, m := range members {
		n := len(m.Name)
		if n > 0 && len(rest) >= n && strings.EqualFold(rest[:n], m.Name) && boundary(rest[n:]) {
			return m.jid, n
		}
	}
	loc := numberRe.FindStringSubmatchIndex(rest)
	if loc == nil || !boundary(rest[loc[1]:]) {
		return types.EmptyJID, 0
	}
	digits := rest[loc[2]:loc[3]]
	for _, m := range members {
		if m.Number == digits {
			return m.jid, loc[1]
		}
	}
	return types.NewJID(digits, types.DefaultUserServer), loc[1]
}

func boundary(s string) bool {
	r, _ := utf8.DecodeRuneInString(s)
	return s == "" || !(unicode.IsLetter(r) || unicode.IsDigit(r))
}

func (a *App) nameFor(ctx context.Context) func(string) string {
	return func(s string) string {
		jid, _ := types.ParseJID(s)
		return a.nameOf(ctx, a.normalize(ctx, jid))
	}
}

func named(text, mentions string, name func(string) string) string {
	jids := []types.JID{}
	for _, s := range strings.Fields(mentions) {
		if jid, err := types.ParseJID(s); err == nil && jid.User != "" {
			jids = append(jids, jid)
		}
	}
	slices.SortFunc(jids, func(x, y types.JID) int { return len(y.User) - len(x.User) })
	for _, jid := range jids {
		text = strings.ReplaceAll(text, "@"+jid.User, "@"+name(jid.String()))
	}
	return text
}
