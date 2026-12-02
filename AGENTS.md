# AGENTS.md

**Read this file first.** It is the single source of truth for any agent or new
engineer joining this codebase. Everything else under `docs/` is reference
material that this file points to.

Baseline verified against the code: 2026-06-08. AI rewrite rollout status (§4)
updated 2026-10-05.

---

## 1. What this project is

`敬語ボタン` is a third-party Japanese iOS keyboard with an AI rewrite
mode. There are two user surfaces:

- **Keyboard extension** — a stock-iOS-looking Japanese keyboard built on
  `KeyboardKit` + `AzooKeyKanaKanjiConverter`. Pure local conversion, no
  network in the typing path.
- **Container app** — onboarding, sign-in, prompt management, settings. Uses
  the Bikey Design System (purple accent on canvas + Liquid Glass on iOS 26+).

The AI rewrite mode lives in the keyboard extension's toolbar and overlay. It
sends the captured input to a Supabase Edge Function (`keyboard-rewrite`) only
when the user explicitly taps an AI command. Every keystroke is **not** sent.

Internal name: `KeigoButton` (Xcode project + scheme; the older `BikeyJP` name
survives only in stray docs). User-facing name is `AIキーボード`.

---

## 2. Hard constraints — read before you change anything

These come from `CLAUDE.md` and Apple's keyboard-extension rules. Violating
them gets users killed by jetsam or rejected by App Review.

- **Memory ceiling**: iOS kills keyboard extensions around 30–60 MB resident.
  Target < 40 MB peak. Don't add heavy frameworks to the extension target.
- **No network in the typing path**: only Cloud AI rewrite calls go over the
  network, and only after the user taps a command. Never send keystrokes,
  never run analytics from the extension.
- **App Group is the only IPC** between container and extension. Identifier:
  `group.com.core7.keigobutton`. The keyboard's settings deeplink and the
  container's `keigobutton://auth-callback` OAuth return are navigation only,
  never a data channel. There is no shared keychain in v1.
- **Keyboard surface looks native, container looks Bikey**. Do not put purple
  / Liquid Glass / Bikey design tokens on the keyboard. Do not put the iOS
  system-keyboard look on the container.
- **Japanese is the default; other languages are opt-in parallel modes.** The
  keyboard ships Japanese and every existing user stays on it. A user may
  select Simplified Chinese Pinyin during onboarding or in keyboard settings.
  Its offline conversion engine lives in `Packages/ChinesePinyin/`. The rule that replaced the
  old "pure Japanese, no bilingual logic" constraint: **a non-Japanese mode must
  never alter the Japanese input path.** Each language is a separate branch
  reached only when `KeyboardLanguage` is set to it; when it is `.japanese`
  (the default), the code runs exactly as before. No mixed JA/EN logic inside a
  single mode, no language auto-detection — the active mode is an explicit user
  choice stored in the App Group.

---

## 3. Repository layout (current reality)

```
/
├── AGENTS.md                         ← you are here
├── CLAUDE.md                         ← behavioral guidelines for agents
├── README.md                         ← short build/run for humans
├── Package.swift                     ← SPM manifest (4 library products)
├── project.yml                       ← XcodeGen config (container + extension)
├── Config/
│   ├── Local.example.xcconfig        ← copy to Local.xcconfig
│   └── Local.xcconfig                ← gitignored, optional dev settings
├── Sources/                          ← SPM-testable Swift
│   ├── JapaneseKeyboardCore/         ← IME logic (no UI, no UIKit)
│   ├── JapaneseKeyboardUI/           ← SwiftUI keyboard views (KeyboardKit-dependent)
│   ├── JapaneseKeyboardAI/           ← AI rewrite domain (capture, replace, service)
│   └── KeyboardPreferences/          ← App Group settings + auth token cache
├── iOS/
│   ├── Container/                    ← main app target (KeigoButton)
│   │   └── Design/                   ← Bikey Design System (container-only)
│   │   └── Resources/Images/         ← PNGs bundled by the container target
│   ├── KeyboardExtension/            ← UIInputViewController + UIKit glue
│   │   └── AI/                       ← AIKeyboardController, toolbar view, proxy adapter
│   └── Shared/                       ← types used by both targets
├── Tests/                            ← swift test
├── supabase/
│   └── functions/keyboard-rewrite/   ← Edge Function (Deno + AI providers)
├── docs/                             ← reference docs (see §6)
│   ├── assets/                       ← reference screenshots and non-bundled visuals
│   └── marketing/                    ← GTM notes, ad assets, storyboards
└── archive/                          ← dormant/restorable code, excluded from builds
```

### Module dependency rules

```
KeyboardPreferences  ──┐
                       ├──→ JapaneseKeyboardCore ──→ JapaneseKeyboardUI
                       │                                    ↑
              Container app and KeyboardExtension both depend on all three
```

