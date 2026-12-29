# Tailscale on PS5 firmware 14.42 (ps5-tailscale build)

Run **Tailscale on a jailbroken PS5 with firmware 14.42** and reach the console from anywhere: Remote Play with chiaki-ng, FTP
and the web status page, without opening router ports.

This is a reproducible Linux build of [holdmysocks/ps5-tailscale](https://github.com/holdmysocks/ps5-tailscale) v0.7.6 that
starts on 14.42. [Resumen en español](#en-español).

All credit for the program goes to its authors; this repository only holds a build script, one
upstream patch and test notes. Unofficial, not affiliated with Tailscale or Sony. Use at your own risk.

## Why the official release needs a rebuild

- The 0.7.6 release is built with an SDK that does not know firmware 14.42
  ([#17](https://github.com/holdmysocks/ps5-tailscale/issues/17)). This build uses
  [ps5-payload-sdk](https://github.com/ps5-payload-dev/sdk) master `ca939c8`, which does.
- It includes [PR #16](https://github.com/holdmysocks/ps5-tailscale/pull/16) by NotUncleBob, unmodified: without it
  `getrandom` can return zeros, which drops direct connections and weakens key material.

Once an official release has both, use that one instead of this.

## Build

Needs podman; nothing is installed on the host.

```
./build.sh
sha256sum ~/.cache/ps5-tailscale/out/arreglado/tailscale.elf   # compare with SHA256SUMS
```

Send `tailscale.elf` to the console's ELF loader (port 9021), open `http://<PS5-IP>:8090` and log in. For everything else follow
the [upstream README](https://github.com/holdmysocks/ps5-tailscale#readme). No binary is published here.

## Tested

One console, firmware 14.42, ElNino jailbreak, elfldr on port 9021, 2026-12-28 and 29:

| Check | Result |
|---|---|
| Starts, status page on 8090, login | OK, first attempt |
| FTP over the tailnet, 34.5 MB file | OK, 6.3 MB/s to a laptop and 11.8 MB/s to a wired server |
| Connection type, 16 pings over about 100 s | direct every time |
| Ports in `blockedPorts` (9021, 8084) from the tailnet | refused |
| Other payloads (kstuff, ShadowMountPlus, FTP, nanoDNS) | kept running |
| From another network (Raspberry Pi Zero W, different ISP line) | direct after the first pings, about 25 ms, FTP and status page OK |
| Remote Play with chiaki-ng over the tailnet, 720p | picture and controls OK in the menus, 0% packet loss; not tried in a real game session |
| Autoload after a cold start, with seven other payloads | starts and connects by itself |

Not tested: rest mode, long uptime.

## Security

- The status page has **no password** by default. Set one.
- Every TCP port the console listens on is reachable from your tailnet, including the ELF loader and anonymous FTP.
  `config.example.json` limits access to your own devices and blocks 9021 and 8084. It goes in `/data/tailscale/config.json`.
- The page's **Install** button replaces this build with the official release.

## Files

`build.sh`, `build-inside.sh`, `Containerfile`: the build. `patches/`: PR #16. `demo-getrandom/`: small Linux
reproduction of the bug behind PR #16. Licensed GPL-3.0, like upstream.

## Related

[Custom maps for Black Ops II Zombies on PS5](https://github.com/stilton2/bo2-zombies-ps5-custom-maps), tested on the same console.

## En español

Receta para usar **Tailscale en una PS5 liberada con firmware 14.42** y entrar en la consola desde fuera de casa: Remote Play con
chiaki-ng, FTP y página de estado, sin abrir puertos en el router.

1. En Linux con podman, ejecuta `./build.sh`.
2. Envía `tailscale.elf` al puerto 9021 de la consola.
3. Abre `http://<IP-de-la-PS5>:8090` e inicia sesión. **Pon contraseña a esa página:** viene sin ella.

Probado en una consola, desde la misma red y desde otra, y también en la carga automática. Falta probarlo con el modo reposo.
