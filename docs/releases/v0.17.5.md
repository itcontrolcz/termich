# Termich 0.17.5

- Modified Home, End, Page Up and Page Down now send the correct xterm key sequences, including Fn-arrow combinations on Mac keyboards.
- Restores Control-Home / Control-End navigation to the beginning and end of files in the MC editor. On compact Mac keyboards, use Control-Fn-Left / Control-Fn-Right.
- Plain Home/End remain line navigation in the editor and file navigation in the MC viewer. Ordinary Option-Left/Right word navigation is unchanged.

- Copying from full-screen editors after narrowing the terminal no longer includes invisible columns from the previous wider layout. Indentation, empty lines and literal box characters in file content are preserved.
