# Termich – česky

Termich je nativní terminál od **ITcontrol** pro více místních a SSH relací. Aktuální verze **0.13.0** funguje na macOS 13+; ověřené sestavení je pro Apple Silicon. Linux a Windows jsou zatím plán, nikoli hotové verze.

## Co umí

- Otevřené relace vlevo; panel připnutý, na kliknutí nebo automaticky skrývaný.
- Samostatné hledání spojení a hledání v aktivním terminálu.
- Až čtyři panely, propojené posouvání a nezávislé psaní.
- Výběr shellu a SSH aliasů z historie a konfigurace.
- Vlastní barevné profily, písmo a velikost přímo v editoru profilu.
- Import `.itermcolors`, osm vestavěných témat, češtinu a angličtinu.

## Spuštění a sestavení

K používání hotové `.app` nejsou potřeba Node, Java, Python, Rust ani Homebrew. Volitelné shelly, například fish, musejí být nainstalované, pokud je chcete vybrat.

Vývojář s Xcode nebo Command Line Tools spustí `./build.command`. Skript připraví aplikaci a ZIP vedle složky projektu. Lokální podpis není Apple notarizace pro veřejné vydání.

## Nastavení

- **Obecné → Jazyk:** systémový, čeština nebo English; změna po restartu.
- **Shell:** výchozí místní shell.
- **Profily → Upravit profil:** vždy viditelné písmo, velikost, náhled a barvy.
- Pravé kliknutí na ikonu levého panelu: způsob zobrazování seznamu.

Pro propojené posouvání zapněte řetízek alespoň ve dvou viditelných panelech. Běžné psaní se nepropojuje. Odlišné zalamování souborů může způsobit rozdílné zarovnání řádků.


[Návod](USAGE.md) · [Sestavení](BUILD.md) · [Plán](ROADMAP.md) · [English](../README.md)

## Témata zdarma

