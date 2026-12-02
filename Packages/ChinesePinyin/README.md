# Simplified Chinese Pinyin prototype

Choose **简体中文 · 拼音** in onboarding or the container’s keyboard settings, then reopen the keyboard in a text field. Japanese is the default. Pinyin conversion uses a local Rime session and works independently of the AI service. The prototype uses fixed dictionary weights so the same input can be compared across clean installations.

Type continuous pinyin, swipe the candidate row or expand it to see more choices. Tap a candidate or press Space (选定) to accept. Return (确认) commits the spelling. Shift enters uppercase letters, including within a Chinese phrase. A prefix choice leaves the rest composing. The Rewrite button accepts the highlighted conversion and reads the whole field, including text after the cursor. The existing prompt determines the rewrite language and style. Consent, Full Access and sign-in still apply.

## Engine and data

SwiftPM pins the static macOS, iOS and iOS Simulator slices of librime 1.18.0 by SHA-256. The extension bundles a precompiled dictionary and prism. Schema deployment runs on the developer’s Mac. The compact schema enables Rime sentence composition and typo correction, including common transposed finals and the adjacent final n/m slip. The extension uses its private temporary directory for Rime session files.

The dictionary comes from rime-pinyin-simp revision 0c6861ef7420ee780270ca6d993d18d4101049d0. Tools/rebuild-data.sh verifies the dictionary and engine downloads and regenerates the bundled data. Redistribution notices for the binary, dependencies, schema and dictionary are in Sources/ChinesePinyin/Resources/Notices. [librime XCFramework](https://github.com/ghostflyby/librime-xcframework/releases/tag/1.18.0-pack.0.0.0) · [Dictionary and authorship](https://github.com/rime/rime-pinyin-simp/tree/0c6861ef7420ee780270ca6d993d18d4101049d0)

## Verification

Run the engine tests with `swift test --package-path Packages/ChinesePinyin` from the repository root. Generate the Xcode project and run the KeigoButton scheme for the extension, container, existing Japanese regressions and JapaneseKeyboardAITests. The pinyin Rewrite tests exercise host delays, partial windows, a double tap, replacement and the 1,999/2,000/2,001 boundaries.

### Earlier simulator prototype

The Apple column records the first three visible candidates from a fresh iPhone 17 Pro simulator on iOS 26.5. The prototype column uses the bundled dictionary. For `mingtin`, the initial prototype ranked 明天 seventh. Adding the missing-vowel spelling for `tian` and `dian` moved it to first place.

| Input | Apple Simplified Pinyin | Prototype |
| --- | --- | --- |
| womenmingtianjianmian | 我们明天见面、我们明天见面再说、我们… | 我们明天见面、我们、气门 |
| womem | 我么么、我们、我门 | 我们、气门、我 |
| jianmain | 见main、贱卖呢、见 | 见面、减免、见 |
| nishi | 你是、不是、你试 | 你是、不是、逆势 |
| mingtin | 铭庭、茗饮、名印 | 明天、命运、农田 |

Using the real onboarding language picker, switching to Japanese produced か from `ka`. Switching to Chinese and reopening the host produced 我们 from `womem` and Space. On Apple’s keyboard, Backspace shortened `womem` to `wo me`, and typing the final n followed by Space committed 我们.

In the same simulator, the production extension in a separate text-field host accepted `jianmian` between 我们明天 and ，行吗？. One tap on the configured rewrite prompt committed 我们明天见面，行吗？. Selecting the local practice result replaced the full field. Xcode 26.6 built both the simulator app and the unsigned iPhone Release app. The three simulator test bundles passed all 266 tests, and the standalone Rime suite passed both tests. The DEBUG extension memory probe recorded a 56.7 MB simulator peak during the typing and Rewrite runs. A physical iPhone measurement is still required for the 40 MB budget.

Apple Messages on iOS 18.6 and 26.5 also committed 见面 for `jianmain` and opened the local Rewrite result. The draft remained unsent. Immediately after scripted keyboard registration, Messages initially fell back to Apple’s keyboard with an ExtensionFoundation host-connection exception. Rebooting each dedicated simulator and rerunning the test from a cold host produced the passing results. Notes was unavailable in this simulator image.

[Simulator screenshot while jianmian is still composing](../../docs/assets/screenshots/pinyin/rewrite-during-composition.png)

## iPhone 14 comparison · December 1, 2026

Apple’s Simplified Pinyin QWERTY keyboard and the extension were tested on the same iPhone 14 running iOS 27.2.1 (24B156). Apple’s existing keyboard settings and learned history were preserved. The bundled dictionary has fixed weights. The device reference replaces the earlier simulator expectation that `jianmain` should autocorrect to 见面.

The signed development build installed on the phone was 1.0.21 (24), from feature commit `e5818f8`. The version override was local to the device build.

| Input | Extension and first Apple reading | Apple on the repeat run | Space commit on both |
| --- | --- | --- | --- |
| `womenmingtianjianmian` | 我们明天见面、我们明天见面再说、我们明天 | 我们明天见面、我们明天、我们 | 我们明天见面 |
| `womem` | 我们、我们的、我门 | 我们、我们的、我闷 | 我们 |
| `jianmain` | 捡main、见、件 | 捡main、见、件 | 捡main |
| `nishi` | 不是、你是、你试 | 不是、你是、你试 | 不是 |
| `mingtin` | 铭庭、名印、明引 | 铭庭、茗饮、铭印 | 铭庭 |

The installed extension matched all 15 positions from the first Apple reading and 10 of 15 on the repeat. All five highlighted choices matched on both runs, with one Space after the letters. The standalone regression preserves the first reading. The observed variation limits what fixed dictionary weights can reproduce. [Dictionary supplement and spelling rules](Tools)

With Full Access disabled and airplane mode enabled, a freshly launched host reported no available network path. The extension and Apple each committed 我们明天见面, 捡main and 我们 from `womenmingtianjianmian`, `jianmain` and `womem`. Full Access and airplane mode were restored to their original settings after the run.

### Key-to-candidate latency

After typing `n`, XCTest tapped `i` with one finger, 24 times on each keyboard. All 48 trials produced `ni`. Samples were staggered across trials. Across those samples, the last frame showing the old candidates and the first frame showing the updated candidates were:

| Keyboard | Latest old row after touch-down | Earliest updated row after touch-down |
| --- | ---: | ---: |
| Extension | 105 ms | 125 ms |
| Apple Simplified Pinyin | 122 ms | 140 ms |

These are pooled screen observations for one warmed-up spelling transition. A 60 Hz frame clock in the host timestamped each screenshot. The analysis compared pixels that differed between the settled `n` and `ni` rows and identified an update once at least 90% matched the final row. On 22 calibration taps, the median delay from dispatch to the UIKit touch timestamp was 15 ms (range 12–23 ms). The median contact lasted 67 ms. The 15 ms difference between the earliest updated samples is approximately one display frame, which limits the speed comparison.

### Live Rewrite and memory

With a signed-in development account, Full Access and Cloud AI enabled, a double tap on the prompt before Space sent one request containing exactly 我们明天捡main，行吗？. The returned card could replace the full draft. Dismissal preserved the converted draft, and editing the field while the result was open protected the new contents. Notes also returned a live result for 捡main. Messages returned a live result in an unsent recipientless draft during the earlier correction run.

The host’s proxy delivered cursor movements in batches and changed its context-window size at a stationary caret. The regression uses a 2,000-character synthetic document with delayed moves and variable windows. On the phone, exact 1,999- and 2,000-character payloads returned live results. At 2,001 the keyboard displayed the length error. The extension’s DEBUG footprint sampler reached **30.80 MiB** across cold launches, typing and Rewrite, below the 40 MB target. A separate Instruments typing sample peaked at **26.74 MiB**.

Xcode 26.6 passed 267 app tests and all three cross-app tests on the iOS 26.5 simulator. The cross-app Rewrite test composes `jianmain` in the middle of a draft and accepts the practice replacement. Test-host practice settings and prompt fixtures are limited to the simulator.

[Setup and device reproduction steps](HANDOFF.md)
