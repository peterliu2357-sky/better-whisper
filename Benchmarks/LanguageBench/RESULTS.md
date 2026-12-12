# Language benchmark, 2026-12-11

Model: openai_whisper-large-v3-v20240930_626MB (the one the iPhone uses), run on this Mac with WhisperKit 1.1.1.
Times are Mac times: compare them with each other, not with the phone.

Files ending in `_tts` are synthetic speech made with macOS `say` (Samantha for English, Tingting for Chinese;
`en_accent_*` is the Chinese voice reading English). `*_noisy` have the volume lowered and white noise added.
`english.wav`, `mixed.wav` and `spanish.wav` are the app's existing test recordings (also synthetic).

Variants:

- A: no prompt, Whisper detects the language
- B: what the app does today (mixed zh-en prompt first, plain rerun for other languages)
- C1: detect the language first, use the prompt only when it is Chinese
- C2: no prompt first, rerun with the prompt when Chinese was heard
- C3: today's behaviour, plus a plain rerun when English was heard but Chinese was written
- C4: as C1 with a shorter prompt without an example sentence

## en_long_tts.wav (20.7 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 1.67 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| B | en | 1 | 2.11 s | OK, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| C1 | en | 1 | 2.38 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| C2 | en | 1 | 1.69 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| C3 | en | 1 | 2.12 s | OK, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| C4 | en | 1 | 2.36 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |

## en_short_tts.wav (4.2 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 0.96 s | Let's push the release to Friday so the team has time to fix the login bug. |
| B | en | 1 | 1.40 s | Let's push the release to Friday so the team has time to fix the login bug. |
| C1 | en | 1 | 1.67 s | Let's push the release to Friday so the team has time to fix the login bug. |
| C2 | en | 1 | 0.97 s | Let's push the release to Friday so the team has time to fix the login bug. |
| C3 | en | 1 | 1.40 s | Let's push the release to Friday so the team has time to fix the login bug. |
| C4 | en | 1 | 1.67 s | Let's push the release to Friday so the team has time to fix the login bug. |

## english.wav (3.8 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 0.90 s | Can you send me the quarterly report before the meeting tomorrow morning? |
| B | en | 1 | 1.36 s | Can you send me the quarterly report before the meeting tomorrow morning? |
| C1 | en | 1 | 1.61 s | Can you send me the quarterly report before the meeting tomorrow morning? |
| C2 | en | 1 | 0.90 s | Can you send me the quarterly report before the meeting tomorrow morning? |
| C3 | en | 1 | 1.36 s | Can you send me the quarterly report before the meeting tomorrow morning? |
| C4 | en | 1 | 1.62 s | Can you send me the quarterly report before the meeting tomorrow morning? |

## mixed.wav (4.1 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | zh | 1 | 0.92 s | 我今天有一个meeting,要review一下这个feature |
| B | zh | 1 | 1.38 s | 我今天有一个 meeting，要 review 一下这个 feature。 |
| C1 | zh | 1 | 2.07 s | 我今天有一个 meeting，要 review 一下这个 feature。 |
| C2 | zh | 2 | 2.26 s | 我今天有一个 meeting，要 review 一下这个 feature。 |
| C3 | zh | 1 | 1.36 s | 我今天有一个 meeting，要 review 一下这个 feature。 |
| C4 | zh | 1 | 1.93 s | 我今天有一个meeting,要review一下这个feature。 |

## mixed_en_heavy_tts.wav (11.3 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | zh | 1 | 1.24 s | 这个Pool Request我已经Review过了,但是Unit Test还没有Pass,你先Fix一下那个Memory Leak,然后我们再Merge到Main Branch。 |
| B | zh | 1 | 1.62 s | 这个 pull request 我已经 review 过了,但是 unit test 还没有 pass,你先 fix 一下那个 memory leak,然后我们再 merge 到 main branch。 |
| C1 | zh | 1 | 2.30 s | 这个 pull request 我已经 review 过了,但是 unit test 还没有 pass,你先 fix 一下那个 memory leak,然后我们再 merge 到 main branch。 |
| C2 | zh | 2 | 2.85 s | 这个 pull request 我已经 review 过了,但是 unit test 还没有 pass,你先 fix 一下那个 memory leak,然后我们再 merge 到 main branch。 |
| C3 | zh | 1 | 1.61 s | 这个 pull request 我已经 review 过了,但是 unit test 还没有 pass,你先 fix 一下那个 memory leak,然后我们再 merge 到 main branch。 |
| C4 | zh | 1 | 2.23 s | 这个Pool Request我已经Review过了,但是Unit Test还没有Pass,你先Fix一下那个Memory Leak,然后我们再Merge到Main Branch。 |

## spanish.wav (3.7 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | es | 1 | 0.94 s | Mañana por la mañana tengo una reunión con el equipo de ventas. |
| B | es | 2 | 2.30 s | Mañana por la mañana tengo una reunión con el equipo de ventas. |
| C1 | es | 1 | 1.64 s | Mañana por la mañana tengo una reunión con el equipo de ventas. |
| C2 | es | 1 | 0.95 s | Mañana por la mañana tengo una reunión con el equipo de ventas. |
| C3 | es | 2 | 2.33 s | Mañana por la mañana tengo una reunión con el equipo de ventas. |
| C4 | es | 1 | 1.64 s | Mañana por la mañana tengo una reunión con el equipo de ventas. |