`Sources/` is pure Swift Package — no UIKit lifecycle, no `Bundle.main`
lookups, no `UITextDocumentProxy`. UIKit-dependent glue lives in
`iOS/KeyboardExtension/` and `iOS/Container/`.

---

## 4. How the AI rewrite actually works

Pipeline, end to end:

1. User taps the main prompt pill (or expands `…` → sub-prompt) in
   `AIKeyboardToolbarView` (`iOS/KeyboardExtension/AI/AIKeyboardToolbarView.swift`).
2. `AIKeyboardController.runMain()` / `.runFromOverflow()` flushes any pending
   romaji composition, then calls `InputCapture.capture(from:)` to read
   `documentContextBeforeInput` + `selectedText` + `documentContextAfterInput`
   from `UITextDocumentProxy`. The full string is the rewrite target.
3. The controller checks: Cloud AI toggle ON, Full Access ON, signed-in
   Supabase access token present. If any fails, surface a Japanese error
   string and stop.
4. `CloudRewriteService.rewrite(...)` POSTs to
   `https://eercsucvxnszqletxued.supabase.co/functions/v1/keyboard-rewrite`
   with `Authorization: Bearer <Supabase user JWT>` + `apikey: <publishable>`.
   Refreshes the access token via `auth/v1/token?grant_type=refresh_token` if
   it's within 30 s of expiry.
5. The Edge Function (`supabase/functions/keyboard-rewrite/index.ts`)
   validates the JWT, enforces abuse-oriented usage limits, calls OpenAI Chat
   Completions (`gpt-6.1-sol` for eligible treatment requests; the legacy
   configuration defaults to `gpt-5.6-terra`, with Cerebras fallback) with
   `response_format = json_schema` (strict), and returns candidates and language
   through buffered or streaming responses.
6. The result card (`AIResultOverlayView`) shows the candidates in a snap
   carousel. The user picks one, taps `置き換え`, and
   `WholeInputReplacementEngine.replace(...)` validates that the proxy
   context still matches what we captured, then performs
   `adjustTextPosition` → `deleteBackward` × N → `insertText(replacement)`.

### Live prompt and model rollout — October 2026

Implementation and launch are complete. `keyboard-rewrite` v61 was activated at
**2026-10-05T22:44:48Z** (October 5, 6:44:48 p.m. New York). No app update was
required. This experiment tests the **model and prompt together**:

- Experiment `natural-alternatives-2026-10-v1` assigns 50% of existing accounts
  deterministically to treatment. All accounts created at or after the fixed
  launch timestamp receive treatment, using Supabase Auth's creation time.
- Eligible treatment requests use `gpt-6.1-sol` with low reasoning and the
  approved `general-v2` / `email-v2` prompts. Alternatives are complete messages
  respecting the user's preferences; requested candidate counts are preserved.
- Eligibility requires verified account-owned instructions and an exact match
  to a recognized standard template. Customized, edited, ambiguous, stale, or
  unrecognized prompts retain the deployed v53 behavior and legacy model
  configuration. Titles and origin labels alone never establish eligibility.
- Control accounts and excluded modes (translation, summarization,
  proofreading, reply, selected fragments, and non-Japanese) retain legacy
  behavior. Provider fallback remains available; log the actual returned model.
- Saved buttons are never rewritten: order, titles, IDs, enabled state,
  main-button choice, and instructions stay untouched. Do not reset or migrate
  button lists. Do not change global `OPENAI_MODEL` to implement this experiment.
- `PROMPT_ROLLOUT_ENABLED=false` restores legacy behavior. Preserve the fixed
  launch timestamp and experiment ID across rollback and redeployment.

First formal review: **October 19, 2026, 6:44:48 p.m. New York at the earliest**,
and only after each existing-user arm has at least 200 eligible generations
from 50 accounts, using the documented 24-hour maturity window. Compare both
event-level and account-level acceptance, refinements, explicit dismissals,
errors, latency, and tokens; report new accounts and exclusions separately.
Feedback/actions join through the rewrite event ID; missing acceptance is not
automatically rejection. Keep the split if inconclusive; expansion requires a
separate decision. Confirmed custom-prompt interference, button changes, or
systematic factual corruption warrants immediate rollback. No automated review
reminder or monitoring task has been scheduled.

Read [the rollout runbook](docs/projects/mobile-improvements/prompt-lab/ROLLOUT.md)
before changing or deploying this function. It links the live status, validation
evidence, and measurement query. The release was assembled from captured v53;
the local backend contains unrelated changes and must not be deployed wholesale.

### Auth model (do not confuse with old docs)

- **Current (live)**: Supabase JWT auth. Container app signs the user in via
  Supabase, caches `{accessToken, refreshToken, expiresAt}` in App Group
  (`AIAuthStore`). Keyboard reads the cached token, refreshes if needed,
  sends as bearer.
