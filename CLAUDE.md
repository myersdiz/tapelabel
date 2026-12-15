## Agent skills

### Issue tracker

Issues live in GitHub Issues on myersdiz/tapelabel (gh CLI). See `docs/agents/issue-tracker.md`.

### Triage labels

Default five: needs-triage, needs-info, ready-for-agent, ready-for-human, wontfix. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: GLOSSARY.md + docs/adr/ at the repo root, created when first needed. See `docs/agents/domain.md`.

## Rules for agents

Terms below are defined in `GLOSSARY.md`.

- Don't add a **Feature** unless the Maintainer asked for it in this session or an issue labelled `ready-for-agent` calls for it. Otherwise, suggest it instead.
- Never push to `main`. Work on a branch, push it and open a pull request.
- Never approve, merge or close your own pull requests. Stop once the pull request is open and give the Maintainer its link.
- Feature pull requests from **Outside contributors** without an approved issue are closed with a link to `CONTRIBUTING.md` (see `docs/agents/issue-tracker.md`).
