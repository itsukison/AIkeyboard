# Mac mini handoff · Simplified Chinese Pinyin

Continue on `feature/simplified-pinyin`. Read the root `AGENTS.md` and the [prototype results and Apple comparison](README.md). Japanese is the default. Chinese typing should work offline. The acceptance case is a single tap on Rewrite **before pressing Space**. It accepts the highlighted candidate and captures the entire Chinese draft, including text after the cursor, up to 2,000 characters.

## Build and test from a clean checkout

The validated environment was an Apple silicon Mac mini, Xcode 26.6, XcodeGen, and an iPhone 17 Pro simulator on iOS 26.5. Messages was also tested on iOS 18.6. For a new checkout:

```sh
git clone --branch feature/simplified-pinyin https://github.com/itsukison/AIkeyboard.git AIkeyboard-pinyin
cd AIkeyboard-pinyin
```

Use a disposable simulator. The separate UI test host writes practice settings and a sample prompt to the simulator's shared App Group. The container needs a nonempty PostHog token and a Firebase plist with a syntactically valid key to launch. For an offline test checkout, create ignored fixtures if absent:

```sh
if [ ! -e Config/Local.xcconfig ]; then
  cat > Config/Local.xcconfig <<'XCCONFIG'
POSTHOG_PROJECT_TOKEN = phc_simulator_fixture
POSTHOG_HOST = http:/$()/127.0.0.1:1
XCCONFIG
fi
if [ ! -e GoogleService-Info.plist ]; then
  cp GoogleService-Info.example.plist GoogleService-Info.plist
  /usr/libexec/PlistBuddy -c 'Set :API_KEY AIzaSy000000000000000000000000000000000' GoogleService-Info.plist
fi
xcodegen generate
swift test --package-path Packages/ChinesePinyin
xcrun simctl list devices available
```

Set `SIM_ID` to the UUID of your dedicated simulator. On the prepared mini, its name is **Keigo Pinyin Prototype**. Run the full scheme and build the device binary:

```sh
SIM_ID="$(xcrun simctl list devices available | sed -nE 's/.*Keigo Pinyin Prototype \(([0-9A-F-]+)\).*/\1/p' | head -1)"
: "${SIM_ID:?Set SIM_ID to an available iPhone simulator UUID}"
xcodebuild test -project KeigoButton.xcodeproj -scheme KeigoButton \
  -destination "id=$SIM_ID" -parallel-testing-enabled NO -derivedDataPath build/App
xcodebuild build -project KeigoButton.xcodeproj -scheme KeigoButton \
  -destination 'generic/platform=iOS' -configuration Release CODE_SIGNING_ALLOWED=NO
```

## Exercise the installed extension from another app

Install the Debug container built by the test command. In simulator Settings → General → Keyboard → Keyboards, enable the project's keyboard and Apple's Chinese, Simplified → Pinyin – QWERTY. Leave Apple's Japanese keyboard off on this disposable simulator so the fixture can identify the extension by its registered language. Disconnect the simulated hardware keyboard if the on-screen keys are hidden. After changing keyboard registration, restart the simulator and open the host cold.

```sh
xcrun simctl install "$SIM_ID" build/App/Build/Products/Debug-iphonesimulator/KeigoButton.app
(cd Tests/PinyinHost && xcodegen generate)
xcodebuild test -project Tests/PinyinHost/PinyinCheck.xcodeproj -scheme Host \
  -destination "id=$SIM_ID" -parallel-testing-enabled NO -derivedDataPath build/PinyinHost
```

The three UI tests use the real extension and Apple's keyboard. They exercise onboarding selection in both directions, `womem` → 我们, native Backspace and Space, and a mid-draft Rewrite from 我们明天｜，行吗？ with `jianmain` composing. The expected full field is 我们明天捡main，行吗？. The practice replacement is deliberately a fixed Japanese string. The latest simulator results and memory reading are in the [package README](README.md).

## Reproduce the device acceptance checks

1. **Host behavior.** In a disposable unsent Messages draft, type `jianmain`, confirm 捡main is highlighted, and tap Rewrite before Space. Check dismissal, accepting a replacement, rapid double taps and changing the field while a result is open. Repeat in Notes on a device. Use synthetic drafts throughout.
2. **Live Rewrite.** Use the team's development configuration, a test account, AI consent and Full Access. With a synthetic draft and text on both sides of the cursor, verify a single request contains the entire converted message. Check 1,999 and 2,000 characters after conversion, then confirm 2,001 is rejected without truncation. If the host exposes only part of the draft, check that no partial rewrite is sent. The iPhone 14 results are in the package README.
3. **Typing and memory.** With Full Access off and airplane mode on, cold-launch the keyboard and type the continuous phrase and typos in the README. Compare the first three candidates, taps and key-to-candidate latency against Apple on the same device. Use Apple’s on-device ranking as the reference for ambiguous phrases. With the DEBUG memory probe, record peak footprint on an older supported iPhone during cold launch, rapid typing, language switching and the Rewrite overlay. The target is below 40 MB. The simulator reached 56.7 MB.
4. **Report and finish.** Add device/OS, keyboard settings, inputs, measured peak and any reproductions to the PR. Fix and rerun failures before marking it ready. The measured iPhone 14 footprint and the candidate reference are recorded in the package README.
