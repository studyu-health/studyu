# Assisted meal logging: implementation plan

- Branch: `fix/nutrition-tracking-improvements` (base `dev`)
- Packages: `app`, `core`, `designer_v2`, `supabase`
- Related plan: `app/nutrition_unit_selection_plan.html`
- Status: plan only. The planning agent changed no files. It did not run builds, tests, provider calls, or database calls.

## Recommendation

Keep assisted logging off for participants until the app uses real recognition and requires review.
Reuse the existing server function, food search, quantity sheet, and diary save path. Do not restore
the deleted photo analysis client.

Ship text recognition first. Add photos and voice after the study owner approves the data processing
for each input type.

## 1. Current state and gaps

| Area | What works | What is missing |
|---|---|---|
| Entry point | `app/lib/screens/study/tasks/observation/nutrition_task_widget.dart:626–637` shows assisted logging when the diary is editable. | No study-level control. Participants can reach the demo in an editable diary. |
| Text and photos | `app/lib/screens/study/nutrition/assisted/assisted_nutrition_input.dart:126–250` reads gallery photos and prepares selected images. The sheet supports an asynchronous generation callback at line 505. | `nutrition_task_widget.dart:1193–1204` sends only the description and the photo **count** to the fixture. It never analyzes the image bytes. |
| Voice | `assisted_nutrition_voice.dart:49–77` captures microphone input and shows audio levels. | Lines 85–104 simulate transcription with an 800 ms delay and return localized sample text. The correction flow does the same at lines 559–565. |
| Recognition | `assisted_nutrition_fixtures.dart:160–212` recognizes a few predefined foods. It assigns meals, times, and photo references. | Input that is not recognized produces sample oatmeal, Maultaschen, and potato salad. The correction parser at line 292 is also a fixture. |
| Review | `assisted_nutrition_review.dart:42–135` clones drafts, supports edits, and validates meals. Participants can reorder and move foods. | Only composite meals open `FoodQuantitySheet` directly. Other foods open `FoodEntryScreen`. Lines 435–456 apply an estimated-portion label to every food. |
| Persistence | `daily_recall_entry_view_model.dart:503–541` validates the batch, merges by meal ID, saves a local snapshot when available, and schedules synchronization. | The save path is real, so it can persist fixture data. It does not record assisted-input provenance. |
| Designer | `core/lib/src/models/observations/tasks/nutrition_task.dart:10–32` and `designer_v2/lib/features/design/measurements/nutrition/nutrition_form_data.dart:20–63` define the current settings. | No assisted-input setting exists. `allowMeals` controls reusable composite meal entries. Do not use it as permission for assisted logging. |

### A recognition backend already exists

- `supabase/functions/analyze-food-image/handler.ts:30–151` validates the session, limits image size to
  4 MiB, checks JPEG/PNG signatures, and consumes a quota.
- `supabase/migrations/20261119213055_limit_nutrition_photo_analysis.sql:13–33` permits five requests
  per user per minute.
- `supabase/functions/analyze-food-image/providers.ts:121,233,351` contains OpenAI, Anthropic, and
  Gemini adapters. The current prompt requests estimated nutrients and weights.
- The function does not implement the assisted multi-meal flow. It does not check whether the
  participant's study permits recognition.
- Commit `f7636e44b` removed the **client**, not the server. The old client called the function, parsed
  the response directly into manual foods, and set missing weights to 100 g. Reuse its transport idea,
  not its conversion code or selection dialog.
- `supabase/migrations/20261121110559_nutrition_photos.sql:3–13` creates a private `nutrition-photos`
  bucket. Keep persistent diary photos separate from temporary recognition input.

**Unknown:** whether the existing function is deployed, which provider is configured, and whether that
provider meets the study's privacy requirements.

## 2. Integration with unit selection

The working tree already contains parts of unit-selection phases 2–3:

- `app/lib/screens/study/nutrition/portion_options.dart:131–150,198–237` derives units.
- `food_quantity_sheet.dart:140–191` loads USDA portions and converts nutrients.
- `app/lib/models/usda_models.dart:130–141` parses `gramWeight` and a structured `measureUnit`.

### Suggestion mapping

- Recognition returns candidates, not `FoodEntry` objects.
- Match a source first. Build the same snapshot as manual search.
- Resolve the proposed quantity against `portionOptionsFor(food)`.
- Move `FoodQuantitySheet._inUnit` into a pure helper. Suggestion mapping and manual edits both use it.
- Scale nutrients once. Keep the source, IDs, original values, and version.

