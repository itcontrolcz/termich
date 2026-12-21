# Termich 0.17.29

- Add a sortable connection memory overview showing estimated terminal-buffer RAM, row-index memory, retained row counts and disk history for each open connection. Show application RAM and its lifetime peak separately.
- Refresh the overview only while open, using counters without scanning terminal history.