Termich podporuje bezplatná témata ve formátu iTerm2 `.itermcolors`, například z kolekce [iTerm2-Color-Schemes](https://github.com/mbadolato/iTerm2-Color-Schemes/tree/master/iterm2). Stažený soubor importuj v Nastavení → Profily.

## Společné posouvání

Ikonou řetězu propoj vybrané viditelné panely. Posun se potom přenáší mezi nimi, například pro porovnání konfigurací. Psané příkazy se nesdílí. Jiná délka souboru, zalamování nebo rozložení editoru mohou ovlivnit zarovnání.

Homebrew Soft nabízí tlumenější zelenou, Homebrew Blue modrou variantu na téměř černém pozadí. Obě najdeš v Nastavení → Profily.

## Vícebarevný prompt

V Nastavení → Prompt vyber Classic, Git nebo Dva řádky. Barvy uživatele, adresáře a Git větve se řídí zvoleným barevným profilem. Vestavěné varianty fungují bez Oh My Zsh. Pokud je Oh My Zsh nainstalovaný, nabídnou se i jeho témata.

Volba Konfigurace shellu ponechá vlastní prompt. Změna platí pro nová místní spojení zsh, otevřené relace a SSH server nemění. Soubor `~/.zshrc` se nepřepisuje. Pokud používáš jiný výchozí shell, můžeš ve stejné záložce zvolit Použít zsh.

## Automatické zvýrazňování

Termich sám rozlišuje chyby, varování, úspěšné stavy, informace, ladicí zprávy, IP/MAC adresy, URL, cesty a časové značky. V podrobných výpisech rozpozná také typ souboru, oprávnění, vlastníka, skupinu, velikost a datum. Funguje i přes SSH bez úprav serveru.

V **Nastavení → Profily → Upravit profil → Automatické zvýrazňování** lze zapnout skupiny, změnit jejich barvy a přidat vlastní slova nebo fráze. Náhled používá skutečný terminálový pohled. Ikona zvýrazňovače v horní liště nebo **⌘⇧H** zvýraznění dočasně pozastaví. Barvy programů mají přednost; v alternativní obrazovce je automatické zvýraznění vypnuté.

## Licence

Termich je dostupný pod [licencí MIT](../LICENSE). Licence knihoven a dalších součástí jsou uvedené v [licenčních oznámeních](THIRD_PARTY.md).

## Aktualizace z aplikace

Ikona aktualizací v horní liště a nabídka **Termich → Zkontrolovat aktualizace…** otevřou kontrolu nové verze. Automatická kontrola probíhá při spuštění a každých pět minut během běhu aplikace. Dostupná verze se ohlásí v liště a nepřeruší psaní. Novinky lze zobrazit před instalací i kdykoliv později; po instalaci nové verze se otevřou automaticky.

V **Nastavení → Obecné** lze zapnout obnovu spojení po aktualizaci. Obnoví se cíle SSH, místní shelly, rozložení, aktivní panel a společný posun; místní adresář jen tehdy, pokud jej shell oznámil. SSH může znovu požádat o přihlášení. **Běžící programy, neuložené úpravy ani předchozí obrazovka terminálu se neobnoví.** Před restartem dokončete práci. Z verze starší než 0.11.0 je potřeba jednou stáhnout nový balíček ručně.

V MC a dalších programech ovládajících myš označujte text přes **Fn + tažení** a kopírujte přes **⌘C** nebo pravé tlačítko. V běžném shellu lze text označovat bez modifikátoru.

## Místní historie příkazů

Ikona hodin nebo **⌘⇧R** otevře prohledávání zaznamenaných příkazů. Přepínač **Všechna spojení** hledá napříč spojeními; příkaz lze zkopírovat nebo vložit do terminálu bez spuštění. Historie se ukládá místně a zůstává mezi přihlášeními. V nastavení nebo přímo v okně historie lze záznam vypnout a historii smazat.

Zaznamenávají se rozpoznané viditelné příkazové řádky od zapnutí funkce. Nejde o import staré historie serveru ani úplný audit: nerozpoznané či víceřádkové prompty, skrytá hesla, celoobrazovkové programy a víceřádkové vložení se přeskakují. Viditelné argumenty příkazů se ukládají; příkaz začínající mezerou se neuloží.

**Option + ←/→** posouvá po slovech. **⌘T** i **Ctrl+T** otevřou nové spojení s výchozím místním shellem na prvním místě; stačí Enter.

## Instalace přes Homebrew

Vedle nenotarizovaného ZIPu nabízíme místní sestavení přes vlastní tap. Vyžaduje Homebrew a Swift 5.9+ z Xcode/Command Line Tools:

```sh
brew tap itcontrolcz/termich https://github.com/itcontrolcz/termich
brew trust --formula itcontrolcz/termich/termich
brew install --formula itcontrolcz/termich/termich
termich
```

U staršího Homebrew bez příkazu `brew trust` tento řádek vynechte. Před spuštěním ukončete starší ZIP variantu. Aplikace se sestaví na vašem Macu; nevypíná se Gatekeeper ani se nemaže karanténa.

Aplikace rozpozná Homebrew instalaci. Tlačítko **Aktualizovat přes Homebrew** spustí na pozadí `brew update` a `brew upgrade --formula itcontrolcz/termich/termich`, zobrazí průběh a po dokončení nabídne restart s obnovou cílů spojení a rozložení. Do potvrzeného restartu zůstanou relace otevřené. Běžící programy a neuložené úpravy se při restartu neobnoví; SSH se připojí znovu. Podrobnosti jsou v [návodu Homebrew](HOMEBREW.md).

Instalátor Homebrew umí zajistit chybějící Apple Command Line Tools. Celý Xcode
není pro Termich potřeba. Pokud už jsou nástroje přítomné, ale zastaralé, aktualizují
se přes systémovou Aktualizaci softwaru; plný Xcode přes App Store. Ruční stažení
z webu Apple je pouze náhradní řešení při potížích. Viz [instalace Homebrew](HOMEBREW.md).

## Historie příkazů

Ikona hodin nebo ⌘⇧R otevře historii jako velký panel s vlastní položkou vlevo.
Hledání nahoře průběžně filtruje řádky a zvýrazní nalezený text. Velká historie
se načítá po 200 příkazech a používá fulltextový index i omezenou cache.
V Nastavení → Obecné lze zapnout šifrování příkazů i indexu; klíč zůstává
v Klíčence tohoto Macu. Šifrování je zpočátku vypnuté a hledání s ním může být
pomalejší. Přepnutí převede existující historii. Při ztrátě klíče ji nelze přečíst.
Heslo uvedené přímo v argumentu příkazu může být uložené; skryté zadávání hesel
se nezaznamenává. Před zapnutím zavřete starší kopie Termichu.
