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

After the release workflow has uploaded the files of `vX.Y.Z`, take their SHA-256 from the release
(`gh api repos/inigo99/scion/releases/tags/vX.Y.Z --jq '.assets[]|[.name,.digest]|@tsv'`) and:

- **Scoop:** set `version`, the URL, `hash` and `extract_dir` in `scoop/scion.json`.
- **winget:** set `PackageVersion` in the three files, and the URL, `InstallerSha256`, the paths in
  `NestedInstallerFiles` and `ReleaseDate` in the installer manifest. Then open a pull request to
  [microsoft/winget-pkgs](https://github.com/microsoft/winget-pkgs) that adds the three files as
  `manifests/i/Inigo99/Scion/X.Y.Z/` (or let [wingetcreate](https://github.com/microsoft/winget-create) do it:
  `wingetcreate update Inigo99.Scion -v X.Y.Z -u <zip URL> --submit`). Microsoft's bots validate it before merging.
- **AUR:** set `pkgver` (and `pkgrel=1`) and the two `sha256sums` in `PKGBUILD` and the same in `.SRCINFO` (or run
  `makepkg --printsrcinfo > .SRCINFO` on Arch). Then push both files to the AUR repository:
  `git clone ssh://aur@aur.archlinux.org/scion-macos-bin.git`, copy them in, commit and push (it needs an AUR account
  with an SSH key; the first push creates the package).

- **Flatpak:** the release workflow builds the bundles. Set the two AppImage URLs and `sha256` in
  `flatpak/io.github.inigo99.Scion.json` and add a `<release>` to the metainfo, for `packages.yml` and for anyone who
  builds it with `flatpak-builder`.

Commit the updated manifests here too, so the next pull request tests them.
