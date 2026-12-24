# Packages

What Scion's packages are made from, and how to publish a new version in each place. Every manifest here points at the
files of a GitHub release; `.github/workflows/packages.yml` installs the released version with each of them and runs a
real macOS program, on every pull request that changes them.

| Where | Files | Users install it with |
|---|---|---|
| Linux desktop entry and icon | `scion.desktop`, `scion.png` (from `scion.svg`) | used by the AppImage (`scripts/appimage.sh`) |
| Windows installer | `windows/scion.iss`, `windows/build.ps1` | `scion-<version>-windows-x64-setup.exe` from Releases (double click) |
| [Scoop](https://scoop.sh/) (Windows) | `scoop/scion.json` | `scoop install https://raw.githubusercontent.com/inigo99/scion/main/packaging/scoop/scion.json` |
| [winget](https://learn.microsoft.com/windows/package-manager/) (Windows) | `winget/*.yaml` | `winget install Inigo99.Scion`, once it is in [winget-pkgs](https://github.com/microsoft/winget-pkgs) |
| [AUR](https://aur.archlinux.org/) (Arch Linux) | `aur/PKGBUILD`, `aur/.SRCINFO` | `yay -S scion-macos-bin` (or any AUR helper), once it is published |
| Flatpak (Linux, x86_64 and ARM) | `flatpak/io.github.inigo99.Scion.json`, `.desktop`, `.metainfo.xml` | `flatpak install --user scion-<version>-x86_64.flatpak` (or `aarch64`), from Releases |

The Flatpak is the AppImage in the freedesktop.org runtime, built by `release.yml` for each release; installing a
bundle fetches the runtime from Flathub. Scion is not on Flathub itself: Flathub wants open-source apps built from
source there (Scion's LLVM and Swift libraries take hours) and does not take manifests written with AI tools. The
sandbox sees the home folder (apps elsewhere: `flatpak override --user --filesystem=/path io.github.inigo99.Scion`),
the network, the GPU, sound, input devices and X11, and may write menu entries and icons (`scion install`), show
notifications and put items in the tray. CI builds it from each pull request's AppImage (`ci.yml`) and from the
release's (`packages.yml`) and runs macOS programs in it (`flatpak/check.sh`).

## A new release

After the release workflow has uploaded the files of `vX.Y.Z`, `packaging/update.py X.Y.Z` points every manifest here at them (versions,
dates and the SHA-256 that GitHub has). Write what changed in the Flatpak's metainfo by hand. Then:

- **winget:** open a pull request to [microsoft/winget-pkgs](https://github.com/microsoft/winget-pkgs) that adds the three files as
  `manifests/i/Inigo99/Scion/X.Y.Z/` (or `wingetcreate update Inigo99.Scion -v X.Y.Z -u <setup.exe URL> --submit`). Microsoft's bots
  validate it before merging.
  Before that, `winget install --manifest packaging\winget` shows SmartScreen's warning, because the installer is not signed; from winget's repository it does not.
- **AUR:** push `PKGBUILD` and `.SRCINFO` to the AUR repository: `git clone ssh://aur@aur.archlinux.org/scion-macos-bin.git`, copy
  them in, commit and push (it needs an AUR account with an SSH key; the first push creates the package).

Commit the updated manifests here too, so the next pull request tests them.
