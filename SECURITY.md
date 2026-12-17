# Security

## Report a problem

Use **Security → Report a vulnerability** on GitHub. The message is private. Please do not open a public issue for something that could harm players or servers.
You get an answer within a week, and your name in the release notes if you want it.

The latest version is the only one that receives fixes.

## What is protected

- The server only listens to its own computer, unless it is started with `--public`.
- Web pages cannot connect to it, unless their address is given with `--allow-origin`.
- Messages are limited in size and in number, and never trusted: positions, distances, prices and rights are checked by the server.
- Settings can only be changed by an administrator: a player on the same computer with `--local-admin`, or somebody who knows the `--admin-key`.

## What is not, yet

Version 0.1 is made to play with people you know.

- **No encryption.** Everything travels in clear, the administrator key included. On the Internet, put the server behind a reverse proxy that provides `wss://` (Caddy needs two lines: `play.example.org { reverse_proxy 127.0.0.1:7777 }`), and join it with `wss://play.example.org`.
- **No account.** A character is found again thanks to a random number kept by the client. Whoever obtains this number can play that character.
- **No moderation tool**, apart from stopping the server.
- Behind a proxy, every player seems to come from the same computer: never use `--local-admin` there, use `--admin-key`.

Modules contain code that runs with the same rights as the game. Only install those that you trust, as for any program.