## switch_midway_tts.wav (7.7 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | zh | 1 | 1.11 s | I just finished the design review with the product team。然后他们觉得这个按钮的颜色还需要再调整一下。 |
| B | zh | 1 | 1.41 s | 然后他们觉得这个按钮的颜色还需要再调整一下。 |
| C1 | zh | 1 | 2.13 s | 然后他们觉得这个按钮的颜色还需要再调整一下。 |
| C2 | zh | 2 | 2.52 s | 然后他们觉得这个按钮的颜色还需要再调整一下。 |
| C3 | zh | 1 | 1.41 s | 然后他们觉得这个按钮的颜色还需要再调整一下。 |
| C4 | zh | 1 | 1.95 s | 然后他们觉得这个按钮的颜色还需要再调整一下。 |

## zh_long_tts.wav (21.9 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | zh | 1 | 1.93 s | 我今天早上起来以后先去跑了半个小时的步,然后回家洗了个澡,吃了早饭,上午主要是在处理邮件,还有准备下午要用的材料,中午和同事一起去吃了一碗牛肉面,味道还不错,下午开了两个会,晚上打算早点休息。 |
| B | zh | 1 | 2.33 s | 我今天早上起来以后先去跑了半个小时的步,然后回家洗了个澡,吃了早饭,上午主要是在处理邮件,还有准备下午要用的材料,中午和同事一起去吃了一碗牛肉面,味道还不错,下午开了两个会,晚上打算早点休息。 |
| C1 | zh | 1 | 3.06 s | 我今天早上起来以后先去跑了半个小时的步,然后回家洗了个澡,吃了早饭,上午主要是在处理邮件,还有准备下午要用的材料,中午和同事一起去吃了一碗牛肉面,味道还不错,下午开了两个会,晚上打算早点休息。 |
| C2 | zh | 2 | 4.28 s | 我今天早上起来以后先去跑了半个小时的步,然后回家洗了个澡,吃了早饭,上午主要是在处理邮件,还有准备下午要用的材料,中午和同事一起去吃了一碗牛肉面,味道还不错,下午开了两个会,晚上打算早点休息。 |
| C3 | zh | 1 | 2.34 s | 我今天早上起来以后先去跑了半个小时的步,然后回家洗了个澡,吃了早饭,上午主要是在处理邮件,还有准备下午要用的材料,中午和同事一起去吃了一碗牛肉面,味道还不错,下午开了两个会,晚上打算早点休息。 |
| C4 | zh | 1 | 2.89 s | 我今天早上起来以后先去跑了半个小时的步,然后回家洗了个澡,吃了早饭,上午主要是在处理邮件,还有准备下午要用的材料。中午和同事一起去吃了一碗牛肉面,味道还不错。下午开了两个会,晚上打算早点休息。 |

## zh_short_tts.wav (5.0 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | zh | 1 | 1.11 s | 明天下午3点我们在会议室讨论一下下个季度的计划。 |
| B | zh | 1 | 1.53 s | 明天下午3点我们在会议室讨论一下下个季度的计划。 |
| C1 | zh | 1 | 2.24 s | 明天下午3点我们在会议室讨论一下下个季度的计划。 |
| C2 | zh | 2 | 2.62 s | 明天下午3点我们在会议室讨论一下下个季度的计划。 |
| C3 | zh | 1 | 1.52 s | 明天下午3点我们在会议室讨论一下下个季度的计划。 |
| C4 | zh | 1 | 2.08 s | 明天下午3点我们在会议室讨论一下下个季度的计划。 |

## en_accent_long_tts.wav (17.9 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 1.39 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards. |
| B | en | 1 | 1.83 s | OK, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards. |
| C1 | en | 1 | 2.09 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards. |
| C2 | en | 1 | 1.39 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards. |
| C3 | en | 1 | 1.83 s | OK, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards. |
| C4 | en | 1 | 2.07 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards. |

## en_accent_short_tts.wav (4.4 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 0.89 s | Can you send me the report before the meeting tomorrow? |
| B | en | 1 | 1.34 s | Can you send me the report before the meeting to mark? |
| C1 | en | 1 | 1.59 s | Can you send me the report before the meeting tomorrow? |
| C2 | en | 1 | 0.88 s | Can you send me the report before the meeting tomorrow? |
| C3 | en | 1 | 1.34 s | Can you send me the report before the meeting to mark? |
| C4 | en | 1 | 1.59 s | Can you send me the report before the meeting tomorrow? |

## en_tiny_tts.wav (1.7 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 0.82 s | Okay, sounds good. |
| B | en | 1 | 1.25 s | Okay, sounds good. |
| C1 | en | 1 | 1.53 s | Okay, sounds good. |
| C2 | en | 1 | 0.81 s | Okay, sounds good. |
| C3 | en | 1 | 1.25 s | Okay, sounds good. |
| C4 | en | 1 | 1.53 s | Okay, sounds good. |

