package main

import (
	"context"
	"errors"
	"strings"
	"time"

	"go.mau.fi/whatsmeow"
	"go.mau.fi/whatsmeow/proto/waE2E"
	"go.mau.fi/whatsmeow/proto/waWeb"
	"go.mau.fi/whatsmeow/types"
	"google.golang.org/protobuf/proto"
)

func (a *App) setReaction(chat, msg, sender, emoji string, ts int64) {
	if emoji == "" {
		a.db.Exec(`DELETE FROM reactions WHERE chat = ? AND msg = ? AND sender = ?`, chat, msg, sender)
		return
	}
	a.db.Exec(`INSERT INTO reactions (chat, msg, sender, emoji, ts) VALUES (?, ?, ?, ?, ?)
		ON CONFLICT (chat, msg, sender) DO UPDATE SET emoji = excluded.emoji, ts = excluded.ts
		WHERE excluded.ts >= reactions.ts`, chat, msg, sender, emoji, ts)
}

func (a *App) reactedTo(ctx context.Context, chat, sender types.JID, msg, emoji string) {
	var kind, text, name string
	err := a.db.QueryRow(`SELECT kind, text, file_name FROM messages WHERE chat = ? AND id = ? AND from_me = 1`,
		chat.String(), msg).Scan(&kind, &text, &name)
	if err != nil {
		return
	}
	body := strings.Join(strings.Fields(summary(kind, text, name)), " ")
	if len([]rune(body)) > 60 {
		body = string([]rune(body)[:60]) + "…"
	}
	a.alert(ctx, chat, sender, "Reacted "+emoji+" to “"+body+"”")
}

func (a *App) react(ctx context.Context, chat types.JID, id, emoji string) error {
	if a.cli.Store.ID == nil {
		return errors.New("not linked")
	}
	var senderRaw string
	var fromMe bool
	err := a.db.QueryRow(`SELECT sender_raw, from_me FROM messages WHERE chat = ? AND id = ? AND deleted = 0`,
		chat.String(), id).Scan(&senderRaw, &fromMe)
	if err != nil {
		return errors.New("no such message")
	}
	me := a.cli.Store.ID.ToNonAD()
	var current string
	a.db.QueryRow(`SELECT emoji FROM reactions WHERE chat = ? AND msg = ? AND sender = ?`,
		chat.String(), id, me.String()).Scan(&current)
	if current == emoji {
		emoji = ""
	}
	target := me
	if !fromMe {
		target, _ = types.ParseJID(senderRaw)
	}
	a.setReaction(chat.String(), id, me.String(), emoji, time.Now().Unix())
	a.touch(chat.String())
	if _, err := a.cli.SendMessage(ctx, chat, a.cli.BuildReaction(chat, target, id, emoji)); err != nil {
		a.setReaction(chat.String(), id, me.String(), current, time.Now().Unix())
		a.touch(chat.String())
		return err
	}
	return nil
}

func (a *App) ownMessage(chat types.JID, id string) (string, string, int64, error) {
	var kind, text string
	var ts int64
	err := a.db.QueryRow(`SELECT kind, text, ts FROM messages WHERE chat = ? AND id = ? AND from_me = 1 AND deleted = 0`,
		chat.String(), id).Scan(&kind, &text, &ts)
	if err != nil {
		return "", "", 0, errors.New("not one of your messages")
	}
	return kind, text, ts, nil
}

func (a *App) editMessage(ctx context.Context, chat types.JID, id, text string) error {
	text = strings.TrimSpace(text)
	if text == "" {
		return errors.New("empty message")
	}
	kind, old, ts, err := a.ownMessage(chat, id)
	if err != nil {
		return err
	}
	if kind != "text" {
		return errors.New("only text messages can be edited")
	}
	if time.Since(time.Unix(ts, 0)) > whatsmeow.EditWindow {
		return errors.New("messages can only be edited for 20 minutes")
	}
	wire, mentioned := a.mentions(ctx, chat, text)
	content := &waE2E.Message{Conversation: proto.String(wire)}
	if len(mentioned) > 0 {
		content = &waE2E.Message{ExtendedTextMessage: &waE2E.ExtendedTextMessage{
			Text:        proto.String(wire),
			ContextInfo: &waE2E.ContextInfo{MentionedJID: mentioned},
		}}
	}
	a.db.Exec(`UPDATE messages SET text = ?, edited = 1 WHERE chat = ? AND id = ?`, text, chat.String(), id)
	a.touch(chat.String())
	if _, err := a.cli.SendMessage(ctx, chat, a.cli.BuildEdit(chat, id, content)); err != nil {
		a.db.Exec(`UPDATE messages SET text = ? WHERE chat = ? AND id = ?`, old, chat.String(), id)
		a.touch(chat.String())
		return err
	}
	return nil
}

func (a *App) revoke(ctx context.Context, chat types.JID, id string) error {
	if _, _, _, err := a.ownMessage(chat, id); err != nil {
		return err
	}
	if _, err := a.cli.SendMessage(ctx, chat, a.cli.BuildRevoke(chat, types.EmptyJID, id)); err != nil {
		return err
	}
	a.db.Exec(`UPDATE messages SET deleted = 1, text = '', raw = NULL WHERE chat = ? AND id = ?`, chat.String(), id)
	a.db.Exec(`DELETE FROM reactions WHERE chat = ? AND msg = ?`, chat.String(), id)
	a.touch(chat.String())
	return nil
}

func (a *App) historyReactions(ctx context.Context, chat types.JID, msg *waWeb.WebMessageInfo) {
	for _, r := range msg.GetReactions() {
		key := r.GetKey()
		var sender types.JID
		switch {
		case key.GetFromMe() && a.cli.Store.ID != nil:
			sender = a.cli.Store.ID.ToNonAD()
		case key.GetParticipant() != "":
			jid, err := types.ParseJID(key.GetParticipant())
			if err != nil {
				continue
			}
			sender = a.normalize(ctx, jid)
		default:
			sender = chat
		}
		a.setReaction(chat.String(), msg.GetKey().GetID(), sender.String(), r.GetText(), r.GetSenderTimestampMS()/1000)
	}
}
