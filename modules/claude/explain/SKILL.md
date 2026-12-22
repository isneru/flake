---
name: explain
description: Explain something to a newcomer with no background in the field. Use when the user types /explain, with or without a topic, or says they did not understand a reply.
argument-hint: "[term, question or nothing for the last reply]"
---

The user knows nothing of this field's theory or terms. Explain for that reader.

What to explain:

- With an argument (`/explain replication`, `/explain why the saga rolls back`), explain that.
- With no argument, re-explain your last reply from scratch, for someone who did not follow it.

How to write it:

1. If the explanation needs more than two terms the user may not know, open with a
   glossary: each term with a one-line plain definition.
2. Say the idea in plain everyday words first. Then give the official term, with a
   one-line definition in brackets the first time it appears.
3. Anchor it in one concrete example from the work in this session (their code, notes or
   course). Use a generic example only when the session has none.
4. Cover one idea, in at most six sentences. Leave the rest for later.
5. End with one line offering the next step, naming it ("Next: how a replica knows the
   main one died. Want it?").

Keep it short by covering less, and keep every definition the reader needs. Use full
sentences. Use a diagram only when it replaces sentences.
