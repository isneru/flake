package main

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"sort"
	"strings"
	"time"

	"go.mau.fi/whatsmeow/proto/waE2E"
	"go.mau.fi/whatsmeow/types"
	"google.golang.org/protobuf/proto"
)

type last struct {
	Me      bool   `json:"me"`
	Who     string `json:"who"`
	Kind    string `json:"kind"`
	Text    string `json:"text"`
	Deleted bool   `json:"deleted"`
}

type chatRow struct {
	JID      string `json:"jid"`
	Name     string `json:"name"`
	Group    bool   `json:"group"`
	Unread   int    `json:"unread"`
	TS       int64  `json:"ts"`
	Muted    bool   `json:"muted"`
	Pinned   bool   `json:"pinned"`
	Archived bool   `json:"archived"`
	Last     *last  `json:"last"`
	Avatar   string `json:"avatar"`
	Typing   string `json:"typing"`
	Online   bool   `json:"online"`
	Seen     int64  `json:"seen"`
}

type reaction struct {
	Emoji string `json:"e"`
	Count int    `json:"n"`
	Me    bool   `json:"me"`
	Who   string `json:"who"`
}

type quote struct {
	Who  string `json:"who"`
	Text string `json:"text"`
}

type messageRow struct {
	ID      string     `json:"id"`
	Me      bool       `json:"me"`
	Who     string     `json:"who"`
	TS      int64      `json:"ts"`
	Kind    string     `json:"kind"`
	Text    string     `json:"text"`
	File    string     `json:"file"`
	Name    string     `json:"name"`
	Mime    string     `json:"mime"`
	Size    int64      `json:"size"`
	Status  string     `json:"status"`
	Edited  bool       `json:"edited"`
	Deleted bool       `json:"deleted"`
	Quote   *quote     `json:"quote"`
	Thumb   string     `json:"thumb"`
	Width   uint32     `json:"w"`
	Height  uint32     `json:"h"`
	Secs    uint32     `json:"secs"`
	Wave    []int      `json:"wave"`
	From    string     `json:"from"`
	Avatar  string     `json:"avatar"`
	Reacts  []reaction `json:"reacts"`
}

func (a *App) flusher(ctx context.Context) {
	for range a.kick {
		time.Sleep(40 * time.Millisecond)
		a.flush(ctx)
	}
}

func (a *App) flush(ctx context.Context) {
	a.mu.Lock()
	dirty := a.dirty
	list := a.listDirty
	state := a.state
	a.dirty = map[string]bool{}
	a.listDirty = false
	a.mu.Unlock()
	for chat := range dirty {
		a.prune(chat)
		if err := a.writeChat(ctx, chat); err != nil {
			fmt.Fprintf(os.Stderr, "write %s: %v\n", chat, err)
		}
	}
	if list {
		if err := a.writeList(ctx, state); err != nil {
			fmt.Fprintf(os.Stderr, "write chats: %v\n", err)
		}
	}
}

func writeJSON(path string, value any) error {
	data, err := json.Marshal(value)
	if err != nil {
		return err
	}
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, data, 0o600); err != nil {
		return err
	}
	return os.Rename(tmp, path)
}

func (a *App) writeList(ctx context.Context, state string) error {
	rows, err := a.db.Query(`SELECT jid, name, unread, ts FROM chats
		WHERE EXISTS (SELECT 1 FROM messages WHERE messages.chat = chats.jid)`)
	if err != nil {
		return err
	}
	chats := []chatRow{}
	for rows.Next() {
		var c chatRow
		if err := rows.Scan(&c.JID, &c.Name, &c.Unread, &c.TS); err != nil {
			rows.Close()
			return err
		}
		chats = append(chats, c)
	}
	rows.Close()
	for i := range chats {
		c := &chats[i]
		jid, _ := types.ParseJID(c.JID)
		c.Group = jid.Server == types.GroupServer
		if c.Name == "" || !c.Group {
			c.Name = a.nameOf(ctx, jid)
		}
		c.Avatar = a.avatar(jid, "")
		c.Typing = a.typingIn(ctx, jid)
		if !c.Group {
			c.Online, c.Seen = a.lastSeen(jid)
		}
		if settings, err := a.cli.Store.ChatSettings.GetChatSettings(ctx, jid); err == nil {
			c.Muted = settings.MutedUntil.After(time.Now())
			c.Pinned = settings.Pinned
			c.Archived = settings.Archived
		}
		var l last
		var sender, mentions string
		err := a.db.QueryRow(`SELECT from_me, sender, kind, text, file_name, deleted, mentions FROM messages
			WHERE chat = ? ORDER BY ts DESC LIMIT 1`, c.JID).Scan(&l.Me, &sender, &l.Kind, &l.Text, new(string), &l.Deleted, &mentions)
		if err == nil {
			l.Text = named(l.Text, mentions, a.nameFor(ctx))
			if c.Group && !l.Me {
				who, _ := types.ParseJID(sender)
				l.Who = a.nameOf(ctx, who)
			}
			c.Last = &l
		}
		c.TS *= 1000
	}
	sort.SliceStable(chats, func(i, j int) bool {
		if chats[i].Pinned != chats[j].Pinned {
			return chats[i].Pinned
		}
		return chats[i].TS > chats[j].TS
	})
	me, meAvatar := "", ""
	if a.cli.Store.ID != nil {
		me = "+" + a.cli.Store.ID.User
		meAvatar = a.avatar(a.cli.Store.ID.ToNonAD(), "")
	}
	return writeJSON(filepath.Join(stateDir, "chats.json"), map[string]any{
		"state":    state,
		"me":       me,
		"meAvatar": meAvatar,
		"updated":  time.Now().UnixMilli(),
		"chats":    chats,
	})
}

