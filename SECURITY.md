# Security

Scion runs untrusted macOS programs with the same rights as the user who starts it: it is a compatibility layer, not a
sandbox. Only run programs you would trust as native Windows programs.

## Reporting a vulnerability

If you find a way for a program run by Scion to do more than the same program could as a native Windows program, or a
problem in how Scion handles files it installs (`scion install`), please report it privately through
[GitHub's private vulnerability reporting](../../security/advisories/new) instead of a public issue. You will get an
answer within a few days.

## Checking a download

Download only from the [Releases](../../releases) page. Each release has a `SHA256SUMS` file with the SHA-256 of every
file in it:

```sh
sha256sum -c SHA256SUMS --ignore-missing        # Linux
Get-FileHash scion-<version>-windows-x64.zip    # Windows (PowerShell): compare with the line in SHA256SUMS
```

Releases built after provenance was added carry a signed statement from GitHub, which says that the
file was built by this repository's release workflow from a given tag, and not uploaded by hand:

```sh
gh attestation verify scion-<version>-linux-x86_64.tar.xz --repo inigo99/scion
```

`scion update` and **Check for updates** compare what they download with the SHA-256 that GitHub has of it, and change nothing if it is another file. New
versions of your Mac apps come from the address in the app or its GitHub repository, over https, and are checked with the author's Ed25519 signature when the app has the
key, or with GitHub's SHA-256; when an author gives neither, Scion says so before you choose. The Windows
installer is not signed yet, so Windows warns about an unknown publisher.

A checksum proves the file is the one the release lists; the attestation proves who built it. Neither says anything about
the apps you run with Scion.

## Isolating the apps you run

Because Scion is not a sandbox, the way to limit what an app can reach is the system's: the
[Flatpak build](packaging/README.md) restricts it to your home folder, the network, the GPU and sound; a separate user
account or a virtual machine goes further. Code signing, entitlements and the hardened runtime inside a macOS app are
ignored, so an app's own permission requests are not a protection.
