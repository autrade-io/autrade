# Fallback fonts

The Flutter web engine looks here (`fontFallbackBaseUrl` in
`web/flutter_bootstrap.js`) for a font when a character is missing from the
app's own fonts, instead of asking Google's font servers. The path and file
name must be exactly the ones the engine asks for (its
`font_fallback_data.dart`). Update them when Flutter is upgraded.

- `notosanshebrew/`: Noto Sans Hebrew, for Hebrew in widgets that do not use
  the app theme (for example the report window's toolbar). SIL Open Font
  License 1.1, see `notosanshebrew/OFL.txt`.
