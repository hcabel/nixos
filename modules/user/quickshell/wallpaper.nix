# Single source of truth for the active wallpaper image. Change this path to
# update hyprpaper, the GRUB splash, the Plymouth boot splash, and the greeter,
# all together. The QML bar and greeter image sources still need
# qs/core/Style.qml's wallpaperSource kept in sync by hand — QML can't import a
# Nix value.
#
# The image has to live inside qs/. Quickshell interns the config tree rooted at
# the directory it is launched from, so a relative source that climbs out of
# that root resolves to nothing: the Image fails silently and the bar falls back
# to a flat Style.surface. Keeping it a sibling of qs/ is what broke it before.
./qs/anime-cafe.jpg
