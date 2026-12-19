# Termich 0.17.25

- Open a searchable command list with Ctrl+R for the current connection; repeated Ctrl+R switches between this connection and all Termich commands, including while typing in the search field.
- Include live csh/tcsh history and full command pipelines in search and suggestions with the optional shell integration.
- Exclude internal MC directory changes and shell setup from history and suggestions, including previously recorded entries.
- Recognize manually started SSH connections, display their server name even with a plain `#` prompt, and restore the local identity after disconnecting.
