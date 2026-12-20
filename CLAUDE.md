# bubble-libre

## Agent skills

### Issue tracker

GitHub Issues in `tumaobmaxjr/bubble-libre`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Development process

Use the superpowers skills for all development work: `brainstorming` → `writing-plans` →
`using-git-worktrees` → `subagent-driven-development` (or `executing-plans`) with
`test-driven-development` → `requesting-code-review` → `verification-before-completion` →
`finishing-a-development-branch`. Bugs and failing tests start with `systematic-debugging`.

### Website

The public site lives in its own repo, `tumaobmaxjr/bubblelibre-website`. Its `docs/app-facts.md` lists every
claim it makes about this app, with the file here each claim rests on. When a change alters something users see
(features, screens, limits, permissions, privacy, backups), open an issue in that repo naming what changed and the
golden screenshots touched, so the site can be synced with its `sync-with-app` skill. The site describes the app on **`main`**, the version on
GitHub Releases: open that issue when a version is merged into `main` (tag `vX.Y.Z`), not when work reaches `dev` or a
`-beta` build (owner, 2026-12-13; see `docs/RELEASING.md`).

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
