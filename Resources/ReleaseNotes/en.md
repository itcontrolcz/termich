# Termich 0.17.7

- Command suggestions now activate with Down. Up/Down navigate the list; Enter inserts the selected suggestion without executing it. Clicking a row selects and inserts it in one action. Tab remains native shell completion.
- Bare domains and subdomains are highlighted, including hosts in access logs. The new Domains and subdomains profile category controls their color and visibility.
- HTTP status codes are colored in response lines, common access logs and status fields: 2xx success, 3xx information/redirects, 4xx warnings and 5xx errors. Unrelated numbers remain unchanged.
- Domain matching uses an offline IANA TLD snapshot. No DNS lookups, network requests or server changes are needed for highlighting.

Available through the Homebrew source build. Downloadable ZIP updates newer than 0.17.4 still await local signing.
