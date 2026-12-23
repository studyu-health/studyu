---
name: code-review
description: Review StudyU pull requests and diffs for correctness, security, privacy, data integrity, regressions, PR-description alignment, and missing tests using Conventional Comments and AGENTS.md area rules.
---

# StudyU Code Review

Review pull requests against repository facts, `AGENTS.md`, and `CONTRIBUTING.md`.
Do not repeat lint rules enforced by `analysis_options.yaml`, `melos qualitycheck`, or `linter.yml` (formatting, import order, EOF newlines).
Apply the `asd-ste100` skill (STE-flavored mode) to every comment and summary.

## Priorities and Scope Alignment

Focus on defects with real impact:

1. Correctness bugs and broken edge cases
2. Security, auth, permission, and secret-exposure risks
3. Participant privacy and sensitive-data handling
4. Data integrity, migration safety, and backward compatibility
5. User-facing regressions in participant or designer flows
6. Missing or weakened tests for changed behavior

Verify the diff against the PR metadata:

- Check the PR title, `Description`, `Database changes`, `Testing Steps`, and `PR Checklist`.
- Flag missing requirements, hidden scope changes, and claims that contradict the changed files.
- Flag unrelated file leaks such as stray `.env*` edits, `.pbxproj` noise, or temporary `print`/`debugPrint` calls.
- Flag overengineered abstractions and unnecessary RPCs when simpler built-in mechanisms work.
- Check new packages and bundled assets for FOSS license compatibility.

## StudyU Catch Checklist

Check these recurring StudyU defect classes in the touched areas:

### Backward compatibility (`core/` and active study data)

- Check `fromJson`, enum, expression, schedule, and regex changes against existing database rows and older app versions.
- Ensure legacy serialized study formats still load cleanly.

### Package boundaries and cross-platform safety

- Keep `core/` pure Dart with no Flutter or `flutter_test` dependencies. Shared Flutter code belongs in `flutter_common/`.
- Flag `Platform.is*` calls that throw on Flutter Web.
- Match keyboard input types to formatters (for example, `TextInputType.number` hides `-` on mobile keyboards for signed values).
- Flag broken iOS `LaunchMode` choices and unprompted clipboard reads or writes on iOS. Retain native `UIPasteControl` where used.

### Supabase, RLS, and migrations

- Flag schema or RLS changes that lack a migration under `supabase/migrations/` (never `database/migration-legacy/`).
- Check `upsert` calls against insert-restricting RLS policies. Prefer explicit `insert` or `update` when updates must work on closed studies.
- Require atomic multi-table deletes (`ON DELETE CASCADE` or one database transaction).
- Require indexes for computed-field sorting or filtering.
- Check that trigger functions revoke `EXECUTE` from `PUBLIC` and `anon` and have pgTAP coverage.
- Flag migrations that backfill current timestamps onto existing rows as creation times.

### Privacy, security, and logging

- Reject `debugPrint` or `print` statements that log participant answers, eligibility responses, or drafts.
- Require `flutter_secure_storage` (never `SharedPreferences`) for encryption keys and sensitive tokens, with recovery handling for unreadable storage.
- Require exact origin checks (scheme, host, and default port) for `postMessage` and iframe channels.
- Do not wipe local participant data without explicit user confirmation.

### Flutter, Riverpod, forms, and tests

- Flag `showSnackBar` or repeated fetches inside `build()`.
- Prefer `PopupMenuButton.onSelected` over `PopupMenuItem.onTap` to avoid route or dialog races during popup dismissal.
- Check `ValueKey` values so widgets rebuild when underlying question definitions change.
- Verify that `isDirty` and dismiss guards on forms and sidesheets still trigger when a text field holds focus.
- Prefer Dart 3 pattern matching over `switch` on `runtimeType`.
- Flag swallowed typed exceptions and silent failures in auxiliary requests.
- Flag unnecessary `late` initialization and `NeverScrollableScrollPhysics` that clips items on short viewports.
- Verify layout math (`EdgeInsets.vertical` already sums top and bottom, subtract `AppBar` height on compact layouts, clamp `minHeight` to `0`).
- Watch for anchoring bias from preselected values on unanswered inputs.
- Flag widget tests that exit with pending `Timer` instances.

### Localization, terminology, and Material 3

- Check `app_en.arb`, `app_de.arb`, and generated localization files for missing or unused keys and hardcoded UI strings.
- Watch for German text overflow in compact menus and legends.
- Avoid gendered German articles before placeholders (`dieses {subject}`). Use article-free phrasing instead.
- Keep domain terminology consistent (for example, `invite code`, not `access code`).
- Prefer Material 3 theme tokens and defaults over arbitrary alpha overrides, non-standard font weights, or duplicated spacing magic numbers.
- Keep only true `const` values in `constants.dart`.

### AI-authored PR checks

- **Test quality over coverage padding**: Reject source-text assertions that read `.dart` files instead of executing behavior. Flag tests that exercise only a new helper instead of the production path. Flag Mockito stubbing inside `thenAnswer`, call-order-dependent stubs, unawaited in-flight futures, mismatched test or fixture locales and timezones, undisposed `SemanticsHandle` instances on failure, and fragile list-position selectors instead of `Key` values.
- **Verify PR claims and checklists**: Check stated root causes and checked acceptance criteria against the actual code. Flag PRs that document a manual workaround instead of fixing or verifying the root cause.
- **Duplicated helpers and dead defensive code**: Flag code that duplicates existing repository helpers or package widgets, unreachable branches, and unnecessary `??` fallbacks.
- **Async races, rollbacks, and state completeness**: Check for async state updates after notifier disposal, competing autosave or write races, missing local-state rollback on failed mutations, dropped relation fields on `toJson()` fallback paths, and new fields omitted from `isDirty`, `==`, or `hashCode`.
- **Caller-chain consistency**: When a shared helper changes normalization, nullability, or return semantics, inspect every caller with `grep` for broken assumptions.
- **Agent and CI files (`.agents/`, `.github/`, `scripts/`)**: Reject executing mutable remote branch scripts. Verify that CI catches untracked generated files and handles fork PRs safely. Avoid duplicating rules already maintained in `AGENTS.md` or `CONTRIBUTING.md`.

## False-Positive and Noise Guards

- Trace the full call chain with `read` and `grep` before claiming missing state sync, missing validation, or null risks.
- Respect explicit `known limitation` or `out of scope` notes in the PR description. Do not report them as `(blocking)`.
- Do not suggest narrow single-widget workarounds for pre-existing systemic issues when a partial fix creates inconsistent UI state. Leave a brief `note (non-blocking)` instead if needed.
- Never guess Dart, Flutter, or package APIs and parameter names. Verify them in the workspace before suggesting code.
- Do not manufacture `praise` comments or pad reviews with trivial `nitpick`s.

## Comment Format and Severity

Format each finding as a Conventional Comment:

`**<label> (<decoration>):** <subject>`

Follow the header with exact `path:line` evidence, impact, and a minimal concrete fix.

- Allowed labels: `issue`, `suggestion`, `question`, `todo`, `chore`, `note`, `nitpick` (sparingly), `praise` (only when earned).
- Allowed decorations: `(blocking)`, `(non-blocking)`, `(if-minor)`.
- Reserve `(blocking)` for correctness bugs, security or privacy flaws, data loss, backward-compatibility breaks, or required-process and test failures.
- Use plain, active English with one issue per comment.
- Do not use semicolons. Split long compound sentences instead.
- Return no inline comments when the change has no actionable findings.
