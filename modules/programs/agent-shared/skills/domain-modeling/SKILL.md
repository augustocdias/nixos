---
name: domain-modeling
description: "Use when discussing codebase terminology, writing or editing a GLOSSARY.md, or recording or editing an ADR."
---

[Shared workflow](WORKFLOW.md)


# Domain Modeling

Actively build and sharpen the project's domain model as you design. This is the *active* discipline: challenging terms, inventing edge-case scenarios, and writing the glossary and decisions down the moment they crystallise. (Merely *reading* `GLOSSARY.md` for vocabulary is not this skill: that's a one-line habit any skill can do. This skill is for when you're changing the model, not just consuming it.)

## File structure

Resolve the absolute workspace and read its `domain.md` first. Existing tracked glossaries and ADRs remain authoritative read-only inputs unless the user separately requests a production-documentation change. Record that relationship in `domain.md`; do not move, overwrite, or untrack existing documents. Never invent domain terms or decisions to populate a file.

Most projects have one context. New supporting documents live here:

```
<absolute-workspace>/
├── domain.md
├── GLOSSARY.md
└── adr/
    ├── 0001-event-sourced-orders.md
    └── 0002-postgres-for-write-model.md
```

Only introduce multiple bounded contexts when the domain needs them:

```
<absolute-workspace>/
├── GLOSSARY-MAP.md
├── adr/                              # system-wide decisions
└── domains/
    ├── ordering/
    │   ├── GLOSSARY.md
    │   └── adr/
    └── billing/
        ├── GLOSSARY.md
        └── adr/
```

Setup creates an honest `GLOSSARY.md` header; add terms only when discovered or agreed. Create optional context maps and ADR directories lazily, when meaningful content exists. Read the map to choose the relevant context. Use absolute workspace paths for every new note, including inline updates below.

## During the session

### Challenge against the glossary

When the user uses a term that conflicts with the existing language in `GLOSSARY.md`, call it out immediately. "Your glossary defines 'cancellation' as X, but you seem to mean Y. Which is it?"

### Sharpen fuzzy language

When the user uses vague or overloaded terms, propose a precise canonical term. "You're saying 'account': do you mean the Customer or the User? Those are different things."

### Discuss concrete scenarios

When domain relationships are being discussed, stress-test them with specific scenarios. Invent scenarios that probe edge cases and force the user to be precise about the boundaries between concepts.

### Cross-reference with code

When the user states how something works, check whether the code agrees. If you find a contradiction, surface it: "Your code cancels entire Orders, but you just said partial cancellation is possible. Which is right?"

### Update GLOSSARY.md inline

When a term is resolved, update the workspace `GLOSSARY.md` (or its bounded-context glossary) right there. Don't batch these up: capture them as they happen. Use the format in [GLOSSARY-FORMAT.md](./GLOSSARY-FORMAT.md). Distinguish an agreed local definition from an authoritative project definition. If they disagree, record the conflict and proposed change explicitly; a local update does not amend the tracked glossary.

`GLOSSARY.md` should be totally devoid of implementation details. Do not treat `GLOSSARY.md` as a spec, a scratch pad, or a repository for implementation decisions. It is a glossary and nothing else.

### Offer ADRs sparingly

Only offer to create an ADR when all three are true:

1. **Hard to reverse**: the cost of changing your mind later is meaningful
2. **Surprising without context**: a future reader will wonder "why did they do it this way?"
3. **The result of a real trade-off**: there were genuine alternatives and you picked one for specific reasons

If any of the three is missing, skip the ADR. Use the format in [ADR-FORMAT.md](./ADR-FORMAT.md). Write it at the ADR location `domain.md` records; the layouts above show the default. For a GitHub wiki, pull the recorded clone, add the page `ADR-NNNN-slug.md`, then commit and push it through the `git-conventions` agreement and approval. Record accepted local decisions when they land, citing relevant authoritative ADRs and any disagreement. A workspace ADR is a supporting decision record, not a supersession of tracked project policy; changing that policy requires an explicit task covering the tracked document.
