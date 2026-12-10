# Termich 0.17.12

- Chybně ukončené spojení už jen neproblikne: zůstane otevřené s výstupem SSH, návratovým kódem a tlačítkem Připojit znovu. Běžné úspěšné ukončení dál zavírá panel.
- Opravené pořadí registrace sledování procesu a správné čtení návratových kódů.
- Neúspěšné spuštění programu bezpečně ukončí pouze podproces a vypíše chybu.
- Diagnostické události ukládají jen ID relace, typ spojení a návratový kód. Neukládají výstup terminálu, přihlašovací údaje ani obsah klíčů.

Dostupné přes Homebrew. Novější ZIP aktualizace čekají na místní podpis.
