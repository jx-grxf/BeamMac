# Security

## Report a vulnerability

Write to contact@johannesgrof.me and not in a public issue. I am one person and answer as soon as I can. Only the newest release gets fixes.

## What BeamMac does on your Mac

- It downloads Wine, the graphics layers, Steam for Windows and, on demand, the BeamMP launcher. Wine and the graphics layers are checked against SHA-256 sums fixed in the code, the BeamMP launcher against the sum of its release. Valve publishes no sum for the Steam installer, so that one relies on HTTPS.
- It never sees your Steam password. You log in in Steam's own window.
- It asks for administrator rights only to install Rosetta, through macOS itself.
- It has no analytics and sends nothing to me.
- Wine is not a sandbox. Windows programs and mods run with your user's rights and can read your files. Only install mods you trust.

Before you post a log, look through it. It can contain your user name and folder names.

## Official downloads

BeamMac is published at [github.com/jx-grxf/BeamMac/releases](https://github.com/jx-grxf/BeamMac/releases) and linked from [johannesgrof.me/projects/beammac](https://johannesgrof.me/projects/beammac/).