### Quantity rules

| Recognized quantity | Result |
|---|---|
| Explicit weight, for example 150 g | amount 150, unit `g`, `servingSizeGrams` 1, direct-weight method |
| Verified product serving or package | `standardUnit` |
| USDA household portion, for example a cup | `householdMeasure`, with the matched row ID, amount, and modifier |
| Saved own portion | Only for the food it belongs to |
| No amount | Focus an empty amount field. Never insert 100 g or one serving. |
| Volume (ml) | Keep ml without a density conversion |
| Generic measure | Use food-specific conversion, then exact volume, then a curated table when available. Otherwise ask the participant until phase 5a supports unknown weight. |

### Precision and provenance

- Do not turn a model estimate into `userWeighted`.
- Show "≈ 150 g". Keep `photograph` for a photo-derived weight until the participant replaces it.
- Use `unknown` for an unsupported text inference.
- Keep input provenance separate from the estimation method and the conversion source.
- If the participant opens the sheet and does not change the amount, the precision must not increase.

### Review screen (`assisted_nutrition_review.dart:108–125,435–456`)

- Use `FoodQuantitySheet.show` for the quantity action on every supported matched food.
- Keep `FoodEntryScreen` for details and manual foods.
- Use the shared formatter, not one estimated label for all foods.
- Allow match replacement, correction, removal, and movement.
- Block save for unresolved candidates. Do not block save for valid unknown-weight measures.
- Keep draft-only meal editing and `saveAssistedMeals`.
- Defer free-form corrections until the app can show proposed changes for review.

### Dependencies on unit selection

- Finish phases 1–2 and snapshot preservation first.
- Phase 3 is necessary for USDA household suggestions.
- Phase 4 is necessary for own portions.
- Phase 5a is necessary for generic unknown-weight measures and `portionConversion`.
- Phase 5b is not a launch dependency.

## 3. Recognition architecture

Extend the existing Supabase Edge Function with a versioned suggestion contract. Share the
authentication, quota, image validation, and provider code in
`supabase/functions/analyze-food-image/handler.ts:30–151`. Before you retire the old response, check
for other consumers.

- Speech: prefer verified on-device speech recognition where the platform supports it.
- A full on-device recognition model needs separate quality and distribution work.
- A specialist third-party service can replace the model behind the same contract.
- No privileged keys in the client.

### Request

- Contract version, locale, and a task/enrollment reference for authorization.
- Reviewed text or transcript.
- Ordered, explicitly selected images with request-local IDs.
- Limits on text length, photo count, per-image size, total size, and processing time.
- Never send enrollment IDs, gallery IDs, participant names, history, the food library, or the precise
  diary date to the model.

### Response

- Meal candidates with optional meal type, clock time, time precision, and photo references.
- Foods with name, brand, search terms, quantity, unit, optional estimated weight, and uncertainty.
- An empty list when nothing is recognized.
- No authoritative nutrients, catalog IDs, or participant record IDs.
- Validate on the server and on the client. Reject invalid quantities, units, times, photo links, and
  responses that are too large.
- Generate IDs locally. Resolve times against the selected diary day with the existing time logic.

### Matching

- Match the food library first (`food_library.dart:316–329`).
- Reuse `food_search/food_search_view_model.dart:145–171,230–282,385–391`, `food_search_requests.dart`,
  and `app/lib/services/usda_api_service.dart:147`.
- Prefer exact product/brand matches for packaged foods. Prefer generic USDA matches for unbranded
  ingredients.
- Respect source and composite-food restrictions.
- Remove duplicates and limit the number of searches.
- Send only minimal food search terms to external services.
- Ask the participant about ambiguous matches. Allow manual creation or removal.
- Unknown nutrients are not zero.

### Failures

- Keep the input in memory. Offer retry, edit, or manual entry.
- Show different messages for authentication, disabled task, quota, timeout, invalid response, and
  empty result.
- Keep successful partial matches. Flag unresolved items.
- Ignore late responses.
- No automatic uploads after the device is offline.
- Check edit eligibility again before generation and before save.
- Keep the existing batch retry behavior.

## 4. Privacy and research data

### Study settings

- Add backward-compatible settings in `core/lib/src/models/observations/tasks/nutrition_task.dart`.
  They are off by default.
- Show text, photo, and voice as separate settings in the Designer nutrition form, controller, data
  mapping, and preview. Explain the data transfers.
