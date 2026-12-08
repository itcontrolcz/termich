# Termich 0.15.5

- Reduce Control-C delay during large or continuously highlighted output. Send the interrupt before repainting and keep input independent of output processing.
- Process output in smaller batches without an artificial pause. Keep recent terminal rows in memory while preserving unlimited older scrollback on disk.
