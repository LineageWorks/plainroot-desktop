---
name: plainroot-consumer-localization
description: Localize user-facing PlainrootDE consumer applications with the required English, German, Russian, Arabic, and Hebrew language coverage.
---

# PlainrootDE Consumer Localization

Use this skill when creating or extending a PlainrootDE application that presents
user-facing text. Each consumer owns its message catalog and gettext domain.
Follow the [PlainrootDE localization roadmap](../../../plainroot-docs/plainroot-i18n-roadmap.md)
for runtime and packaging decisions.

## Required language coverage

- Keep English as the source language in translatable message strings. Those
  English source strings are the English UI and the gettext fallback; add an
  `en.po` only if the application uses another source language or its packaging
  explicitly requires a separate English catalog.
- Ship complete translations for German (`de`, Deutsch), Russian (`ru`),
  Arabic (`ar`), and Hebrew (`he`) with the application.
- Include every user-visible string: window titles, controls, menus, dialogs,
  validation and error messages, status text, accessibility names and
  descriptions, and command-line help when the application has a CLI.
- Keep product and project names, commands, option names, paths, code, and
  protocol identifiers unchanged unless the project has an approved localized
  form.

## Catalog and runtime integration

- Use `plainroot-i18n` for locale initialization and domain-based lookup. Do not
  change gettext's process-global default domain from an application library.
- Give each application its own gettext domain and catalogs under `po/`.
  Integrate them through Meson's gettext module, keep `LINGUAS` and the Meson
  language list aligned, and install compiled catalogs with the application.
- Extract source messages into the application's POT catalog. Keep the English
  `msgid` clear and complete; do not build sentences by concatenating
  translatable fragments.
- Use contextual and plural lookup APIs where meaning or grammar depends on
  context or count. Preserve every format placeholder and its meaning in all
  translations; use the project's gettext format checks.
- Pass the resolved language tag to UI and text-layout APIs. Respect the
  shared locale-selection recipe in `Justfile`; extend its existing selector
  for a consumer when needed instead of adding a second locale mechanism.

## Arabic and Hebrew

- Treat `ar` and `he` locale tags, including regional variants such as
  `ar_EG` and `he_IL`, as right-to-left. Centralize any app-level language-tag
  parsing rather than scattering locale string comparisons.
- Check the complete interface in both RTL locales, including keyboard order,
  alignment, dialogs, numbers, product names, and mixed Arabic/Hebrew plus
  Latin text. Confirm Arabic letters use joining forms in mixed-script labels.
- Use the direction and shaping support available in `plainroot-ui` and
  `plainroot-render`. Do not insert invisible bidi control characters unless
  those APIs explicitly support them. If mixed-direction ordering is not
  supported by the current UI stack, record that limitation and avoid claiming
  full RTL support.

## Completion checks

- Review all translated strings for completeness, natural phrasing, correct
  plural forms, and preserved placeholders. Keep approved PlainrootDE terminology
  consistent across catalogs.
- Check that all five languages are represented by the English source and the
  four required catalogs, with no unfinished visible messages.
- Validate catalog syntax and format placeholders with the available gettext
  tools, then build and exercise the consumer in the workspace's staged
  environment for English, German, Russian, Arabic, and Hebrew.
- Ensure runs resolve PlainrootDE libraries and catalogs from the workspace build
  or staged prefix rather than unrelated host installations.
