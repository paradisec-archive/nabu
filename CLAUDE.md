# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Code Style Guidelines

- Use single quotes for strings unless interpolation is needed
- Follow Ruby/Rails conventions (Rubocop Rails Omakase with customizations)
- Never create blank lines with leading whitespace
- Maximum line length: 160 characters
- Prefer HAML for templates over ERB
- Use meaningful variable and method names
- Add proper error handling with appropriate logging
- Models should use validations when appropriate
- Follow REST conventions for controllers
- GraphQL mutations should inherit from BaseMutation

## Running Commands

This is a dockerized Rails application. Use `nabu_run` to execute Rails commands:

```bash
nabu_run bin/rails server
nabu_run bin/rails runner "puts User.count"
nabu_run bundle exec rubocop
```

## Running tests

- Run tests with `nabu_run bin/test [paths]`. It prepares the test databases first. With no paths it runs the full suite in parallel;
  pass paths while iterating.
- Each worktree automatically gets its own test databases, search indices and catalogue bucket. Never invent database or index names.
- Start the services tests need yourself, without asking: `docker compose up -d db search s3`. If another project holds host port 9200,
  prefix it with `NABU_SEARCH_PORT=<free port>`. Run everything else through `nabu_run`, not `docker compose`.
- `bin/test_prune` (on the host, not via `nabu_run`) lists test databases, indices and buckets left by removed worktrees; `--delete` drops them.
  Only run it by hand.
- Run `nabu_run bin/ci` before calling work done. It runs rubocop, Biome, knip, TypeScript type checking, brakeman, bundle-audit and pnpm audit, then the full suite if those passed.

## Deploying

- `bin/release stage|prod` (`--branch` for stage only): fast-forwards the `stage`/`prod` branch from main, pulls base images,
  runs `cdk deploy nabu-appstack-<env>` with AWS profile `nabu-<env>`, then force-redeploys `downloader`.
- Prod is account 618916419351, stage 847483222616, both in ap-southeast-2, ECS cluster `nabu` (services app, jobs, downloader, oni, sentry).
- The production image is the root `Dockerfile`. Keep its `RUBY_VERSION` ARG, `docker/app.dev.Dockerfile` and `.ruby-version` in step.
  A new Ruby version may also need a newer `ruby/setup-ruby` pin in `.github/workflows/ci.yml`: `pnpm up -r` updates it.
- To check what's running, read the image from the `app` service's task definition, log in with `aws ecr get-login-password`, then
  `docker buildx imagetools inspect <image>` and look for `RUBY_VERSION`.

## How we work

- Sign-off: Full review. Nabu guards access to restricted recordings and is the archive's catalogue of record, so a bug could leak
  or lose data.
- Breaking changes: not allowed in the OAI-PMH feeds, the GraphQL schema or API v1, which OLAC and others depend on. Fine
  elsewhere: John deploys the only copy.
- Issues: GitHub.
- A `maybe-later` issue has a comment saying what it's waiting for.