- The server independently checks the user, active enrollment, nutrition task, and permitted input
  type before it calls a provider.
- Do not overload `allowMeals`.

### Consent

- Get explicit consent for each permitted input type before any external transfer.
- Explain the processor, purpose, retention, and the manual alternative.
- Device permission is not consent.
- Require an approved processor, region, retention period, and training policy.
- Keep provider keys in server secrets only.

### Photos and voice

- Remove metadata and verify the image format before transmission.
- Never attach recognition images to the diary automatically. Never upload them to `nutrition-photos`.
- Prefer verified local speech recognition. Cloud speech needs separate approval and consent before
  recording starts.
- Let participants edit the transcript before recognition.
- Keep inputs, transcripts, audio, responses, and provider error bodies out of logs, analytics, crash
  reports, and exports.

### Research data

- Add optional occurrence provenance to `FoodEntry`: the original input type and a participant
  correction flag. Optionally add the recognition version for reproducibility.
- Keep it separate from `FoodSource` and `portionEstimationMethod`.
- Do not store raw inputs by default.
- Keep catalog and nutrient availability data.

Files to check:

- `core/lib/src/models/nutrition/food_entry.dart:29–41`
- `app/lib/util/nutrition_food_snapshots.dart`
- `supabase/migrations/20261220120000_nutrition_snapshot_keeps_logged_units.sql:70–104`
- `supabase/migrations/20261120121503_validate_nutrition_recall_payload.sql:78–79`
- `designer_v2/lib/domain/study_export.dart:106,182–194`

The snapshot SQL rebuilds food JSON from definitions. Keep occurrence metadata on replacements with the
same unit and with a changed unit. Remove it from library definitions and from later manual reuse.

**Open question:** confirm what access researchers need. The aggregate export alone does not give
item-level provenance.

## 5. PR order and checks

| # | Scope | Step | Tests | Dependency |
|---|---|---|---|---|
| 1 | app | Hide the fixtures now. | Editable, read-only, and historical diaries. No invented entries. | None. Parallel to unit work. |
| 2 | core, designer, app | Default-off settings for each input type. | Generate code. Old and new JSON, form round trips, preview, cloning, visibility. | None. Parallel to unit work. |
| 3 | db | Versioned contract and authorization in the Edge Function. | Unauthorized, other study, disabled, oversized, malformed, timeout, and quota cases. Local pgTAP for authorization and quota SQL. | None. Parallel to unit work. |
| 4 | app | Injectable client and candidates. Text first. | Draft restoration, cancellation, late responses, empty and failed results. | Step 3. Parallel to unit work. |
| 5 | app | Shared matching and unit conversion. | Ambiguous matches, missing nutrients, failed sources, duplicates. | Unit phases 1–2. |
| 6 | core, app, db, designer | Provenance through edits, sync, version replacement, and export. | Generate code. Serialization tests and pgTAP. | Coordinate with phase 5a and the pending snapshot SQL. |
| 7 | app | Shared review and batch save. | Estimates, quantity edits, unsupported units, reorder and move, failed saves and retries. | Steps 4–6. USDA suggestions need phase 3. |
| 8 | app, db | Approved photo recognition. | Order, metadata removal, limits, photo links, no unintended storage writes, Android and iOS permissions. | Approval for photos. |
| 9 | app, db if necessary | Real voice input. | Permission denial, interruptions, cancel, transcript edit, cleanup on supported devices and locales. | Approval for voice. |
| 10 | all | Pilot with approved inputs that do not come from participants. | Match accuracy, weight errors, missing nutrients, corrections, latency, cost, exports. Run affected analyzers, root Melos generation and tests, the local Supabase workflow, and Designer browser checks. | Steps 1–9 as applicable. |

## 6. Decisions and risks

### Recommended decisions

- Release order: text first, then photos, then verified speech recognition.
- At launch: no model nutrients, no raw research inputs, no free-form voice corrections.
- Allow reviewed estimates with visible uncertainty and correct provenance.
- Ask the participant about unsupported measures until phase 5a.
- Get study and processor approval for each input type.

### Risks

- Incorrect food matches.
- False precision in quantities.
- Participant data sent to an external provider.
- Loss of provenance metadata in the snapshot SQL.
- USDA availability: the unit plan records unresolved 400/404 responses. Verify live USDA availability
  before you enable household suggestions.
- Deployment and provider status of the existing function are unknown.
