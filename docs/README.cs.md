# Termich – česky

Termich je nativní terminál od **ITcontrol** pro více místních a SSH relací. Aktuální verze **0.8.1** funguje na macOS 13+; ověřené sestavení je pro Apple Silicon. Linux a Windows jsou zatím plán, nikoli hotové verze.

## Co umí

- Otevřené relace vlevo; panel připnutý, na kliknutí nebo automaticky skrývaný.
- Samostatné hledání spojení a hledání v aktivním terminálu.
- Až čtyři panely, propojené posouvání a nezávislé psaní.
- Výběr shellu a SSH aliasů z historie a konfigurace.
- Vlastní barevné profily, písmo a velikost přímo v editoru profilu.
- Import `.itermcolors`, šest vestavěných témat, češtinu a angličtinu.

## Spuštění a sestavení

K používání hotové `.app` nejsou potřeba Node, Java, Python, Rust ani Homebrew. Volitelné shelly, například fish, musejí být nainstalované, pokud je chcete vybrat.

Vývojář s Xcode nebo Command Line Tools spustí `./build.command`. Skript připraví aplikaci a ZIP vedle složky projektu. Lokální podpis není Apple notarizace pro veřejné vydání.

## Nastavení

- **Obecné → Jazyk:** systémový, čeština nebo English; změna po restartu.
- **Shell:** výchozí místní shell.
- **Profily → Upravit profil:** vždy viditelné písmo, velikost, náhled a barvy.
- Pravé kliknutí na ikonu levého panelu: způsob zobrazování seznamu.

Pro propojené posouvání zapněte řetízek alespoň ve dvou viditelných panelech. Běžné psaní se nepropojuje. Odlišné zalamování souborů může způsobit rozdílné zarovnání řádků.

Původní identifikátor `local.greenterm.app` a složka `Application Support/GreenTerm` jsou zachované kvůli nastavení a historii. Starou spuštěnou verzi nejdřív ukončete.

[Návod](USAGE.md) · [Sestavení](BUILD.md) · [Plán](ROADMAP.md) · [English](../README.md)

## Témata zdarma

Termich podporuje bezplatná témata ve formátu iTerm2 `.itermcolors`, například z kolekce [iTerm2-Color-Schemes](https://github.com/mbadolato/iTerm2-Color-Schemes/tree/master/iterm2). Stažený soubor importuj v Nastavení → Profily.

## Společné posouvání

Ikonou řetězu propoj vybrané viditelné panely. Posun se potom přenáší mezi nimi, například pro porovnání konfigurací. Psané příkazy se nesdílí. Jiná délka souboru, zalamování nebo rozložení editoru mohou ovlivnit zarovnání.
