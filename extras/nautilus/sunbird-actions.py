# Sunbird right-click extras for Nautilus (needs the nautilus-python package).
# Installed to ~/.local/share/nautilus-python/extensions/ by Sunbird.
#   - Open terminal             (folders / background)
#   - Set as wallpaper          (images and videos)
#   - Copy path                 (any file or folder)
import os
import subprocess
from urllib.parse import unquote, urlparse

from gi.repository import GObject, Nautilus

SCRIPTS = os.path.expanduser("~/.config/quickshell/sunbird/scripts")
MEDIA = (".png", ".jpg", ".jpeg", ".webp", ".gif", ".mp4", ".webm", ".mkv")


def path_of(f):
    return unquote(urlparse(f.get_uri()).path)


def run(args, cwd=None):
    subprocess.Popen(args, cwd=cwd, start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


class SunbirdActions(GObject.GObject, Nautilus.MenuProvider):
    def _terminal(self, item, folder):
        run([os.path.join(SCRIPTS, "open-terminal.sh")], cwd=folder)

    def _wallpaper(self, item, file):
        run([os.path.join(SCRIPTS, "apply-wallpaper.sh"), file])

    def _copy(self, item, paths):
        p = subprocess.Popen(["wl-copy"], stdin=subprocess.PIPE)
        p.communicate("\n".join(paths).encode())

    def get_file_items(self, files):
        items = []
        paths = [path_of(f) for f in files if f.get_uri_scheme() == "file"]
        if not paths:
            return items
        if len(files) == 1 and files[0].is_directory():
            it = Nautilus.MenuItem(name="Sunbird::Terminal", label="Open terminal")
            it.connect("activate", self._terminal, paths[0])
            items.append(it)
        if len(files) == 1 and paths[0].lower().endswith(MEDIA):
            it = Nautilus.MenuItem(name="Sunbird::Wallpaper", label="Set as wallpaper")
            it.connect("activate", self._wallpaper, paths[0])
            items.append(it)
        it = Nautilus.MenuItem(name="Sunbird::CopyPath", label="Copy path")
        it.connect("activate", self._copy, paths)
        items.append(it)
        return items

    def get_background_items(self, folder):
        if folder.get_uri_scheme() != "file":
            return []
        it = Nautilus.MenuItem(name="Sunbird::TerminalBg", label="Open terminal")
        it.connect("activate", self._terminal, path_of(folder))
        return [it]
