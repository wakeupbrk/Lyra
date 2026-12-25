import os
files = [defines["app"]]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(defines["art"], "Vega.icns")
background = os.path.join(defines["art"], "Installer.png")
window_rect = ((290, 150), (680, 420))
icon_locations = {"Vega.app": (194, 207), "Applications": (486, 207)}
icon_size = 104
text_size = 14
show_toolbar = False
show_status_bar = False
show_pathbar = False
show_sidebar = False
