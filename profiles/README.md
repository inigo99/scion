# App profiles

A profile is what one app needs to run on Scion that Scion does not do by itself: environment switches, answers for
methods nothing implements (shims), and plugins. It is a text file named after the app's bundle identifier,
`profiles/<bundle id>.conf` (find the identifier with `scion library --list`), and Scion applies it when it opens that
app. Profiles shipped here are the community's; a user's own go in `~/.config/scion/profiles/` and win over these.

```
# profiles/com.example.app.conf
env SCION_ARCH=arm64              # only SCION_* variables are allowed
shim -[NSFoo bar] = nil           # what a message nothing implements returns (docs/shims.md)
plugin ../plugins/foo.dylib       # a library loaded first (docs/plugins.md), relative to this file
```

To add one: make the app work with `scion diagnose` and a `shims.conf` ([docs/shims.md](../docs/shims.md)), move what you
needed into `profiles/<bundle id>.conf`, add the app to the table in [docs/compatibility.md](../docs/compatibility.md)
and open a pull request. A profile is a small text file with no Apple code: it is the cheapest contribution there is.
Keep a comment on each line saying why it is there (what the app does with the answer).
