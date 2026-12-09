# Termich 0.16.0

- Rolování touchpadem v MC odpovídá délce gesta a používá krátké dávky místo omezování na jediný krok. Interakce zastaví čekající pohyb a vzdálené aplikace nedostávají setrvačné události po uvolnění.
- Export všech výsledků historie příkazů podle aktuálního hledání a filtru spojení do UTF-8 TXT, přes všechny stránky výsledků. Velký export běží na pozadí s omezenou spotřebou paměti.
- Nastavení → SSH obsahuje editor ~/.ssh/config i souborů Include, včetně vnořených konfigurací, uvozovek a glob vzorů. Editor chrání neuložené úpravy a před uložením odhalí změny jiným programem.
