# Simplified Chinese Pinyin prototype

Choose **简体中文 · 拼音** in onboarding or the container’s keyboard settings, then reopen the keyboard in a text field. Japanese is the default. Pinyin conversion uses a local Rime session and works independently of the AI service. The prototype uses fixed dictionary weights so the same input can be compared across clean installations.

Type continuous pinyin, swipe the candidate row or expand it to see more choices. Tap a candidate or press Space to accept. A prefix choice leaves the rest composing. The Rewrite button accepts the highlighted conversion and reads the whole field, including text after the cursor. The existing prompt determines the rewrite language and style. Consent, Full Access and sign-in still apply.

## Engine and data

SwiftPM pins the static macOS, iOS and iOS Simulator slices of librime 1.18.0 by SHA-256. The extension bundles a precompiled dictionary and prism. Schema deployment runs on the developer’s Mac. The compact schema enables Rime sentence composition and typo correction, including common transposed finals and the adjacent final n/m slip. The extension uses its private temporary directory for Rime session files.

The dictionary comes from rime-pinyin-simp revision 0c6861ef7420ee780270ca6d993d18d4101049d0. Tools/rebuild-data.sh verifies the dictionary and engine downloads and regenerates the bundled data. Redistribution notices for the binary, dependencies, schema and dictionary are in Sources/ChinesePinyin/Resources/Notices. [librime XCFramework](https://github.com/ghostflyby/librime-xcframework/releases/tag/1.18.0-pack.0.0.0) · [Dictionary and authorship](https://github.com/rime/rime-pinyin-simp/tree/0c6861ef7420ee780270ca6d993d18d4101049d0)

## Verification

Run the engine tests with `swift test --package-path Packages/ChinesePinyin` from the repository root. Generate the Xcode project and run the KeigoButton scheme for the extension, container, existing Japanese regressions and JapaneseKeyboardAITests. The pinyin Rewrite tests exercise host delays, partial windows, a double tap, replacement and the 1,999/2,000/2,001 boundaries.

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

On the same iPhone, repeat these inputs in Notes and Messages with Apple’s Simplified Pinyin QWERTY keyboard and this prototype. Record iOS version, autocorrection settings, first three candidates, extra taps, and key-to-candidate latency. Verify cold-start offline conversion with Full Access off. With AI access enabled, type 我们明天, compose jianmian, then tap Rewrite before Space. Repeat in the middle of a message and after choosing a different candidate. Test accepting and dismissing the result.

Use the existing DEBUG memory probe on an older supported iPhone. Record the peak during cold launch, rapid typing, language switching and the Rewrite overlay. The project target is below 40 MB. Device memory, host timing and Mandarin typists’ comparison with Apple remain hands-on checks.

[Mac mini setup, simulator commands, and remaining acceptance checks](HANDOFF.md)
