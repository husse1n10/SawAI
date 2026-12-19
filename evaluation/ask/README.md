# Ask SawAI question set (RQ5)

`test.json` holds 120 driver questions with the answer each should get: 40 in
English, 30 in Arabic, 25 in Lebanese Arabic and 25 in Arabizi, over all 11
question types.

It was written on 19 December 2026, before either parser was run on it, and
then frozen. To check it hasn't changed (line endings as LF):

```
python -c "import hashlib; print(hashlib.sha256(open('evaluation/ask/test.json','rb').read().replace(b'\r\n', b'\n')).hexdigest())"
```

SHA-256: `cc54f022e3ba49d79a2ba0915253e00d407ac744bc4d68265bd91b01433f5ba0`

Some questions are there because they are hard: numbers written as words
("half past six", "الستة"), "gas" and "uni", "jem3a" meaning both campus and
Friday, and the Lebanese "ع" stuck to a place name ("عصيدلية نور"). The
parsers must not be tuned on this set; the development questions are the ones
in the app and in `test/ask_test.dart`.

## Scoring

- **Type:** the question type is right.
- **Full:** the type and every labelled slot are right (place, destination,
  time, kind of shop, weekday). Slots the label leaves out are not scored.

The phone's parser runs inside the tests:

```
flutter test test/ask_eval_test.dart --dart-define=WRITE_EVAL=true
```

That prints the scores, writes `results-offline.json`, and writes
`redacted.json`: each question as the server would receive it, with the label
in the same tokens. The language model is scored on that file, through a
running SawAI server with a Groq key:

```
node server/scripts/eval-parse.mjs
```

It sends one question every 3.5 s (the server allows 20 a minute) and writes
`results-llm.json`.
