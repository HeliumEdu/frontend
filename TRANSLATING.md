# Translating Helium

Helium is a free, open-source student planner for classes, homework, grades, and notes. Thank you for helping
translate it.

Translations are done on [Crowdin](https://crowdin.com/project/heliumedu): join the project and pick your language.
Each translation is reviewed before it ships in the app.

## Audience and Voice

- **Readers:** students, from middle school to grad school and homeschool.
- **Voice:** friendly, direct, and plain. Short sentences; no jargon.
- **Translate meaning, not words.** Natural phrasing in your language beats a literal match to the English.
- **Consistency:** use the glossary terms, and reuse the same word for the same feature everywhere.

## Keep Exactly As They Are

- **"Helium"** is never translated.
- **Placeholders** such as `{title}`, `{count}`, `%@`, `%lld` and `%(name)s`: keep them; you may move them within
  the sentence.
- **Plural and select syntax** (`{count, plural, =1{...} other{...}}`): translate only the text inside the braces,
  and fill every plural form your language needs.

## App Text

- **Buttons and labels:** a short verb or noun, about as long as the English. They share a row on small phones.
- **Capitalization:** sentence case for headings and buttons, even where the English uses Title Case, unless your
  language's convention differs.
- **Dates, times, numbers, and grades** are formatted by the app. Translate the words only.
- **Errors:** keep the calm, blame-free tone of the English.

## Store Listings

- **Hard limits** are given in each file's description on Crowdin (for example, 30 characters for the app name).
- **Keywords:** use the terms students in your language actually search for, not literal translations.

## Questions and Feedback

- **About one string:** leave a comment on it in the Crowdin editor, or use "Report issue".
- **Anything else** (a new language, a terminology question):
  [open an issue](https://github.com/inertlabs/frontend/issues/new?template=enhancement.yml).

## Language Notes

- **Spanish (es):** informal **tú**, Latin American Spanish.
- **French (fr):** **vous**, the norm for French apps.
- **German (de):** informal **du**.
- **Czech (cs):** informal **ty**.
- **Portuguese (pt):** informal **você**, Brazilian Portuguese.
- **Other languages:** use the register a friendly student app would use in your language.
