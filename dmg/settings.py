# What the disk image looks like when it opens; read by dmgbuild (see dmg.sh).
app = defines["app"]
files = [app]
symlinks = {"Applications": "/Applications"}
icon = app + "/Contents/Resources/PairPods.icns"
format = "ULFO"

background = "dmg/background.tiff"
window_rect = ((320, 240), (640, 432))  # the background's 400 points plus the title bar
default_view = "icon-view"
icon_size = 112
text_size = 13
icon_locations = {"PairPods.app": (170, 212), "Applications": (470, 212)}
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
