# Termich 0.15.3

- Connection rows and pane headers show the reported user/server first, with the path and program beneath. MC no longer hides the endpoint. Original SSH aliases remain searchable and available in tooltips.
- Coalesce fast wheel input, cap application wheel events and stop pending movement on a click or keypress. Remote programs do not receive inertial wheel input after release. Selection edge scrolling also stops if a mouse-up event is lost.
- Preserve standard application color pairs in normal-screen dialogs such as FreeBSD make config, as well as alternate-screen applications. Foreground-only shell output still follows the selected theme.
