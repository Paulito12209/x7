#!/usr/bin/env bash
# Meldet harte Farben außerhalb von Organi7er/Core/Theme.swift (Regeln: siehe CLAUDE.md / Theme.swift).
# Ignoriert: Zeilen mit "color-check: ok" (z. B. Masken, die nur Alpha nutzen) und alles ab "#Preview".
# Exit-Code 1, wenn etwas gefunden wurde.
cd "$(dirname "$0")/.." || exit 2
find Organi7er -name '*.swift' ! -path '*/Core/Theme.swift' -print0 | xargs -0 perl -ne '
  BEGIN { $n = 0 }
  $p = 0 if $. == 1;
  $p = 1 if /#Preview/;
  if (!$p && !/color-check: ok/ &&
      /\.(white|black)\b|\bColor\((hex|white|red):|\bColor\.primary\b|foregroundStyle\(\.(primary|secondary)\)|Theme\.(navy|navyLight|blue|primary|yellow|yellowInk|onYellow|onAccent|green|red)\b/) {
    print "$ARGV:$.: $_"; $n++;
  }
  close ARGV if eof;
  END { if ($n) { print STDERR "\n$n Stelle(n) mit harten Farben – Theme-Token verwenden.\n"; exit 1 } print "OK: keine harten Farben außerhalb von Theme.swift.\n" }
'
