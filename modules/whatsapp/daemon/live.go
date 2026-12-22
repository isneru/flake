package main

import (
	"context"
	"errors"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"time"

	"go.mau.fi/whatsmeow"
	"go.mau.fi/whatsmeow/types"
	"go.mau.fi/whatsmeow/types/events"
)

const (
	typingFor    = 20 * time.Second
	availableFor = 90 * time.Second
)

type seen struct {
	online bool
	last   int64
}

type typist struct {
	audio bool
	until time.Time
}

type picRequest struct {
	jid  types.JID
	chat string
}

func (a *App) presence(ctx context.Context, e *events.Presence) {
	who := a.normalize(ctx, e.From).String()
	s := seen{online: !e.Unavailable}
	if !e.LastSeen.IsZero() {
		s.last = e.LastSeen.UnixMilli()
	}
	a.mu.Lock()
	a.seen[who] = s
	a.mu.Unlock()
	a.touch()
}

func (a *App) chatPresence(ctx context.Context, e *events.ChatPresence) {
	chat := a.normalize(ctx, e.Chat).String()
	sender := a.normalize(ctx, e.Sender).String()
	composing := e.State == types.ChatPresenceComposing
	a.mu.Lock()
	if composing {
		if a.typists[chat] == nil {
			a.typists[chat] = map[string]typist{}
		}
		a.typists[chat][sender] = typist{audio: e.Media == types.ChatPresenceMediaAudio, until: time.Now().Add(typingFor)}
	} else {
		delete(a.typists[chat], sender)
	}
	a.mu.Unlock()
	a.touch()
	if composing {
		time.AfterFunc(typingFor+time.Second, func() { a.touch() })
	}
}

func (a *App) stopTyping(chat, sender string) {
	a.mu.Lock()
	_, was := a.typists[chat][sender]
	delete(a.typists[chat], sender)
	a.mu.Unlock()
	if was {
		a.touch()
	}
}

func (a *App) typingIn(ctx context.Context, chat types.JID) string {
	now := time.Now()
	who := []string{}
	audio := false
	a.mu.Lock()
	for sender, t := range a.typists[chat.String()] {
		if now.After(t.until) {
			delete(a.typists[chat.String()], sender)
			continue
		}
		who = append(who, sender)
		audio = audio || t.audio
	}
	a.mu.Unlock()
	if len(who) == 0 {
		return ""
	}
	verb := "typing"
	if audio {
		verb = "recording audio"
	}
	if chat.Server != types.GroupServer {
		return verb + "…"
	}
	names := make([]string, 0, len(who))
	for _, s := range who {
		jid, _ := types.ParseJID(s)
		names = append(names, a.nameOf(ctx, jid))
	}
	sort.Strings(names)
	if len(names) == 1 {
		return names[0] + " is " + verb + "…"
	}
	return strings.Join(names, ", ") + " are " + verb + "…"
}

func (a *App) lastSeen(jid types.JID) (bool, int64) {
	a.mu.Lock()
	defer a.mu.Unlock()
	s := a.seen[jid.String()]
	return s.online, s.last
}

func (a *App) setAvailable(ctx context.Context, on bool, chat types.JID) error {
	a.mu.Lock()
	was := a.availableUntil.After(time.Now())
	a.availableUntil = time.Time{}
	if on {
		a.availableUntil = time.Now().Add(availableFor)
	}
	a.mu.Unlock()
	if on && !chat.IsEmpty() && chat.Server != types.GroupServer {
		go a.cli.SubscribePresence(context.Background(), chat)
	}
	if on == was {
		return nil
	}
	return a.sendPresence(ctx, on)
}

func (a *App) sendPresence(ctx context.Context, on bool) error {
	state := types.PresenceUnavailable
	if on {
		state = types.PresenceAvailable
	}
	err := a.cli.SendPresence(ctx, state)
	if errors.Is(err, whatsmeow.ErrNoPushName) {
		return nil
	}
	return err
}

func (a *App) watchPresence(ctx context.Context) {
	for range time.Tick(15 * time.Second) {
		a.mu.Lock()
		expired := !a.availableUntil.IsZero() && time.Now().After(a.availableUntil)
		if expired {
			a.availableUntil = time.Time{}
		}
		a.mu.Unlock()
		if expired {
			a.sendPresence(ctx, false)
		}
	}
}

func (a *App) reconnected(ctx context.Context) {
	a.mu.Lock()
	on := a.availableUntil.After(time.Now())
	a.mu.Unlock()
	a.sendPresence(ctx, on)
}

func (a *App) typing(ctx context.Context, chat types.JID, on bool) error {
	state := types.ChatPresencePaused
	if on {
		state = types.ChatPresenceComposing
	}
	return a.cli.SendChatPresence(ctx, chat, state, types.ChatPresenceMediaText)
}

func avatarPath(jid types.JID) string {
	return filepath.Join(mediaDir, "avatars", jid.User+".jpg")
}

func (a *App) avatar(jid types.JID, chat string) string {
	path := avatarPath(jid)
	if info, err := os.Stat(path); err == nil {
		return path + "?v=" + strconv.FormatInt(info.ModTime().UnixNano(), 36)
	}
	a.mu.Lock()
	_, asked := a.pics[jid.String()]
	if !asked {
		a.pics[jid.String()] = ""
	}
	a.mu.Unlock()
	if asked {
		return ""
	}
	select {
	case a.picQueue <- picRequest{jid: jid, chat: chat}:
	default:
		a.mu.Lock()
		delete(a.pics, jid.String())
		a.mu.Unlock()
	}
	return ""
}

func (a *App) dropAvatar(ctx context.Context, jid types.JID) {
	jid = a.normalize(ctx, jid)
	os.Remove(avatarPath(jid))
	a.mu.Lock()
	delete(a.pics, jid.String())
	a.mu.Unlock()
	a.touchAll()
}

func (a *App) pictures(ctx context.Context) {
	for req := range a.picQueue {
		for !a.cli.IsLoggedIn() {
			time.Sleep(2 * time.Second)
		}
		ok, err := a.fetchAvatar(ctx, req.jid)
		a.mu.Lock()
		switch {
		case ok:
			a.pics[req.jid.String()] = "set"
		case errors.Is(err, whatsmeow.ErrProfilePictureNotSet), errors.Is(err, whatsmeow.ErrProfilePictureUnauthorized), err == nil:
			a.pics[req.jid.String()] = "none"
		default:
			delete(a.pics, req.jid.String())
		}
		a.mu.Unlock()
		if ok {
			if req.chat != "" {
				a.touch(req.chat)
			} else {
				a.touch()
			}
		}
		time.Sleep(200 * time.Millisecond)
	}
}

func (a *App) fetchAvatar(ctx context.Context, jid types.JID) (bool, error) {
	info, err := a.cli.GetProfilePictureInfo(ctx, jid, &whatsmeow.GetProfilePictureParams{Preview: true})
	if err != nil || info == nil || info.URL == "" {
		return false, err
	}
	resp, err := http.Get(info.URL)
	if err != nil {
		return false, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return false, errors.New(resp.Status)
	}
	data, err := io.ReadAll(io.LimitReader(resp.Body, 2<<20))
	if err != nil {
		return false, err
	}
	path := avatarPath(jid)
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return false, err
	}
	if err := os.WriteFile(path+".part", data, 0o600); err != nil {
		return false, err
	}
	return true, os.Rename(path+".part", path)
}
