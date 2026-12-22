"""Finder window layout. Loaded by dmgbuild from the temporary staging directory."""
import os

app = os.path.abspath('伴读.app')
files = [app]
format = 'ULFO'
symlinks = {'Applications': '/Applications'}
icon = os.path.join(app, 'Contents/Resources/AppIcon.icns')
background = os.path.abspath('background.png')
window_rect = ((180, 160), (620, 404))
icon_locations = {'伴读.app': (151, 177), 'Applications': (469, 177)}
icon_size = 100
text_size = 14
show_status_bar = show_toolbar = show_pathbar = show_sidebar = show_tab_view = False
default_view = 'icon-view'
include_icon_view_settings = True
include_list_view_settings = False
