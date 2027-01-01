# Security Policy

## Scope

Vani opens audio devices via ALSA ioctls. Attack surface: malformed device paths, ioctl parameter injection, buffer overflows in PCM write/read paths. All buffer sizes must be bounds-checked.

The module `vani-pipewire` reads what the desktop's sound server sends over a unix socket. Every length, count and number in it is checked; the server is treated as hostile. What holds each part: [the module's audit](docs/audit/2027-01-01-v1.3.7-pipewire-audit.md).

## Reporting

Report vulnerabilities to robert.maccracken@gmail.com.
