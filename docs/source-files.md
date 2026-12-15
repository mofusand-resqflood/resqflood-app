# Source Files inventory and scaffolding rules

## Source of truth

[The inventory](source-files.csv) transcribes the Source Files tables from these
team-supplied backlogs:

- `ResQFlood-Resident-Jira-Backlog-v2.pdf`
- `ResQFlood-FirstResponder-Jira-Backlog.pdf`
- `ResQFlood-ShelterManager-Jira-Backlog.pdf`

It contains 286 role-specific entries and 261 unique backlog paths. Shared files
appear once for each role that lists them; do not create role-specific copies.
The `repository_path` column is the file to edit. The `backlog_path` column retains
the original PDF spelling for traceability. The original PDFs are not required to
run the app or the inventory checker.

| Role | Listed paths, including shared files |
| --- | ---: |
| Resident | 97 |
| First Responder | 92 |
| Shelter Manager | 97 |

A file's presence is **not evidence that its feature is implemented**. Existing
files may themselves be placeholders. This inventory does not certify the Jira
stories as Done, validate the depth-estimation asset, or establish Android
acceptance.

## Canonical migration filenames

On 13 Dec 2026 (PR #80) the old numbered migrations 001 to 018 were replaced by
one baseline dumped from the hosted Supabase project. The four backlog paths
below now map to that baseline file:

| Original backlog path | Canonical repository path |
| --- | --- |
| `supabase/migrations/001_resident_schema.sql` | `supabase/migrations/20261213000000_baseline_hosted.sql` |
| `supabase/migrations/002_rls_policies.sql` | `supabase/migrations/20261213000000_baseline_hosted.sql` |
| `supabase/migrations/002_responder_schema.sql` | `supabase/migrations/20261213000000_baseline_hosted.sql` |
| `supabase/migrations/003_shelter_manager_schema.sql` | `supabase/migrations/20261213000000_baseline_hosted.sql` |

These are filename mappings, not claims that the canonical migrations contain
all the planned schema. In particular, an existing canonical scaffold remains
unfinished until its implementation story is completed.

Do not recreate the old filenames, copy their SQL, or renumber migrations that
have already been shared. Reintroducing the original `002_*` files would create
duplicate migration versions. Use a new, unique migration version for future
schema changes and preserve the applied migration history.

## Added placeholder files

The scaffold completion was based on `develop` commit `ca39aab` and added only
files missing from that baseline. All existing application, backend, asset, and
test implementations were preserved.

| New source-file category | Count | Behavior |
| --- | ---: | --- |
| Models | 15 | Abstract shells; no fabricated data or serialization contract |
| Services | 31 | Abstract shells; no working API or backend/device side effects |
| Edge Functions | 11 | Return HTTP 501 with `not_implemented`; never report fake success |
| Feature test files | 10 | Explicitly skipped until real assertions are written |
| Shelter sample seed | 1 | Comments only; intentionally executes no SQL |
| **Total missing source files added** | **68** | **Scaffolding, not completed features** |

The shared `osrm_route_service.dart` is one file used by both responder and shelter
backlogs, not two separate services. The existing responder and shelter screen
folders already matched their PDFs, so their implementations were not replaced.

### Implementing a scaffold

1. Work in the listed canonical file and replace its TODO with the assigned
   feature's implementation. Do not import an empty abstract shell and treat it
   as a usable model or service.
2. Keep feature-only screens and widgets under `lib/features/resident/`,
   `lib/features/responder/`, or `lib/features/shelter/` as appropriate.
3. Keep shared models in `lib/models/`, shared services in `lib/services/`, and
   shared app setup in `lib/core/`.
4. Reuse the common theme, connectivity, location, and offline infrastructure
   where appropriate instead of copying services into each role. Live responder
   tracking must not silently substitute a stale resident location.
5. Register agreed screen-level named routes in `lib/core/app_routes.dart`.
   Widgets and bottom sheets do not automatically need their own named routes.
6. Replace each skipped test body with real behavior assertions before removing
   `skip`. The scaffold body deliberately fails if it is enabled unchanged.
7. Review authentication, authorization, validation, and failure behavior before
   deploying an Edge Function as a working service. The scaffolds make no
   external calls or data writes, and do not change gateway JWT configuration.
   Do not deploy them as completed authentication, dispatch, SMS, or AI features.
8. Populate the shelter seed only with repeatable, non-production sample data.
   Never commit real personal data, secrets, or passwords.

This scaffolding does not implement the remaining named routes, missing package
integration, shared-location refactoring, or complete responder/shelter workflows.
Those still require their own checklist work and validation.

## Checking path coverage

With Python 3.10 or newer, run from the project root:

```bash
python3 tools/check_source_files.py
python3 -m unittest discover -s tools -p 'test_*.py'
```

On Windows, use `python` instead of `python3` if that is your installed command.
Python is optional audit tooling, not an app build or Android runtime dependency.
No Python packages need to be installed.

The checker validates all inventory paths, shared-file mappings, duplicate
entries, and accidental recreation of legacy migration paths. It does not mark
features as implemented or run Flutter tests.

The new Edge Function scaffold-safety tests need Deno but no external modules,
backend, credentials, or additional permissions:

```bash
deno test supabase/functions/scaffold_contract_test.ts
```

These real safety tests check all 11 scaffolds for explicit HTTP 501 responses,
JSON content type, non-caching, and no request-data reflection. They are not tests
of the planned feature behavior.

Before accepting a feature implementation, still run the project's Flutter
analysis and tests and verify it on Android. The acceptance criterion that every
team member can run after pulling `develop` requires actual team confirmation.