func (a *App) writeChat(ctx context.Context, chat string) error {
	rows, err := a.db.Query(`SELECT id, from_me, sender, ts, kind, text, path, file_name, mime, size,
			status, edited, deleted, quote_sender, quote_text, raw, mentions
		FROM messages WHERE chat = ? ORDER BY ts DESC LIMIT ?`, chat, keep)
	if err != nil {
		return err
	}
	defer rows.Close()
	jid, _ := types.ParseJID(chat)
	group := jid.Server == types.GroupServer
	names := map[string]string{}
	name := func(s string) string {
		if s == "" {
			return ""
		}
		if n, ok := names[s]; ok {
			return n
		}
		who, _ := types.ParseJID(s)
		names[s] = a.nameOf(ctx, a.normalize(ctx, who))
		return names[s]
	}
	avatars := map[string]string{}
	avatarOf := func(s string) string {
		if p, ok := avatars[s]; ok {
			return p
		}
		who, _ := types.ParseJID(s)
		avatars[s] = a.avatar(a.normalize(ctx, who), chat)
		return avatars[s]
	}
	reacts, err := a.reactionsIn(chat, name)
	if err != nil {
		return err
	}
	messages := []messageRow{}
	for rows.Next() {
		var m messageRow
		var sender, quoteSender, quoteText, mentions string
		var raw []byte
		if err := rows.Scan(&m.ID, &m.Me, &sender, &m.TS, &m.Kind, &m.Text, &m.File, &m.Name, &m.Mime, &m.Size,
			&m.Status, &m.Edited, &m.Deleted, &quoteSender, &quoteText, &raw, &mentions); err != nil {
			return err
		}
		m.Text = named(m.Text, mentions, name)
		var wave []byte
		m.Thumb, m.Width, m.Height, m.Secs, wave = preview(m.Kind, raw)
		for _, v := range wave {
			m.Wave = append(m.Wave, int(v))
		}
		m.Reacts = reacts[m.ID]
		m.TS *= 1000
		if group && !m.Me {
			m.Who = name(sender)
			m.From = strings.Split(sender, "@")[0]
			m.Avatar = avatarOf(sender)
		}
		if m.File != "" {
			if _, err := os.Stat(m.File); err != nil {
				m.File = ""
			}
		}
		if quoteText != "" || quoteSender != "" {
			m.Quote = &quote{Who: name(quoteSender), Text: quoteText}
		}
		messages = append(messages, m)
	}
	for i, j := 0, len(messages)-1; i < j; i, j = i+1, j-1 {
		messages[i], messages[j] = messages[j], messages[i]
	}
	a.mu.Lock()
	members := a.members[chat]
	a.mu.Unlock()
	if members == nil {
		members = []member{}
	}
	return writeJSON(filepath.Join(stateDir, "chat", chat+".json"), map[string]any{
		"jid":      chat,
		"name":     a.nameOf(ctx, jid),
		"group":    group,
		"members":  members,
		"messages": messages,
	})
}

func preview(kind string, raw []byte) (string, uint32, uint32, uint32, []byte) {
	if raw == nil || (kind != "image" && kind != "video" && kind != "audio") {
		return "", 0, 0, 0, nil
	}
	msg := &waE2E.Message{}
	if proto.Unmarshal(raw, msg) != nil {
		return "", 0, 0, 0, nil
	}
	if kind == "audio" {
		return "", 0, 0, msg.GetAudioMessage().GetSeconds(), msg.GetAudioMessage().GetWaveform()
	}
	thumb, w, h, secs := msg.GetImageMessage().GetJPEGThumbnail(), msg.GetImageMessage().GetWidth(), msg.GetImageMessage().GetHeight(), uint32(0)
	if kind == "video" {
		v := msg.GetVideoMessage()
		thumb, w, h, secs = v.GetJPEGThumbnail(), v.GetWidth(), v.GetHeight(), v.GetSeconds()
	}
	if len(thumb) == 0 {
		return "", w, h, secs, nil
	}
	return "data:image/jpeg;base64," + base64.StdEncoding.EncodeToString(thumb), w, h, secs, nil
}

func (a *App) reactionsIn(chat string, name func(string) string) (map[string][]reaction, error) {
	rows, err := a.db.Query(`SELECT msg, sender, emoji FROM reactions WHERE chat = ? ORDER BY ts`, chat)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[string][]reaction{}
	for rows.Next() {
		var msg, sender, emoji string
		if err := rows.Scan(&msg, &sender, &emoji); err != nil {
			return nil, err
		}
		jid, _ := types.ParseJID(sender)
		me := a.self(jid)
		who := name(sender)
		list := out[msg]
		i := slices.IndexFunc(list, func(r reaction) bool { return r.Emoji == emoji })
		if i < 0 {
			list = append(list, reaction{Emoji: emoji})
			i = len(list) - 1
		}
		list[i].Count++
		list[i].Me = list[i].Me || me
		if list[i].Who != "" {
			list[i].Who += ", "
		}
		list[i].Who += who
		out[msg] = list
	}
	for msg, list := range out {
		sort.SliceStable(list, func(i, j int) bool { return list[i].Count > list[j].Count })
		out[msg] = list
	}
	return out, nil
}