- **Providers**: email/password, Apple identity-token exchange, and Google
  OAuth. Google uses Supabase PKCE through `ASWebAuthenticationSession`, returns
  to `keigobutton://auth-callback`, and opens the branded
  `https://auth.keigobutton.com` auth host. REST and Functions stay on the
  project URL. Do not add Google/Firebase Auth SDKs for this flow.
- **Old (removed June 2026)**: shared TestFlight token
  `X-AI-Keyboard-Client-Token` + `X-AI-Keyboard-Device-Id`. The
  `AIKeyboardRewriteToken` Info.plist key and `AI_KEYBOARD_REWRITE_TOKEN`
  xcconfig var are gone. Any doc that mentions them is **stale**.

---

## 5. How the Japanese IME actually works

`InputManager` (`Sources/JapaneseKeyboardCore/InputManager.swift`) is the
state machine. The flow:

1. `JapaneseActionHandler` (KeyboardKit subclass) intercepts every key
   gesture in the extension. ASCII letters and `-` get routed into
   `InputManager.appendRomaji`; everything else falls through to KeyboardKit.
2. `RomajiInputBuffer` accumulates romaji and exposes a live `displayKana`.
3. On each change, `InputManager` schedules an async conversion through
   `KanaKanjiAdapter` (wraps AzooKey's converter). There is no debounce:
   the kana preview is already on screen, the converter extends its
   lattice incrementally, and the actor serializes requests, so eager
   conversion trades a few ms off-main for one-for-one candidate latency.
   Once the user starts cycling candidates (space → 次候補), the published
   `candidates` array is frozen so a late-landing result can't rebuild the
   rows and cancel an in-flight tap.
4. Candidates come back, are re-ranked by per-user learning data
   (`ConversionPreferenceStore`), and exposed as `@Published candidates`.
5. The marked-text preview is pushed to `UITextDocumentProxy` via the
   `onMarkedTextDidChange` callback wired in `KeyboardViewController`.
6. Space cycles candidates (`selectNextCandidate`); return commits
   (`commitComposingForReturn`); tapping a candidate in `CandidateBar`
   commits directly. Backspace first cancels candidate selection, then
   shrinks the buffer.

### Zenzai (neural conversion)

Since 1.0.9 the converter runs Zenzai (zenz-v3.1-xsmall GGUF, llama.cpp CPU)
inside the extension. Key facts:

- The converter dependency is our fork
  `itsukison/AzooKeyKanaKanjiConverter` (trait `ZenzaiCPU`), whose
  `llama.xcframework` is Metal-free — upstream's binary has Metal compiled in
  and **aborts at model load inside keyboard extensions**. See the fork's
  `BUILDING.md` before touching this.
- The weight `Sources/JapaneseKeyboardCore/Resources/zenz-xsmall.gguf` is
  committed (gitignore exception). If it's missing, conversion silently falls
  back to classical — check the DEBUG `📕 ZENZAI` log in `prewarmZenzai()`.
- Launch is classical-only: `prewarm()` loads just the dictionary; the zenz
  weight + first decode are deferred to `prewarmZenzai()`, fired from
  `viewDidAppear` so the model load never competes with the first frame.
- One converter per process (`SharedConversionEngine` in
  `KeyboardViewController.swift`): iOS leaks input view controllers, and a
  per-controller llama context stacks dirty memory until jetsam kills the
  keyboard mid-launch. Never build a second `KanaKanjiAdapter` in the
  extension.
- Two gates, both in front of `zenzaiMode: .on`: the user toggle
  (`KeyboardSettingsStore.readZenzaiEnabled`, default true, ProfileScreen
  「高精度変換」) and the jetsam-headroom check
  (`os_proc_available_memory() > 50 MB`) in `KanaKanjiAdapter`.

Critical edge cases (do not regress):

- **Japanese Romaji previews letters on touch-down.** In paired iOS 26.5
  simulator replays, the built-in keyboard settled a letter on lift or when
  another finger landed. Two overlapping contacts on the same letter produced
  two letters in either lift order. The extension tracks contact identity and
  uses the destination key after a short slide. Stationary long holds select a
  literal alternate. The user can enable local word swiping in Romaji settings.
- **Romaji Return confirms the displayed reading**, including literal pending
  `n`. The first Space highlights a learned choice when present. Typing the
  next letter after Space commits the choice and starts a fresh marked range.
- **Japanese flick keys preview in the popup.** On iOS 26.5 the host field
  stays unchanged during a held flick. Apply kana to marked text on lift or when
  the next key starts, using the older touch’s last direction. Later moves,
  cancellation, or lift from that older touch must not affect the new stroke.
  A pending touch canceled by the system inserts nothing. Only a settled stroke
  triggers conversion. A center tap followed by a left flick on あ produces あい.
- **フリックのみ** defaults off. Two quick center taps on あ produce い when off
  and ああ when on. 小ﾞﾟ cycles the preceding kana even if the thumb slides
  (つ→っ→づ→つ, う→ぅ→ゔ→う, は→ば→ぱ→は). It settles before the next kana.
- **Flick direction thresholds are uniform** (`FlickDirectionResolver`, 18 pt in
  all four directions, plus a 10 pt hysteresis release radius). The per-direction
  values this replaced (left 24, top 44, right 64, bottom 24 pt) made 上 and 右
  unreachable at normal flick lengths — the flick silently fell back to the
  centre character. At typical flick lengths the 45° cone determines direction.
- KeyboardKit's `tryChangeKeyboardCase` is overridden to no-op
  (`JapaneseActionHandler.swift`). Without this, every gesture re-uppercases
  the alphabetic layer and the romaji buffer breaks.
- On Japanese Romaji, a Backspace tap deletes on lift. Holding it repeats and
  suppresses the final tap. Flick uses its own press/repeat path.
- `viewWillAppear` re-applies `configureJapaneseKeyboardBehavior` after
  `super` runs, because `KeyboardContext.sync(with:)` resets shift state.

---

## 6. Where to read more

Active improvement backlog: [Mobile improvements](docs/projects/mobile-improvements/README.md).
Start there for the toolbar login/permission regression, default haptics, collaborative
prompt evaluation, focused PostHog insights, onboarding, and retention investigation.
Work through the backlog one item per session. Only explicitly marked shipped
items describe released behavior; the prompt/model rollout is live as noted in §4.

Authoritative docs (other docs in `docs/` should be considered noise):

| File | Purpose |
|---|---|
| `docs/architecture.md` | Module boundaries, state machines, why things live where |
| `docs/backend.md` | Supabase Edge Function contract, secrets, deployment |
| `docs/ai-rewrite.md` | Product UX, prompt design, replacement algorithm |
| `docs/projects/mobile-improvements/prompt-lab/ROLLOUT.md` | Active prompt/model experiment, release evidence, rollback, and October review |
| `docs/privacy.md` | Privacy promise, App Store nutrition label, auditing checks |
| `docs/development.md` | Build, test, simulator setup, common gotchas, memory profiling, CI |
| `docs/archive/` | Historical plans — do not treat as current truth |

Read in that order if you are new. If a fact in any doc contradicts the
code, the code wins — fix the doc.

---

## 7. Commands you'll actually run

```bash
# generate Xcode project (after editing project.yml or moving files)
xcodegen generate

# open in Xcode
open KeigoButton.xcodeproj

# package-level tests (Core IME logic only — extension and AI flows are
# tested via the JapaneseKeyboardCoreTests / JapaneseKeyboardUITests targets
# inside Xcode)
swift test

# deploy backend ONLY from the reviewed release; read the rollout runbook first
# do not deploy the dirty local backend wholesale (see §4)
cd supabase
supabase functions deploy keyboard-rewrite
```

---

## 8. Open production-readiness items

Tracked here so they don't get lost. None block TestFlight, all block
public launch.

- Enable DB-backed AI usage guard in production (`USAGE_GUARD_MODE=db`;
  migration already exists under `supabase/migrations/`).
- Schedule retention jobs (`delete_ai_rewrite_events_older_than(30)`,
  `delete_old_ai_rewrite_usage_buckets(48, 35)`) via `pg_cron`.
- Environment-specific Supabase URL + publishable key (currently hard-
  coded as defaults in `CloudRewriteConfiguration`). Should read from
  Info.plist via xcconfig so dev/staging/prod can diverge.
- Real-device memory profile run: confirm < 40 MB peak with the AI
  overlay rendered. Checklist in `docs/development.md` §Memory profiling.
- Submit the App Store privacy nutrition label per `docs/privacy.md`.
- Structured-log export to Sentry / Logflare for the Edge Function
  (currently console-log only).

---

## 9. House rules

From `CLAUDE.md`:

- Surgical changes only. Don't refactor adjacent code you didn't touch.
- No speculative abstractions, no flexibility that wasn't requested, no
  error handling for impossible cases.
- Match existing style even if you'd do it differently.
- Keep the profile/settings main page compact. Keyboard-specific controls
  belong in the keyboard detail settings page, not as extra top-level profile
  rows.
- Ask before destructive operations (deletes, force-pushes, dropping
  dependencies). The `docs/assets/screenshots/punctuation/` scratch images and
  `supabase/functions/_deprecated/` rollback folder are historical recovery
  material — leave them alone unless the user asks for cleanup.
- Default to no comments. Add one only when the *why* is non-obvious.