## switch_zh_then_en_tts.wav (6.0 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 0.91 s | Then we can start working on the new keyboard design next week. |
| B | en | 1 | 1.45 s | 我们先把这个版本发出去。 Then we can start working on the new keyboard design next week. |
| C1 | en | 1 | 1.60 s | Then we can start working on the new keyboard design next week. |
| C2 | en | 1 | 0.90 s | Then we can start working on the new keyboard design next week. |
| C3 | en | 1 | 1.45 s | 我们先把这个版本发出去。 Then we can start working on the new keyboard design next week. |
| C4 | en | 1 | 1.62 s | Then we can start working on the new keyboard design next week. |

## zh_tiny_tts.wav (1.6 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | zh | 1 | 0.82 s | 好的,沒問題。 |
| B | zh | 1 | 1.26 s | 好的,没问题。 |
| C1 | zh | 1 | 1.98 s | 好的,没问题。 |
| C2 | zh | 2 | 2.06 s | 好的,没问题。 |
| C3 | zh | 1 | 1.25 s | 好的,没问题。 |
| C4 | zh | 1 | 1.80 s | 好的,没问题。 |

## en_58s_tts.wav (61.3 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 4.16 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut.Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards.Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| B | en | 1 | 9.76 s | OK, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut.Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards.Okay,so here is what I am thinking for next week. First,we should finish the on-boarding flow and ship it to the beta testers,then I want to look at the crash reports,because a few people said the app closes when they switch keyboards. After that,if there is still time,let's clean up the settings page and write some documentation for the new shortcut. |
| C1 | en | 1 | 4.83 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut.Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards.Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| C2 | en | 1 | 4.16 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut.Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards.Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| C3 | en | 1 | 7.34 s | OK, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut.Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards.Okay, so here is 这些事情我现在想要做的。我们首先,我们需要尽量的设备和 给我们的测试。然后,我们需要看出了 。因为有些人说 这些人说 这些是开放了。如果我们现在的时间,我们现在来点击买了一些 络子和写的课程。 |
| C4 | en | 1 | 4.81 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut.Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports. Because a few people said the app closes when they switch keyboards.Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash reports, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |

## en_accent_long_noisy_tts.wav (17.9 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 1.38 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and shoot it to the basic filter. Then I want to look at a fresh report, because a few people said the app closes when we reach people. |
| B | en | 1 | 2.82 s | Okay, so here is what I am thinking 4 next week. First, we should finish our onboarding flow and shoot it to the basic filter. Then I want to use app a crash report, because as you people said the app closes when we reach people. |
| C1 | en | 1 | 2.10 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and shoot it to the basic filter. Then I want to look at a fresh report, because a few people said the app closes when we reach people. |
| C2 | en | 1 | 1.36 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and shoot it to the basic filter. Then I want to look at a fresh report, because a few people said the app closes when we reach people. |
| C3 | en | 1 | 4.70 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and shoot it to the basic character. Then I want to look at a flash report, because a few people said the app closes when we reach people. |
| C4 | en | 1 | 2.08 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and shoot it to the basic filter. Then I want to look at a fresh report, because a few people said the app closes when we reach people. |

## en_accent_quiet_noisy_tts.wav (4.4 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 0.88 s | Can you send me the report before the meeting tomorrow? |
| B | en | 1 | 1.34 s | Can you send me the report before the meeting to mark? |
| C1 | en | 1 | 1.59 s | Can you send me the report before the meeting tomorrow? |
| C2 | en | 1 | 0.89 s | Can you send me the report before the meeting tomorrow? |
| C3 | en | 1 | 1.33 s | Can you send me the report before the meeting to mark? |
| C4 | en | 1 | 1.60 s | Can you send me the report before the meeting tomorrow? |

## en_long_quiet_noisy_tts.wav (20.7 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 1.67 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash report, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| B | en | 1 | 2.13 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash report, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| C1 | en | 1 | 2.39 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash report, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| C2 | en | 1 | 1.68 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash report, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| C3 | en | 1 | 2.12 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash report, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |
| C4 | en | 1 | 2.36 s | Okay, so here is what I am thinking for next week. First, we should finish the onboarding flow and ship it to the beta testers. Then I want to look at the crash report, because a few people said the app closes when they switch keyboards. After that, if there is still time, let's clean up the settings page and write some documentation for the new shortcut. |

## en_quiet_noisy.wav (3.8 s)

| Variant | Heard | Passes | Time | Text |
|---|---|---|---|---|
| A | en | 1 | 0.90 s | Can you send me the quarterly report before the meeting tomorrow morning? |
| B | en | 1 | 1.36 s | Can you send me the quarterly report before the meeting tomorrow morning? |
| C1 | en | 1 | 1.62 s | Can you send me the quarterly report before the meeting tomorrow morning? |
| C2 | en | 1 | 0.91 s | Can you send me the quarterly report before the meeting tomorrow morning? |
| C3 | en | 1 | 1.36 s | Can you send me the quarterly report before the meeting tomorrow morning? |
| C4 | en | 1 | 1.62 s | Can you send me the quarterly report before the meeting tomorrow morning? |
