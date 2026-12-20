# Writing

The agent writes `intent.md`, `spec.md`, and `plan.md` by these rules.
An engineer, a product owner, and the next agent read each file.

## Sentences

- Write in English, including the body under each heading.
- Put one fact in each sentence.
- Keep a sentence under 25 words. Split a longer one.
- Use the present tense.
- Name the actor: "the hook blocks the write", "the engineer commits `plan.md`".
- Put the condition before the action: "When the test fails, fix the product code."
- Keep "only" and "not" next to the word they change.
- Make each "it", "this", and "they" point at one noun. Repeat the noun when two can match.
- Call each thing by one name in the whole file.

## Words

- Write the real file, command, flag, or symbol name in code font.
- Use the plain word: "use", "help", "start", "many", "if", "to", "because".
- Replace a feeling with the mechanism or a number: "a column rename fails the build", "p95 under 200 ms".
- Write "is" or "has" in place of "serves as", "stands as", "boasts", and "features".
- Write the measured change in place of an adverb such as "significantly" or "quickly".
- Write a certain claim plainly, and write "may" once for an uncertain one.
- Name the source of a claim, or delete the claim.

## Punctuation and format

- Use periods and commas. Start a new sentence in place of a dash or a semicolon.
- Use a colon only before a list or an example.
- Use straight quotes.
- Write headings in sentence case.
- Use a numbered list for steps in order and bullets for the rest.
- Bold only a word that the reader must not miss.

## Words to replace

Replace each word on the left with the plain word on the right.

| Word | Plain word |
| --- | --- |
| additionally | also |
| crucial, pivotal | important, or the reason |
| delve into | read, check |
| enhance | improve, or the measured change |
| ensure | check, make sure |
| leverage, utilize | use |
| facilitate | help |
| robust, seamless | the test or limit that shows it |
| landscape, ecosystem | the named systems |
| in order to | to |
| due to the fact that | because |
| it is important to note that | delete it |

## Check before commit

Read the file once against every rule above before you commit it.
Fix each sentence that breaks a rule.
Done when every sentence in the file follows every rule.
